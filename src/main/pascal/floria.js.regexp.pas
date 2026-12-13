{ ************************************************************************** }
{                                                                          }
{   Floria JS (floriajs) — RegExp Object & Pattern Matching Engine         }
{                                                                          }
{   Provides standard JavaScript RegExp object, pattern compilation,       }
{   test, exec, and string integration via native Pascal RegExpr.          }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

unit floria.js.regexp;


interface

uses
  Classes, SysUtils, StrUtils, Math, Text.Regex, floria.js.types, floria.js.value, floria.js.env;

type
  { RegExp Object }
  TFloriaJSRegExp = class(TFloriaJSObject)
  private
    FRegExpr: TRegex;
    FPattern: string;
    FFlags: string;
    FGlobal: Boolean;
    FIgnoreCase: Boolean;
    FMultiline: Boolean;
    FDotAll: Boolean;
    FSticky: Boolean;
    FHasIndices: Boolean;
    FUnicode: Boolean;
    FUnicodeSets: Boolean;
    FLastIndex: Int32;

    procedure CompilePattern();
  public
    constructor Create(const APattern: string = ''; const AFlags: string = ''; AProto: TFloriaJSObject = nil);
    destructor Destroy(); override;
    procedure BreakReferences(); override;

    function GetPropertyWithReceiver(const AName: string;
      AReceiver: TFloriaJSObject): TFloriaJSValue; override;
    procedure SetProperty(const AName: string; const AValue: TFloriaJSValue); override;
    function HasProperty(const AName: string): Boolean; override;
    function HasOwnProperty(const AName: string): Boolean; override;

    function Test(const AStr: string): Boolean;
    function Exec(const AStr: string; AHeap: TFloriaJSHeap): TFloriaJSValue;
    function Replace(const AStr, AReplacement: string): string;

    property Pattern: string read FPattern;
    property Flags: string read FFlags;
    property Global: Boolean read FGlobal;
    property IgnoreCase: Boolean read FIgnoreCase;
    property Multiline: Boolean read FMultiline;
    property DotAll: Boolean read FDotAll;
    property Sticky: Boolean read FSticky;
    property HasIndices: Boolean read FHasIndices;
    property Unicode: Boolean read FUnicode;
    property UnicodeSets: Boolean read FUnicodeSets;
    property LastIndex: Int32 read FLastIndex write FLastIndex;
    property RegEngine: TRegex read FRegExpr;
  end;

function FloriaJSNewRegExp(const APattern, AFlags: string; AHeap: TFloriaJSHeap): TFloriaJSRegExp;
procedure FloriaJSRegisterRegExp(AEnv: TFloriaJSEnvironment; AHeap: TFloriaJSHeap);
{ The shared RegExp.prototype, so other units can add symbol-keyed methods. }
function FloriaJSGetRegExpPrototype(): TFloriaJSObject;

implementation

var
  GSharedRegExpProto: TFloriaJSObject = nil;
  GSharedRegExpHeap: TFloriaJSHeap = nil;

procedure RaiseRegExpSyntaxError(const AMessage: string);
var
  err: TFloriaJSError;
begin
  if GSharedRegExpHeap <> nil then
    err := GSharedRegExpHeap.NewError('SyntaxError', AMessage)
  else
    err := TFloriaJSError.Create('SyntaxError', AMessage);
  raise EFloriaJSThrow.Create(JSMakeObject(err));
end;

{ TFloriaJSRegExp }

constructor TFloriaJSRegExp.Create(const APattern: string; const AFlags: string; AProto: TFloriaJSObject);
var
  i: Int32;
  seenFlags: string;
