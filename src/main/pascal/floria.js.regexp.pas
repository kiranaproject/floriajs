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

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, RegExpr, floria.js.types, floria.js.value, floria.js.env;

type
  { RegExp Object }
  TFloriaJSRegExp = class(TFloriaJSObject)
  private
    FRegExpr: TRegExpr;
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
    FLastIndex: Integer;

    procedure CompilePattern();
  public
    constructor Create(const APattern: string = ''; const AFlags: string = ''; AProto: TFloriaJSObject = nil);
    destructor Destroy(); override;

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
    property LastIndex: Integer read FLastIndex write FLastIndex;
    property RegEngine: TRegExpr read FRegExpr;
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
  i: Integer;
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

  for i := 1 to Length(AFlags) do
  begin
    if Pos(AFlags[i], seenFlags) > 0 then
      RaiseRegExpSyntaxError(
        'Invalid regular expression flags: duplicate flag "' + AFlags[i] + '"');
    case AFlags[i] of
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
        'Invalid regular expression flags: unsupported flag "' + AFlags[i] + '"');
    end;
    seenFlags := seenFlags + AFlags[i];
  end;

  FRegExpr := TRegExpr.Create();
  CompilePattern();
end;

destructor TFloriaJSRegExp.Destroy();
begin
  FreeAndNil(FRegExpr);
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
  indexValue: Double;
begin
  if AName = 'lastIndex' then
  begin
    indexValue := AValue.ToNumber();
    if IsNaN(indexValue) or (indexValue <= 0.0) then
      FLastIndex := 0
    else if indexValue >= High(Integer) then
      FLastIndex := High(Integer)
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

{ TRegExpr spells a Unicode code point `\x{...}` while ECMAScript spells it
  `\uXXXX` or `\u{...}`. Translate the escapes without touching `\\`. }
function TranslateUnicodeEscapes(const APattern: string): string;
var
  i, j: Integer;
  hex: string;
begin
  Result := '';
  i := 1;
  while i <= Length(APattern) do
  begin
    if (APattern[i] = '\') and (i + 1 <= Length(APattern)) then
    begin
      if APattern[i + 1] = '\' then
      begin
        Result := Result + '\\';
        Inc(i, 2);
        Continue;
      end;
      if APattern[i + 1] = 'u' then
      begin
        if (i + 2 <= Length(APattern)) and (APattern[i + 2] = '{') then
        begin
          j := i + 3;
          hex := '';
          while (j <= Length(APattern)) and (APattern[j] <> '}') do
          begin
            hex := hex + APattern[j];
            Inc(j);
          end;
          if (j <= Length(APattern)) and (hex <> '') then
          begin
            Result := Result + '\x{' + hex + '}';
            i := j + 1;
            Continue;
          end;
        end
        else if i + 5 <= Length(APattern) then
        begin
          hex := Copy(APattern, i + 2, 4);
          Result := Result + '\x{' + hex + '}';
          Inc(i, 6);
          Continue;
        end;
      end;
    end;
    Result := Result + APattern[i];
    Inc(i);
  end;
end;

procedure TFloriaJSRegExp.CompilePattern();
begin
  if FRegExpr = nil then Exit;
  try
    { TRegExpr rejects an empty expression; `(?:)` matches the empty string
      with no capture groups, which is what `//` means. }
    if FPattern = '' then
      FRegExpr.Expression := '(?:)'
    else
      FRegExpr.Expression := TranslateUnicodeEscapes(FPattern);
    FRegExpr.ModifierI := FIgnoreCase;
    FRegExpr.ModifierM := FMultiline;
    FRegExpr.ModifierS := FDotAll;
    FRegExpr.Compile();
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
      Result := FRegExpr.Exec(AStr);
    except
      Result := False;
    end;
  end;
end;

function TFloriaJSRegExp.Exec(const AStr: string; AHeap: TFloriaJSHeap): TFloriaJSValue;
var
  matched: Boolean;
  arr, indices, pair: TFloriaJSArray;
  i, count, matchStart, matchLen: Integer;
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
      FRegExpr.InputString := AStr;
      matched := FRegExpr.ExecPos(FLastIndex + 1);
      if FSticky and matched and
         (FRegExpr.MatchPos[0] <> FLastIndex + 1) then
        matched := False;
    end
    else
      matched := FRegExpr.Exec(AStr);
  except
    Exit(JSMakeNull());
  end;

  if not matched then
  begin
    if FGlobal or FSticky then FLastIndex := 0;
    Exit(JSMakeNull());
  end;

  matchStart := FRegExpr.MatchPos[0] - 1; // 0-based index
  matchLen := FRegExpr.MatchLen[0];

  if AHeap <> nil then
    arr := AHeap.NewArray()
  else
    arr := TFloriaJSArray.Create();

  arr.Push(JSMakeString(FRegExpr.Match[0]));

  count := FRegExpr.SubExprMatchCount;
  for i := 1 to count do
    if FRegExpr.MatchPos[i] > 0 then
      arr.Push(JSMakeString(FRegExpr.Match[i]))
    else
      arr.Push(JSMakeUndefined());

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
      if FRegExpr.MatchPos[i] > 0 then
      begin
        if AHeap <> nil then
          pair := AHeap.NewArray()
        else
          pair := TFloriaJSArray.Create();
        pair.Push(JSMakeNumber(FRegExpr.MatchPos[i] - 1));
        pair.Push(JSMakeNumber(FRegExpr.MatchPos[i] - 1 + FRegExpr.MatchLen[i]));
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
begin
  if FRegExpr = nil then Exit(AStr);
  try
    Result := FRegExpr.Replace(AStr, AReplacement, not FGlobal);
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

end.