begin
  inherited Create(AProto);
  FPattern := APattern;
  FFlags := AFlags;
  FGlobal := False;
  FIgnoreCase := False;
  FMultiline := False;
  FDotAll := False;
  FSticky := False;
  FHasIndices := False;
  FUnicode := False;
  FUnicodeSets := False;
  FLastIndex := 0;
  seenFlags := '';

  for i := 0 to Length(AFlags) - 1 do
  begin
    if Pos(Chr(AFlags[i]), seenFlags) >= 0 then
      RaiseRegExpSyntaxError(
        'Invalid regular expression flags: duplicate flag "' + Chr(AFlags[i]) + '"');
    case Chr(AFlags[i]) of
      'd': FHasIndices := True;
      'g': FGlobal := True;
      'i': FIgnoreCase := True;
      'm': FMultiline := True;
      's': FDotAll := True;
      'u': FUnicode := True;
      'v': FUnicodeSets := True;
      'y': FSticky := True;
    else
      RaiseRegExpSyntaxError(
        'Invalid regular expression flags: unsupported flag "' + Chr(AFlags[i]) + '"');
    end;
    seenFlags := seenFlags + Chr(AFlags[i]);
  end;

  FRegExpr := nil;
  CompilePattern();
end;

destructor TFloriaJSRegExp.Destroy();
begin
  FRegExpr := nil;
  inherited Destroy();
end;

function TFloriaJSRegExp.GetPropertyWithReceiver(const AName: string;
  AReceiver: TFloriaJSObject): TFloriaJSValue;
begin
  if AName = 'lastIndex' then
    Exit(JSMakeNumber(FLastIndex));
  Result := inherited GetPropertyWithReceiver(AName, AReceiver);
end;

procedure TFloriaJSRegExp.SetProperty(const AName: string;
  const AValue: TFloriaJSValue);
var
  indexValue: Float64;
begin
  if AName = 'lastIndex' then
  begin
    indexValue := AValue.ToNumber();
    if IsNaN(indexValue) or (indexValue <= 0.0) then
      FLastIndex := 0
    else if indexValue >= High(Int32) then
      FLastIndex := High(Int32)
    else
      FLastIndex := Trunc(indexValue);
    Exit;
  end;
  inherited SetProperty(AName, AValue);
end;

function TFloriaJSRegExp.HasProperty(const AName: string): Boolean;
begin
  if AName = 'lastIndex' then Exit(True);
  Result := inherited HasProperty(AName);
end;

function TFloriaJSRegExp.HasOwnProperty(const AName: string): Boolean;
begin
  if AName = 'lastIndex' then Exit(True);
  Result := inherited HasOwnProperty(AName);
end;

procedure TFloriaJSRegExp.BreakReferences();
begin
  FRegExpr := nil;
  inherited BreakReferences();
end;

// Translate ECMAScript \uXXXX / \u{...} / \xNN escapes into literal UTF-8
// code points for Text.Regex, escaping ASCII regex metacharacters if needed.
function AppendDecodedEscape(const AHex: string): string;
var
  cp: Int32;
  s: string;
begin
  if not TryStrToInt('$' + AHex, cp) then
    Exit('');
  if (cp >= 0) and (cp < 128) then
  begin
    s := Chr(cp);
    case s of
      '\', '.', '+', '*', '?', '^', '$', '(', ')', '[', ']', '{', '}', '|':
        Exit('\' + s);
    end;
    Exit(s);
  end;
  Result := CodePointToString(cp);
end;

function TranslateUnicodeEscapes(const APattern: string): string;
var
  i, j, len: Int32;
  hex, rep: string;
begin
  Result := '';
  len := Length(APattern);
  i := 0;
  while i < len do
  begin
    if (APattern[i] = Ord('\')) and (i + 1 < len) then
    begin
      if APattern[i + 1] = Ord('\') then
      begin
        Result := Result + '\\';
        Inc(i, 2);
        Continue;
      end;
      if APattern[i + 1] = Ord('u') then
      begin
        if (i + 2 < len) and (APattern[i + 2] = Ord('{')) then
        begin
          j := i + 3;
          hex := '';
          while (j < len) and (APattern[j] <> Ord('}')) do
          begin
            hex := hex + Chr(APattern[j]);
            Inc(j);
          end;
          if (j < len) and (hex <> '') then
          begin
            rep := AppendDecodedEscape(hex);
            if rep <> '' then
            begin
              Result := Result + rep;
              i := j + 1;
              Continue;
            end;
          end;
        end
        else if i + 5 < len then
        begin
          hex := Copy(APattern, i + 2, 4);
          rep := AppendDecodedEscape(hex);
          if rep <> '' then
          begin
            Result := Result + rep;
            Inc(i, 6);
            Continue;
          end;
        end;
      end
      else if (APattern[i + 1] = Ord('x')) and (i + 3 < len) then
      begin
        hex := Copy(APattern, i + 2, 2);
        rep := AppendDecodedEscape(hex);
        if rep <> '' then
        begin
          Result := Result + rep;
          Inc(i, 4);
          Continue;
        end;
      end;
    end;
    Result := Result + Chr(APattern[i]);
    Inc(i);
  end;
end;

procedure TFloriaJSRegExp.CompilePattern();
var
  pat: string;
  opts: TRegexOptions;
begin
  try
    if FPattern = '' then
      pat := '(?:)'
    else
      pat := TranslateUnicodeEscapes(FPattern);
    opts := [];
    if FIgnoreCase then opts := opts + [roIgnoreCase];
    if FMultiline then opts := opts + [roMultiLine];
    if FDotAll then opts := opts + [roDotMatchesNewLine];
    FRegExpr := TRegex.Create(pat, opts);
  except
    on E: Exception do
      RaiseRegExpSyntaxError('Invalid regular expression: /' + FPattern + '/: ' + E.Message);
  end;
end;

function TFloriaJSRegExp.Test(const AStr: string): Boolean;
var
  res: TFloriaJSValue;
begin
  if FGlobal or FSticky then
  begin
    res := Exec(AStr, nil);
    Result := not res.IsNull();
  end
  else
  begin
    if FRegExpr = nil then Exit(False);
    try
      Result := FRegExpr.IsMatch(AStr);
    except
      Result := False;
    end;
  end;
end;

function TFloriaJSRegExp.Exec(const AStr: string; AHeap: TFloriaJSHeap): TFloriaJSValue;
var
  m: TMatch;
  g: TGroup;
  arr, indices, pair: TFloriaJSArray;
  i, count, matchStart, matchLen: Int32;
begin
  if FRegExpr = nil then Exit(JSMakeNull());

  try
    if FGlobal or FSticky then
    begin
      if (FLastIndex < 0) or (FLastIndex > Length(AStr)) then
      begin
        FLastIndex := 0;
        Exit(JSMakeNull());
      end;
      m := FRegExpr.Match(AStr, FLastIndex);
      if FSticky and m.Success and (m.Index <> FLastIndex) then
        m.Success := False;
    end
    else
      m := FRegExpr.Match(AStr);
  except
    Exit(JSMakeNull());
  end;

  if not m.Success then
  begin
    if FGlobal or FSticky then FLastIndex := 0;
    Exit(JSMakeNull());
  end;

  matchStart := m.Index;
  matchLen := m.Length;

  if AHeap <> nil then
    arr := AHeap.NewArray()
  else
    arr := TFloriaJSArray.Create();

  arr.Push(JSMakeString(m.Value));

  count := m.GroupCount() - 1;
  for i := 1 to count do
  begin
    g := m.Group(i);
    if g.Index >= 0 then
      arr.Push(JSMakeString(g.Value))
    else
      arr.Push(JSMakeUndefined());
  end;

  arr.SetProperty('index', JSMakeNumber(matchStart));
  arr.SetProperty('input', JSMakeString(AStr));

  if FHasIndices then
  begin
    if AHeap <> nil then
      indices := AHeap.NewArray()
    else
      indices := TFloriaJSArray.Create();
    for i := 0 to count do
    begin
      g := m.Group(i);
      if g.Index >= 0 then
      begin
        if AHeap <> nil then
          pair := AHeap.NewArray()
        else
          pair := TFloriaJSArray.Create();
        pair.Push(JSMakeNumber(g.Index));
        pair.Push(JSMakeNumber(g.Index + g.Length));
        indices.Push(JSMakeArray(pair));
      end
      else
        indices.Push(JSMakeUndefined());
    end;
    arr.SetProperty('indices', JSMakeArray(indices));
  end;

  if FGlobal or FSticky then
  begin
    if matchLen = 0 then
      FLastIndex := matchStart + 1
    else
      FLastIndex := matchStart + matchLen;
  end;

  Result := JSMakeObject(arr);
end;

function TFloriaJSRegExp.Replace(const AStr, AReplacement: string): string;
var
  m: TMatch;
  head, mid, tail: string;
begin
  if FRegExpr = nil then Exit(AStr);
  try
    if FGlobal then
      Result := FRegExpr.Replace(AStr, AReplacement)
    else
    begin
      m := FRegExpr.Match(AStr);
      if not m.Success then
        Exit(AStr);
      head := Copy(AStr, 0, m.Index);
      mid := FRegExpr.Replace(Copy(AStr, m.Index, m.Length), AReplacement);
      tail := Copy(AStr, m.Index + m.Length, Length(AStr) - m.Index - m.Length);
      Result := head + mid + tail;
    end;
  except
    Result := AStr;
  end;
end;

{ RegExp JS Bindings }

function JSRegExpCtor(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
var
  pat, flags: string;
  re: TFloriaJSRegExp;
begin
  pat := '';
  flags := '';

  if Length(AArgs) > 0 then
  begin
    if AArgs[0].IsObject() and (AArgs[0].ObjVal is TFloriaJSRegExp) then
    begin
      pat := TFloriaJSRegExp(AArgs[0].ObjVal).Pattern;
      flags := TFloriaJSRegExp(AArgs[0].ObjVal).Flags;
    end
    else if not AArgs[0].IsUndefined() then
      pat := AArgs[0].ToString();
  end;

  if (Length(AArgs) > 1) and not AArgs[1].IsUndefined() then
    flags := AArgs[1].ToString();

  re := TFloriaJSRegExp.Create(pat, flags, GSharedRegExpProto);
  if GSharedRegExpHeap <> nil then
    GSharedRegExpHeap.Track(re);
  Result := JSMakeObject(re);
end;

function JSRegExpTest(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
var
  target: string;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    raise EFloriaJSThrow.Create(JSMakeObject(TFloriaJSError.Create('TypeError', 'Method RegExp.prototype.test called on incompatible receiver')));

  target := '';
  if Length(AArgs) > 0 then target := AArgs[0].ToString();

  Result := JSMakeBoolean(TFloriaJSRegExp(AThis.ObjVal).Test(target));
end;

function JSRegExpExec(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
var
  target: string;
  heap: TFloriaJSHeap;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    raise EFloriaJSThrow.Create(JSMakeObject(TFloriaJSError.Create('TypeError', 'Method RegExp.prototype.exec called on incompatible receiver')));

  target := '';
  if Length(AArgs) > 0 then target := AArgs[0].ToString();

  heap := AThis.ObjVal.Heap;
  if heap = nil then heap := GSharedRegExpHeap;

  Result := TFloriaJSRegExp(AThis.ObjVal).Exec(target, heap);
end;

function JSRegExpToString(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
var
  re: TFloriaJSRegExp;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeString('/(?:)/'));

  re := TFloriaJSRegExp(AThis.ObjVal);
  Result := JSMakeString('/' + re.Pattern + '/' + re.Flags);
end;

function JSRegExpGetSource(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeString(''));
  Result := JSMakeString(TFloriaJSRegExp(AThis.ObjVal).Pattern);
end;

function JSRegExpGetFlags(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeString(''));
  Result := JSMakeString(TFloriaJSRegExp(AThis.ObjVal).Flags);
end;

function JSRegExpGetGlobal(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeBoolean(False));
  Result := JSMakeBoolean(TFloriaJSRegExp(AThis.ObjVal).Global);
end;

function JSRegExpGetIgnoreCase(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeBoolean(False));
  Result := JSMakeBoolean(TFloriaJSRegExp(AThis.ObjVal).IgnoreCase);
end;

function JSRegExpGetMultiline(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeBoolean(False));
  Result := JSMakeBoolean(TFloriaJSRegExp(AThis.ObjVal).Multiline);
end;

function JSRegExpGetDotAll(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeBoolean(False));
  Result := JSMakeBoolean(TFloriaJSRegExp(AThis.ObjVal).DotAll);
end;

function JSRegExpGetSticky(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeBoolean(False));
  Result := JSMakeBoolean(TFloriaJSRegExp(AThis.ObjVal).Sticky);
end;

function JSRegExpGetHasIndices(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeBoolean(False));
  Result := JSMakeBoolean(TFloriaJSRegExp(AThis.ObjVal).HasIndices);
end;

function JSRegExpGetUnicode(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeBoolean(False));
  Result := JSMakeBoolean(TFloriaJSRegExp(AThis.ObjVal).Unicode);
end;

function JSRegExpGetUnicodeSets(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsObject() or not (AThis.ObjVal is TFloriaJSRegExp) then
    Exit(JSMakeBoolean(False));
  Result := JSMakeBoolean(TFloriaJSRegExp(AThis.ObjVal).UnicodeSets);
end;

function FloriaJSNewRegExp(const APattern, AFlags: string; AHeap: TFloriaJSHeap): TFloriaJSRegExp;
begin
  Result := TFloriaJSRegExp.Create(APattern, AFlags, GSharedRegExpProto);
  if AHeap <> nil then
    AHeap.Track(Result);
end;

function FloriaJSGetRegExpPrototype(): TFloriaJSObject;
begin
  Result := GSharedRegExpProto;
end;

procedure FloriaJSRegisterRegExp(AEnv: TFloriaJSEnvironment; AHeap: TFloriaJSHeap);
var
  reCtor: TFloriaJSFunction;
  getter: TFloriaJSFunction;
begin
  if (AEnv = nil) or (AHeap = nil) then Exit;
  GSharedRegExpHeap := AHeap;

  GSharedRegExpProto := AHeap.NewObject();
  GSharedRegExpProto.SetProperty('test', JSMakeFunction(AHeap.NewNativeFunction('test', @JSRegExpTest)));
  GSharedRegExpProto.SetProperty('exec', JSMakeFunction(AHeap.NewNativeFunction('exec', @JSRegExpExec)));
  GSharedRegExpProto.SetProperty('toString', JSMakeFunction(AHeap.NewNativeFunction('toString', @JSRegExpToString)));

  getter := AHeap.NewNativeFunction('get source', @JSRegExpGetSource);
  GSharedRegExpProto.DefineGetter('source', JSMakeFunction(getter));

  getter := AHeap.NewNativeFunction('get flags', @JSRegExpGetFlags);
  GSharedRegExpProto.DefineGetter('flags', JSMakeFunction(getter));

  getter := AHeap.NewNativeFunction('get global', @JSRegExpGetGlobal);
  GSharedRegExpProto.DefineGetter('global', JSMakeFunction(getter));

  getter := AHeap.NewNativeFunction('get ignoreCase', @JSRegExpGetIgnoreCase);
  GSharedRegExpProto.DefineGetter('ignoreCase', JSMakeFunction(getter));

  getter := AHeap.NewNativeFunction('get multiline', @JSRegExpGetMultiline);
  GSharedRegExpProto.DefineGetter('multiline', JSMakeFunction(getter));

  getter := AHeap.NewNativeFunction('get dotAll', @JSRegExpGetDotAll);
  GSharedRegExpProto.DefineGetter('dotAll', JSMakeFunction(getter));

  getter := AHeap.NewNativeFunction('get sticky', @JSRegExpGetSticky);
  GSharedRegExpProto.DefineGetter('sticky', JSMakeFunction(getter));

  getter := AHeap.NewNativeFunction('get hasIndices', @JSRegExpGetHasIndices);
  GSharedRegExpProto.DefineGetter('hasIndices', JSMakeFunction(getter));

  getter := AHeap.NewNativeFunction('get unicode', @JSRegExpGetUnicode);
  GSharedRegExpProto.DefineGetter('unicode', JSMakeFunction(getter));

  getter := AHeap.NewNativeFunction('get unicodeSets', @JSRegExpGetUnicodeSets);
  GSharedRegExpProto.DefineGetter('unicodeSets', JSMakeFunction(getter));

  reCtor := AHeap.NewNativeFunction('RegExp', @JSRegExpCtor);
  reCtor.SetProperty('prototype', JSMakeObject(GSharedRegExpProto));
  GSharedRegExpProto.DefineDataProperty('constructor', JSMakeFunction(reCtor), True, False, True);
  AEnv.Define('RegExp', JSMakeFunction(reCtor));
end;

finalization
  GSharedRegExpProto := nil;
  GSharedRegExpHeap := nil;
end.
