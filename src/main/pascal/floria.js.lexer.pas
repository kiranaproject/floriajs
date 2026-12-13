{ ************************************************************************** }
{                                                                          }
{   Floria JS (floriajs) — Lexer & Tokenizer                               }
{                                                                          }
{   Provides lexical analysis, scanning, and tokenization for JavaScript   }
{   and FTML declarative scripting in pure Object Pascal.                  }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

unit floria.js.lexer;


interface

uses
  Classes, SysUtils, Math, floria.js.number, StrUtils;

type
  { Token Kinds }
  TFloriaJSTokenKind = (
    { Special }
    tkEOF,
    tkError,
    tkReserved,
    tkComment,

    { A private name: `#name`. The text includes the leading '#'. }
    tkPrivateName,

    { Literals }
    tkIdentifier,
    tkNumber,
    tkString,
    tkRegExp,
    tkTemplateString,
    tkTemplateHead,
    tkTemplateMiddle,
    tkTemplateTail,

    { Keywords }
    tkLet,
    tkConst,
    tkVar,
    tkFunction,
    tkAsync,
    tkAwait,
    tkYield,
    tkReturn,
    tkIf,
    tkElse,
    tkFor,
    tkWhile,
    tkDo,
    tkBreak,
    tkContinue,
    tkSwitch,
    tkCase,
    tkDefault,
    tkTry,
    tkCatch,
    tkFinally,
    tkThrow,
    tkNew,
    tkThis,
    tkTypeof,
    tkDelete,
    tkIn,
    tkOf,
    tkInstanceof,
    tkTrue,
    tkFalse,
    tkNull,
    tkUndefined,
    tkDebugger,
    tkVoid,
    tkWith,
    tkClass,
    tkExtends,
    tkSuper,
    tkStatic,
    tkImport,
    tkExport,
    tkFrom,
    tkAs,

    { Delimiters }
    tkLParen,         // (
    tkRParen,         // )
    tkLBrace,         // {
    tkRBrace,         // }
    tkLBracket,       // [
    tkRBracket,       // ]
    tkSemicolon,      // ;
    tkColon,          // :
    tkComma,          // ,
    tkDot,            // .
    tkEllipsis,       // ...
    tkQuestion,       // ?
    tkQuestionDot,    // ?.

    { Operators }
    tkAssign,         { = }
    tkPlus,           { + }
    tkPlusPlus,       { ++ }
    tkPlusAssign,     { += }
    tkMinus,          { - }
    tkMinusMinus,     { -- }
    tkMinusAssign,    { -= }
    tkMultiply,       { * }
    tkMultiplyAssign, { *= }
    tkPower,          { ** }
    tkPowerAssign,    { **= }
    tkNullishAssign,  { ??= }
    tkAndAssign,      { &&= }
    tkOrAssign,       { ||= }
    tkDivide,         { / }
    tkDivideAssign,   { /= }
    tkModulo,         { % }
    tkModuloAssign,   { %= }

    { Comparisons }
    tkEqual,          { == }
    tkStrictEqual,    { === }
    tkNotEqual,       { != }
    tkStrictNotEqual, { !== }
    tkLessThan,       { < }
    tkLessEqual,      { <= }
    tkGreaterThan,    { > }
    tkGreaterEqual,   { >= }
    tkNot,            { ! }

    { Logical }
    tkAnd,            { && }
    tkOr,             { || }
    tkNullish,        { ?? }

    { Bitwise }
    tkBitAnd,         { & }
    tkBitOr,          { | }
    tkBitXor,         { ^ }
    tkBitNot,         { ~ }
    tkShiftLeft,      { << }
    tkShiftRight,     { >> }
    tkShiftRightUnsigned, { >>> }
    tkBitAndAssign,   { &= }
    tkBitOrAssign,    { |= }
    tkBitXorAssign,   { ^= }
    tkShiftLeftAssign, { <<= }
    tkShiftRightAssign, { >>= }
    tkShiftRightUnsignedAssign, { >>>= }

    { Arrow }
    tkArrow           { => }
  );

  { Token Record }
  TFloriaJSToken = record
    Kind: TFloriaJSTokenKind;
    Text: string;
    NumberValue: Float64;
    { Set when the literal carries a BigInt suffix (`123n`); Text then holds the
      canonical decimal digits. }
    IsBigInt: Boolean;
    IsLegacyOctal: Boolean;
    IsLegacyOctalEscape: Boolean;
    BigIntValue: string;
    Line: Int32;
    Column: Int32;
    StartPos: Int32;
    EndPos: Int32;
  end;

  { TFloriaJSLexer — High-performance single-pass UTF-8 JavaScript Lexer }
  TFloriaJSLexer = class
  private
    FSource: string;
    FPos: Int32;
    FLength: Int32;
    FLine: Int32;
    FColumn: Int32;
    FPeekedToken: TFloriaJSToken;
    FHasPeeked: Boolean;
    FLastTokenKind: TFloriaJSTokenKind;
    FBraceStack: array of Boolean;

    function  PeekChar(): Byte;
    function  PeekNextChar(): Byte;
    function  AdvanceChar(): Byte;
    function  MatchChar(const AExpected: string): Boolean;
    procedure SkipWhitespace();
    function  IsRegexAllowed(): Boolean;
    function  ScanRegExp(AStartLine, AStartCol, AStartPos: Int32): TFloriaJSToken;
    function  ScanIdentifierOrKeyword(): TFloriaJSToken;
    function  ScanPrivateName(): TFloriaJSToken;
    function  ScanNumber(): TFloriaJSToken;
    function  HasBigIntSuffix(): Boolean;
    function  ScanString(AQuote: Byte): TFloriaJSToken;
    function  ScanTemplateString(AFromExpression: Boolean = False): TFloriaJSToken;
    function  ScanComment(): TFloriaJSToken;
    function  MakeToken(AKind: TFloriaJSTokenKind; const AText: string; AStartLine, AStartCol, AStartPos: Int32): TFloriaJSToken;
    function  MakeError(const AMessage: string; AStartLine, AStartCol, AStartPos: Int32): TFloriaJSToken;
  public
    constructor Create(const ASource: string);
    destructor Destroy(); override;

    function NextToken(): TFloriaJSToken;
    function PeekToken(): TFloriaJSToken;
    function IsAtEnd(): Boolean;
    procedure Reset();
    { The original source text, used to slice a function's spelling for
      `Function.prototype.toString`. }
    property Source: string read FSource;

    static function TokenKindToString(AKind: TFloriaJSTokenKind): string;
  end;

implementation

{ Keyword Table Lookup }

function CheckKeyword(const AText: string): TFloriaJSTokenKind;
begin
  case AText of
    'let':        Result := tkLet;
    'const':      Result := tkConst;
    'var':        Result := tkVar;
    'function':   Result := tkFunction;
    'async':      Result := tkAsync;
    'await':      Result := tkAwait;
    'yield':      Result := tkYield;
    'return':     Result := tkReturn;
    'if':         Result := tkIf;
    'else':       Result := tkElse;
    'for':        Result := tkFor;
    'while':      Result := tkWhile;
    'do':         Result := tkDo;
    'break':      Result := tkBreak;
    'continue':   Result := tkContinue;
    'switch':     Result := tkSwitch;
    'case':       Result := tkCase;
    'default':    Result := tkDefault;
    'try':        Result := tkTry;
    'catch':      Result := tkCatch;
    'finally':    Result := tkFinally;
    'throw':      Result := tkThrow;
    'new':        Result := tkNew;
    'this':       Result := tkThis;
    'typeof':     Result := tkTypeof;
    'delete':     Result := tkDelete;
    'in':         Result := tkIn;
    'of':         Result := tkOf;
    'instanceof': Result := tkInstanceof;
    'true':       Result := tkTrue;
    'false':      Result := tkFalse;
    'null':       Result := tkNull;
    'undefined':  Result := tkUndefined;
    'debugger':   Result := tkDebugger;
    'void':       Result := tkVoid;
    'with':       Result := tkWith;
    'class':      Result := tkClass;
    'extends':    Result := tkExtends;
    'super':      Result := tkSuper;
    'static':     Result := tkStatic;
    'enum':       Result := tkReserved;
    'export':     Result := tkExport;
    'import':     Result := tkImport;
    { `from`/`as` are contextual: they are ordinary identifiers everywhere
      except inside an import/export clause, so they stay tkIdentifier and the
      parser matches them by text. }
  else
    Result := tkIdentifier;
  end;
end;

{ Helper character classifications }

function IsIdentStart(C: Byte): Boolean; inline;
begin
  Result := ((C >= Ord('a')) and (C <= Ord('z'))) or
            ((C >= Ord('A')) and (C <= Ord('Z'))) or
            (C = Ord('_')) or (C = Ord('$'));
end;

function IsIdentPart(C: Byte): Boolean; inline;
begin
  Result := IsIdentStart(C) or ((C >= Ord('0')) and (C <= Ord('9')));
end;

function IsDigit(C: Byte): Boolean; inline;
begin
  Result := (C >= Ord('0')) and (C <= Ord('9'));
end;

function IsHexDigit(C: Byte): Boolean; inline;
begin
  Result := IsDigit(C) or
            ((C >= Ord('a')) and (C <= Ord('f'))) or
            ((C >= Ord('A')) and (C <= Ord('F')));
end;

function IsOctalDigit(C: Byte): Boolean; inline;
begin
  Result := (C >= Ord('0')) and (C <= Ord('7'));
end;

{ TFloriaJSLexer }

constructor TFloriaJSLexer.Create(const ASource: string);
begin
  inherited Create();
  FSource := ASource;
  FLength := Length(FSource);
  Reset();
end;

destructor TFloriaJSLexer.Destroy();
begin
  inherited Destroy();
end;

procedure TFloriaJSLexer.Reset();
begin
  FPos := 0;
  FLine := 1;
  FColumn := 1;
  FHasPeeked := False;
  FLastTokenKind := tkEOF;
  SetLength(FBraceStack, 0);
end;

function TFloriaJSLexer.IsAtEnd(): Boolean;
begin
  Result := (FPos >= FLength);
end;

function TFloriaJSLexer.PeekChar(): Byte;
begin
  if FPos >= FLength then
    Result := 0
  else
    Result := FSource[FPos];
end;

function TFloriaJSLexer.PeekNextChar(): Byte;
begin
  if FPos + 1 >= FLength then
    Result := 0
  else
    Result := FSource[FPos + 1];
end;

function TFloriaJSLexer.AdvanceChar(): Byte;
begin
  if FPos >= FLength then
    Exit(0);

  Result := FSource[FPos];
  Inc(FPos);
  if Result = 10 then
  begin
    { CRLF is one line terminator; do not count the LF after a CR twice. }
    if (FPos < 2) or (FSource[FPos - 2] <> 13) then
      Inc(FLine);
    FColumn := 1;
  end
  else if Result = 13 then
  begin
    Inc(FLine);
    FColumn := 1;
  end
  else
    Inc(FColumn);
end;

function TFloriaJSLexer.MatchChar(const AExpected: string): Boolean;
begin
  if (FPos >= FLength) or (FSource[FPos] <> AExpected[0]) then
    Exit(False);

  AdvanceChar();
  Result := True;
end;

procedure TFloriaJSLexer.SkipWhitespace();
var
  c: Byte;
begin
  while not IsAtEnd() do
  begin
    c := PeekChar();

    { The source is stored as UTF-8. ECMAScript whitespace includes U+00A0,
      and U+2028/U+2029 are line terminators. Consume their byte sequences so
      the lexer does not treat the leading byte as an unknown character. }
    if (c = $C2) and (FPos + 1 < FLength) and (FSource[FPos + 1] = $A0) then
    begin
      AdvanceChar();
      AdvanceChar();
      Continue;
    end;
    if (c = $E2) and (FPos + 2 < FLength) and
       (FSource[FPos + 1] = $80) and
       ((FSource[FPos + 2] = $A8) or (FSource[FPos + 2] = $A9)) then
    begin
      AdvanceChar();
      AdvanceChar();
      AdvanceChar();
      Inc(FLine);
      FColumn := 1;
      Continue;
    end;

    case c of
      32, 9, 11, 12, 13, 10:
        AdvanceChar();
    else
      Break;
    end;
  end;
end;

function TFloriaJSLexer.MakeToken(AKind: TFloriaJSTokenKind; const AText: string; AStartLine, AStartCol, AStartPos: Int32): TFloriaJSToken;
begin
  Result.Kind := AKind;
  Result.Text := AText;
  Result.NumberValue := 0.0;
  Result.IsBigInt := False;
  Result.IsLegacyOctal := False;
  Result.IsLegacyOctalEscape := False;
  Result.BigIntValue := '';
  Result.Line := AStartLine;
  Result.Column := AStartCol;
  Result.StartPos := AStartPos;
  Result.EndPos := FPos - 1;
  if AKind <> tkComment then
    FLastTokenKind := AKind;
end;

function TFloriaJSLexer.MakeError(const AMessage: string; AStartLine, AStartCol, AStartPos: Int32): TFloriaJSToken;
begin
  Result.Kind := tkError;
  Result.Text := AMessage;
  Result.NumberValue := 0.0;
  Result.IsBigInt := False;
  Result.IsLegacyOctal := False;
  Result.IsLegacyOctalEscape := False;
  Result.BigIntValue := '';
  Result.Line := AStartLine;
  Result.Column := AStartCol;
  Result.StartPos := AStartPos;
  Result.EndPos := FPos - 1;
end;

{ A private name: `#` followed by an identifier. The text keeps the `#`, so a
  private name can never collide with a string key. }
function TFloriaJSLexer.ScanPrivateName(): TFloriaJSToken;
var
  startPos, startCol, startLine: Int32;
  txt: string;
begin
  startPos := FPos;
  startLine := FLine;
  startCol := FColumn;
  AdvanceChar(); { consume '#' }
  txt := '#';
  while not IsAtEnd() do
  begin
    if (PeekChar() = Ord('\')) and (PeekNextChar() = Ord('u')) then
    begin
      AdvanceChar();
      AdvanceChar();
      txt := txt + Chr(AdvanceChar()) + Chr(AdvanceChar()) + Chr(AdvanceChar()) + Chr(AdvanceChar());
    end
    else if IsIdentPart(PeekChar()) then
      txt := txt + Chr(AdvanceChar())
    else
      Break;
  end;
  if Length(txt) = 1 then
    Exit(MakeError('Unexpected character: ''#''', startLine, startCol, startPos));
  Result := MakeToken(tkPrivateName, txt, startLine, startCol, startPos);
end;

function TFloriaJSLexer.ScanIdentifierOrKeyword(): TFloriaJSToken;
var
  startPos, startCol, startLine: Int32;
  txt, hexCode: string;
  kind: TFloriaJSTokenKind;
  valInt: Int32;
  hasEscape: Boolean;
begin
  startPos := FPos;
  startLine := FLine;
  startCol := FColumn;
  txt := '';
  hasEscape := False;

  while not IsAtEnd() do
  begin
    if (PeekChar() = Ord('\')) and (PeekNextChar() = Ord('u')) then
    begin
      hasEscape := True;
      AdvanceChar();
      AdvanceChar();
      hexCode := Chr(AdvanceChar());
      hexCode := hexCode + Chr(AdvanceChar());
      hexCode := hexCode + Chr(AdvanceChar());
      hexCode := hexCode + Chr(AdvanceChar());
      if TryStrToInt('$' + hexCode, valInt) then
        AppendUTF8CodePoint(txt, UInt32(valInt))
      else
        Break;
    end
    else if IsIdentPart(PeekChar()) then
      txt := txt + Chr(AdvanceChar())
    else
      Break;
  end;

  { A private name's `#` may not be written with an escape. }
  if hasEscape and (Length(txt) > 0) and (txt[0] = Ord('#')) then
    Exit(MakeError('Unexpected character: ''#''', startLine, startCol, startPos));

  kind := CheckKeyword(txt);
  { An escaped spelling is an IdentifierName, not the keyword: `\u0061sync`
    must not act as the `async` modifier. Other escaped reserved words keep
    their keyword kind so a generator still rejects an escaped `yield`. }
  if hasEscape and (kind = tkAsync) then
    kind := tkIdentifier;

  Result := MakeToken(kind, txt, startLine, startCol, startPos);
end;

{ True when the cursor sits on a BigInt suffix: an `n` that is not the start of
  a longer identifier. }
function TFloriaJSLexer.HasBigIntSuffix(): Boolean;
var
  c: Byte;
begin
  c := PeekChar();
  Result := (not IsAtEnd()) and ((c = Ord('n')) or (c = Ord('N'))) and
            ((FPos + 1 >= Length(FSource)) or (not IsIdentPart(FSource[FPos + 1])));
end;

function TFloriaJSLexer.ScanNumber(): TFloriaJSToken;
var
  startPos, startCol, startLine: Int32;
  numStr: string;
  val: Float64;
  hasFraction, hasExponent: Boolean;
  i: Int32;
begin
  hasFraction := False;
  hasExponent := False;
  startPos := FPos;
  startLine := FLine;
  startCol := FColumn;

  { A BigInt suffix is consumed as part of the literal, so `10n` cannot lex as
    the number 10 followed by an identifier. The digit text is kept exactly,
    since a BigInt has no floating-point limit. }

  { Check for Hex (0x), Binary (0b), Octal (0o) }
  if (PeekChar() = Ord('0')) and ((PeekNextChar() = Ord('x')) or (PeekNextChar() = Ord('X'))) then
  begin
    AdvanceChar(); { 0 }
    AdvanceChar(); { x }
    while (not IsAtEnd()) and IsHexDigit(PeekChar()) do
      AdvanceChar();
    numStr := Copy(FSource, startPos, FPos - startPos);
    if HasBigIntSuffix() then
    begin
      AdvanceChar(); { consume 'n' }
      Result := MakeToken(tkNumber, numStr, startLine, startCol, startPos);
      Result.IsBigInt := True;
      Result.BigIntValue := BigIntFromRadix(Copy(numStr, 2, Length(numStr) - 2), 16);
      Exit;
    end;
    val := StrToInt64('$' + Copy(numStr, 2, Length(numStr) - 2));
    Result := MakeToken(tkNumber, numStr, startLine, startCol, startPos);
    Result.NumberValue := val;
    Exit;
  end;

  if (PeekChar() = Ord('0')) and ((PeekNextChar() = Ord('b')) or (PeekNextChar() = Ord('B'))) then
  begin
    AdvanceChar(); { 0 }
    AdvanceChar(); { b }
    val := 0.0;
    while (not IsAtEnd()) and ((PeekChar() = Ord('0')) or (PeekChar() = Ord('1'))) do
    begin
      val := val * 2.0 + (Int32(AdvanceChar()) - Ord('0'));
    end;
    numStr := Copy(FSource, startPos, FPos - startPos);
    if HasBigIntSuffix() then
    begin
      AdvanceChar();
      Result := MakeToken(tkNumber, numStr, startLine, startCol, startPos);
      Result.IsBigInt := True;
      Result.BigIntValue := BigIntFromRadix(Copy(numStr, 2, Length(numStr) - 2), 2);
      Exit;
    end;
    Result := MakeToken(tkNumber, numStr, startLine, startCol, startPos);
    Result.NumberValue := val;
    Exit;
  end;

  if (PeekChar() = Ord('0')) and ((PeekNextChar() = Ord('o')) or (PeekNextChar() = Ord('O'))) then
  begin
    AdvanceChar(); { 0 }
    AdvanceChar(); { o }
    val := 0.0;
    while (not IsAtEnd()) and IsOctalDigit(PeekChar()) do
    begin
      val := val * 8.0 + (Int32(AdvanceChar()) - Ord('0'));
    end;
    numStr := Copy(FSource, startPos, FPos - startPos);
    if HasBigIntSuffix() then
    begin
      AdvanceChar();
      Result := MakeToken(tkNumber, numStr, startLine, startCol, startPos);
      Result.IsBigInt := True;
      Result.BigIntValue := BigIntFromRadix(Copy(numStr, 2, Length(numStr) - 2), 8);
      Exit;
    end;
    Result := MakeToken(tkNumber, numStr, startLine, startCol, startPos);
    Result.NumberValue := val;
    Exit;
  end;

  { Decimal integer part }
  while (not IsAtEnd()) do
  begin
    if IsDigit(PeekChar()) then
      AdvanceChar()
    else if PeekChar() = Ord('_') then
      AdvanceChar()
    else
      Break;
  end;

  { Fractional part }
  hasFraction := False;
  if (PeekChar() = Ord('.')) and IsDigit(PeekNextChar()) then
  begin
    hasFraction := True;
    AdvanceChar(); { Consume '.' }
    while (not IsAtEnd()) do
    begin
      if IsDigit(PeekChar()) then
        AdvanceChar()
      else if PeekChar() = Ord('_') then
        AdvanceChar()
      else
        Break;
    end;
  end;

  { Scientific exponent: e or E }
  if (PeekChar() = Ord('e')) or (PeekChar() = Ord('E')) then
  begin
    hasExponent := True;
    AdvanceChar();
    if (PeekChar() = Ord('+')) or (PeekChar() = Ord('-')) then
      AdvanceChar();
    while (not IsAtEnd()) do
    begin
      if IsDigit(PeekChar()) then
        AdvanceChar()
      else if PeekChar() = Ord('_') then
        AdvanceChar()
      else
        Break;
    end;
  end;

  numStr := Copy(FSource, startPos, FPos - startPos);
  { Remove numeric separators }
  numStr := ReplaceAll(numStr, '_', '');

  { A leading zero followed by another digit is a legacy octal/decimal literal.
    Strict mode rejects it; sloppy mode keeps the historical octal value when
    every digit is 0-7. }
  if (Length(numStr) > 1) and (numStr[0] = Ord('0')) and
     IsDigit(numStr[1]) and (not hasFraction) and (not hasExponent) then
  begin
    Result := MakeToken(tkNumber, numStr, startLine, startCol, startPos);
    Result.IsLegacyOctal := True;
    val := 0.0;
    hasFraction := False;
    for i := 1 to Length(numStr) - 1 do
      if (numStr[i] = Ord('8')) or (numStr[i] = Ord('9')) then
        hasFraction := True;
    if not hasFraction then
    begin
      for i := 1 to Length(numStr) - 1 do
        val := val * 8.0 + (Int32(numStr[i]) - Ord('0'));
    end
    else if not JSTryStrToNumber(numStr, val) then
      val := 0.0;
    Result.NumberValue := val;
    Exit;
  end;

  if HasBigIntSuffix() then
  begin
    { A BigInt literal must be an integer: `1.5n` and `1e3n` are SyntaxErrors. }
    if hasFraction or hasExponent then
      Exit(MakeError('Invalid BigInt literal', startLine, startCol, startPos));
    AdvanceChar(); { consume 'n' }
    Result := MakeToken(tkNumber, numStr, startLine, startCol, startPos);
    Result.IsBigInt := True;
    Result.BigIntValue := BigIntNormalize(numStr);
    Exit;
  end;
  { The host parser is off by an ulp for some literals (for example 1e126), so
    literals go through the correctly rounded parser. }
  if not JSTryStrToNumber(numStr, val) then
    val := 0.0;

  Result := MakeToken(tkNumber, numStr, startLine, startCol, startPos);
  Result.NumberValue := val;
end;

function TFloriaJSLexer.ScanString(AQuote: Byte): TFloriaJSToken;
var
  startPos, startCol, startLine: Int32;
  sb: string;
  c, esc: Byte;
  hexCode: string;
  valInt, i, maxDigits, digitValue: Int32;
  legacyOctalEscape: Boolean;
begin
  startPos := FPos;
  startLine := FLine;
  startCol := FColumn;
  legacyOctalEscape := False;

  AdvanceChar(); { Consume opening quote }
  sb := '';

  while not IsAtEnd() do
  begin
    c := AdvanceChar();
    if c = AQuote then
    begin
      Result := MakeToken(tkString, sb, startLine, startCol, startPos);
      Result.IsLegacyOctalEscape := legacyOctalEscape;
      Exit;
    end
    else if c = Ord('\') then
    begin
      if IsAtEnd() then
        Exit(MakeError('Unterminated escape sequence in string literal', startLine, startCol, startPos));

      esc := AdvanceChar();
      case Chr(esc) of
        'n':  sb := sb + #10;
        'r':  sb := sb + #13;
        't':  sb := sb + #9;
        'b':  sb := sb + #8;
        'f':  sb := sb + #12;
        'v':  sb := sb + #11;
        '0':
        begin
          if IsDigit(PeekChar()) then
            legacyOctalEscape := True;
          if IsOctalDigit(PeekChar()) then
          begin
            valInt := 0;
            i := 1;
            while (i < 3) and IsOctalDigit(PeekChar()) do
            begin
              valInt := valInt * 8 + (Int32(AdvanceChar()) - Ord('0'));
              Inc(i);
            end;
            AppendUTF8CodePoint(sb, UInt32(valInt));
          end
          else
            sb := sb + #0;
        end;
        '1', '2', '3', '4', '5', '6', '7':
        begin
          legacyOctalEscape := True;
          valInt := Int32(esc) - Ord('0');
          if (esc >= Ord('4')) and (esc <= Ord('7')) then
            maxDigits := 2
          else
            maxDigits := 3;
          i := 1;
          while (i < maxDigits) and IsOctalDigit(PeekChar()) do
          begin
            valInt := valInt * 8 + (Int32(AdvanceChar()) - Ord('0'));
            Inc(i);
          end;
          AppendUTF8CodePoint(sb, UInt32(valInt));
        end;
        '8', '9':
        begin
          legacyOctalEscape := True;
          sb := sb + Chr(esc);
        end;
        '\':  sb := sb + '\';
        '''': sb := sb + '''';
        '"':  sb := sb + '"';
        'x':
        begin
          hexCode := Chr(AdvanceChar());
          hexCode := hexCode + Chr(AdvanceChar());
          if TryStrToInt('$' + hexCode, valInt) then
            { A \xNN escape denotes a code point, not a raw byte. }
            AppendUTF8CodePoint(sb, UInt32(valInt))
          else
            sb := sb + '\x' + hexCode;
        end;
        'u':
        begin
          if PeekChar() = Ord('{') then
          begin
            AdvanceChar(); // Consume opening brace
            valInt := 0;
            i := 0;
            while (not IsAtEnd()) and (PeekChar() <> Ord('}')) do
            begin
              c := AdvanceChar();
              if not IsHexDigit(c) then
                Exit(MakeError('Invalid Unicode code point escape in string literal', startLine, startCol, startPos));
              if c <= Ord('9') then
                digitValue := Int32(c) - Ord('0')
              else if c <= Ord('F') then
                digitValue := Int32(c) - Ord('A') + 10
              else
                digitValue := Int32(c) - Ord('a') + 10;
              if valInt > ($10FFFF - digitValue) div 16 then
                Exit(MakeError('Unicode code point escape out of range in string literal', startLine, startCol, startPos));
              valInt := valInt * 16 + digitValue;
              Inc(i);
            end;
            if (i = 0) or IsAtEnd() then
              Exit(MakeError('Invalid Unicode code point escape in string literal', startLine, startCol, startPos));
            AdvanceChar(); // Consume closing brace
            AppendUTF8CodePoint(sb, UInt32(valInt));
          end
          else
          begin
            hexCode := Chr(AdvanceChar());
            hexCode := hexCode + Chr(AdvanceChar());
            hexCode := hexCode + Chr(AdvanceChar());
            hexCode := hexCode + Chr(AdvanceChar());
            if TryStrToInt('$' + hexCode, valInt) then
              AppendUTF8CodePoint(sb, UInt32(valInt))
            else
              sb := sb + '\u' + hexCode;
          end;
        end;
      else
        sb := sb + Chr(esc);
      end;
    end
    else
      sb := sb + Chr(c);
  end;

  Result := MakeError('Unterminated string literal', startLine, startCol, startPos);
end;

function TFloriaJSLexer.ScanTemplateString(AFromExpression: Boolean = False): TFloriaJSToken;
var
  startPos, startCol, startLine: Int32;
  sb: string;
  c, esc: Byte;
begin
  startPos := FPos;
  startLine := FLine;
  startCol := FColumn;

  if not AFromExpression then
    AdvanceChar(); // Consume opening backtick

  sb := '';

  while not IsAtEnd() do
  begin
    c := AdvanceChar();
    if c = Ord('`') then
    begin
      if AFromExpression then
        Result := MakeToken(tkTemplateTail, sb, startLine, startCol, startPos)
      else
        Result := MakeToken(tkTemplateString, sb, startLine, startCol, startPos);
      Exit;
    end
    else if (c = Ord('$')) and (PeekChar() = Ord('{')) then
    begin
      AdvanceChar(); // Consume '{'
      SetLength(FBraceStack, Length(FBraceStack) + 1);
      FBraceStack[High(FBraceStack)] := True;

      if AFromExpression then
        Result := MakeToken(tkTemplateMiddle, sb, startLine, startCol, startPos)
      else
        Result := MakeToken(tkTemplateHead, sb, startLine, startCol, startPos);
      Exit;
    end
    else if c = Ord('\') then
    begin
      if IsAtEnd() then Break;
      esc := AdvanceChar();
      if ((esc >= Ord('1')) and (esc <= Ord('9'))) or ((esc = Ord('0')) and IsDigit(PeekChar())) then
        Exit(MakeError('SyntaxError: Octal escape sequences are not allowed in template literals', startLine, startCol, startPos));
      case Chr(esc) of
        '`': sb := sb + '`';
        '$': sb := sb + '$';
        '\': sb := sb + '\';
        'n': sb := sb + #10;
        'r': sb := sb + #13;
        't': sb := sb + #9;
        'b': sb := sb + #8;
        'f': sb := sb + #12;
        '0': sb := sb + #0;
      else
        sb := sb + Chr(esc);
      end;
    end
    else
      sb := sb + Chr(c);
  end;

  Result := MakeError('Unterminated template string literal', startLine, startCol, startPos);
end;

function TFloriaJSLexer.ScanComment(): TFloriaJSToken;
var
  startPos, startCol, startLine: Int32;
  txt: string;
begin
  startPos := FPos;
  startLine := FLine;
  startCol := FColumn;

  AdvanceChar(); { Consume initial '/' }

  if PeekChar() = Ord('/') then
  begin
    { Single line comment: // ... }
    AdvanceChar();
    while (not IsAtEnd()) and (PeekChar() <> 10) do
      AdvanceChar();
    txt := Copy(FSource, startPos, FPos - startPos);
    Result := MakeToken(tkComment, txt, startLine, startCol, startPos);
  end
  else if PeekChar() = Ord('*') then
  begin
    { Multi-line comment: /* ... */ }
    AdvanceChar();
    while not IsAtEnd() do
    begin
      if (PeekChar() = Ord('*')) and (PeekNextChar() = Ord('/')) then
      begin
        AdvanceChar();
        AdvanceChar();
        Break;
      end;
      AdvanceChar();
    end;
    txt := Copy(FSource, startPos, FPos - startPos);
    Result := MakeToken(tkComment, txt, startLine, startCol, startPos);
  end
  else
    Result := MakeError('Invalid comment scanner state', startLine, startCol, startPos);
end;

function TFloriaJSLexer.IsRegexAllowed(): Boolean;
begin
  case FLastTokenKind of
    tkIdentifier, tkNumber, tkString, tkTemplateTail,
    tkRParen, tkRBracket, tkRBrace,
    tkPlusPlus, tkMinusMinus:
      Result := False;
  else
    Result := True;
  end;
end;

function TFloriaJSLexer.ScanRegExp(AStartLine, AStartCol, AStartPos: Int32): TFloriaJSToken;
var
  pat, flags: string;
  inClass: Boolean;
  ch: Byte;
begin
  pat := '';
  flags := '';
  inClass := False;
  while not IsAtEnd() do
  begin
    ch := AdvanceChar();
    if ch = Ord('\') then
    begin
      pat := pat + '\';
      if not IsAtEnd() then
        pat := pat + Chr(AdvanceChar());
    end
    else if ch = Ord('[') then
    begin
      inClass := True;
      pat := pat + '[';
    end
    else if ch = Ord(']') then
    begin
      inClass := False;
      pat := pat + ']';
    end
    else if (ch = Ord('/')) and not inClass then
      Break
    else if (ch = 10) or (ch = 13) then
      Exit(MakeError('Unterminated regular expression literal', AStartLine, AStartCol, AStartPos))
    else
      pat := pat + Chr(ch);
  end;

  while not IsAtEnd() and (((PeekChar() >= Ord('a')) and (PeekChar() <= Ord('z'))) or
        ((PeekChar() >= Ord('A')) and (PeekChar() <= Ord('Z')))) do
    flags := flags + Chr(AdvanceChar());

  Result := MakeToken(tkRegExp, pat + #0 + flags, AStartLine, AStartCol, AStartPos);
end;

function TFloriaJSLexer.NextToken(): TFloriaJSToken;
var
  startLine, startCol, startPos: Int32;
  c: Byte;
begin
  if FHasPeeked then
  begin
    FHasPeeked := False;
    Exit(FPeekedToken);
  end;

  while True do
  begin
    SkipWhitespace();

    if IsAtEnd() then
      Exit(MakeToken(tkEOF, '', FLine, FColumn, FPos));

    startPos := FPos;
    startLine := FLine;
    startCol := FColumn;
    c := PeekChar();

    { Comments: // and /* */ }
    if (c = Ord('/')) and ((PeekNextChar() = Ord('/')) or (PeekNextChar() = Ord('*'))) then
    begin
      ScanComment();
      Continue; { Skip comment and continue to next token }
    end;

    { A private name: `#x`. }
    if (c = Ord('#')) and (not IsAtEnd()) and IsIdentStart(PeekNextChar()) then
      Exit(ScanPrivateName());

    { Identifiers and Keywords }
    if IsIdentStart(c) or ((c = Ord('\')) and (PeekNextChar() = Ord('u'))) then
      Exit(ScanIdentifierOrKeyword());

    { Numbers (including leading dot floats like .5) }
    if IsDigit(c) or ((c = Ord('.')) and IsDigit(PeekNextChar())) then
      Exit(ScanNumber());

    { Strings: ' or " }
    if (c = Ord('''')) or (c = Ord('"')) then
      Exit(ScanString(c));

    { Template Strings: ` }
    if c = Ord('`') then
      Exit(ScanTemplateString());

    { Operators and Punctuation }
    AdvanceChar();

    case Chr(c) of
      '(': Exit(MakeToken(tkLParen, '(', startLine, startCol, startPos));
      ')': Exit(MakeToken(tkRParen, ')', startLine, startCol, startPos));
      '{':
      begin
        if Length(FBraceStack) > 0 then
        begin
          SetLength(FBraceStack, Length(FBraceStack) + 1);
          FBraceStack[High(FBraceStack)] := False;
        end;
        Exit(MakeToken(tkLBrace, '{', startLine, startCol, startPos));
      end;

      '}':
      begin
        if Length(FBraceStack) > 0 then
        begin
          if FBraceStack[High(FBraceStack)] = True then
          begin
            SetLength(FBraceStack, Length(FBraceStack) - 1);
            Exit(ScanTemplateString(True));
          end
          else
            SetLength(FBraceStack, Length(FBraceStack) - 1);
        end;
        Exit(MakeToken(tkRBrace, '}', startLine, startCol, startPos));
      end;

      '[': Exit(MakeToken(tkLBracket, '[', startLine, startCol, startPos));
      ']': Exit(MakeToken(tkRBracket, ']', startLine, startCol, startPos));
      ';': Exit(MakeToken(tkSemicolon, ';', startLine, startCol, startPos));
      ',': Exit(MakeToken(tkComma, ',', startLine, startCol, startPos));
      ':': Exit(MakeToken(tkColon, ':', startLine, startCol, startPos));
      '~': Exit(MakeToken(tkBitNot, '~', startLine, startCol, startPos));

      '.':
      begin
        if (PeekChar() = Ord('.')) and (PeekNextChar() = Ord('.')) then
        begin
          AdvanceChar();
          AdvanceChar();
          Exit(MakeToken(tkEllipsis, '...', startLine, startCol, startPos));
        end;
        Exit(MakeToken(tkDot, '.', startLine, startCol, startPos));
      end;

      '?':
      begin
        if MatchChar('?') then
        begin
          if MatchChar('=') then
            Exit(MakeToken(tkNullishAssign, '??=', startLine, startCol, startPos))
          else
            Exit(MakeToken(tkNullish, '??', startLine, startCol, startPos));
        end
        else if MatchChar('.') then
        begin
          { Optional chaining: ?. must not be confused with ternary ? followed by
            numeric property access. If followed by a digit, treat as ?.ternary
            is handled elsewhere, but simply prefer ?. in that ambiguous form. }
          if (FPos < Length(FSource)) and IsDigit(FSource[FPos]) then
            Exit(MakeToken(tkQuestion, '?', startLine, startCol, startPos))
          else
            Exit(MakeToken(tkQuestionDot, '?.', startLine, startCol, startPos));
        end
        else
          Exit(MakeToken(tkQuestion, '?', startLine, startCol, startPos));
      end;

      '+':
      begin
        if MatchChar('+') then
          Exit(MakeToken(tkPlusPlus, '++', startLine, startCol, startPos))
        else if MatchChar('=') then
          Exit(MakeToken(tkPlusAssign, '+=', startLine, startCol, startPos))
        else
          Exit(MakeToken(tkPlus, '+', startLine, startCol, startPos));
      end;

      '-':
      begin
        if MatchChar('-') then
          Exit(MakeToken(tkMinusMinus, '--', startLine, startCol, startPos))
        else if MatchChar('=') then
          Exit(MakeToken(tkMinusAssign, '-=', startLine, startCol, startPos))
        else
          Exit(MakeToken(tkMinus, '-', startLine, startCol, startPos));
      end;

      '*':
      begin
        if MatchChar('*') then
        begin
          if MatchChar('=') then
            Exit(MakeToken(tkPowerAssign, '**=', startLine, startCol, startPos))
          else
            Exit(MakeToken(tkPower, '**', startLine, startCol, startPos));
        end
        else if MatchChar('=') then
          Exit(MakeToken(tkMultiplyAssign, '*=', startLine, startCol, startPos))
        else
          Exit(MakeToken(tkMultiply, '*', startLine, startCol, startPos));
      end;

      '/':
      begin
        if MatchChar('=') then
          Exit(MakeToken(tkDivideAssign, '/=', startLine, startCol, startPos))
        else if IsRegexAllowed() then
          Exit(ScanRegExp(startLine, startCol, startPos))
        else
          Exit(MakeToken(tkDivide, '/', startLine, startCol, startPos));
      end;

      '%':
      begin
        if MatchChar('=') then
          Exit(MakeToken(tkModuloAssign, '%=', startLine, startCol, startPos))
        else
          Exit(MakeToken(tkModulo, '%', startLine, startCol, startPos));
      end;

      '=':
      begin
        if MatchChar('=') then
        begin
          if MatchChar('=') then
            Exit(MakeToken(tkStrictEqual, '===', startLine, startCol, startPos))
          else
            Exit(MakeToken(tkEqual, '==', startLine, startCol, startPos));
        end
        else if MatchChar('>') then
          Exit(MakeToken(tkArrow, '=>', startLine, startCol, startPos))
        else
          Exit(MakeToken(tkAssign, '=', startLine, startCol, startPos));
      end;

      '!':
      begin
        if MatchChar('=') then
        begin
          if MatchChar('=') then
            Exit(MakeToken(tkStrictNotEqual, '!==', startLine, startCol, startPos))
          else
            Exit(MakeToken(tkNotEqual, '!=', startLine, startCol, startPos));
        end
        else
          Exit(MakeToken(tkNot, '!', startLine, startCol, startPos));
      end;

      '<':
      begin
        if MatchChar('<') then
        begin
          if MatchChar('=') then
            Exit(MakeToken(tkShiftLeftAssign, '<<=', startLine, startCol, startPos));
          Exit(MakeToken(tkShiftLeft, '<<', startLine, startCol, startPos));
        end
        else if MatchChar('=') then
          Exit(MakeToken(tkLessEqual, '<=', startLine, startCol, startPos))
        else
          Exit(MakeToken(tkLessThan, '<', startLine, startCol, startPos));
      end;

      '>':
      begin
        if MatchChar('>') then
        begin
          if MatchChar('>') then
          begin
            if MatchChar('=') then
              Exit(MakeToken(tkShiftRightUnsignedAssign, '>>>=', startLine, startCol, startPos));
            Exit(MakeToken(tkShiftRightUnsigned, '>>>', startLine, startCol, startPos));
          end
          else if MatchChar('=') then
            Exit(MakeToken(tkShiftRightAssign, '>>=', startLine, startCol, startPos))
          else
            Exit(MakeToken(tkShiftRight, '>>', startLine, startCol, startPos));
        end
        else if MatchChar('=') then
          Exit(MakeToken(tkGreaterEqual, '>=', startLine, startCol, startPos))
        else
          Exit(MakeToken(tkGreaterThan, '>', startLine, startCol, startPos));
      end;

      '&':
      begin
        if MatchChar('&') then
        begin
          if MatchChar('=') then
            Exit(MakeToken(tkAndAssign, '&&=', startLine, startCol, startPos));
          Exit(MakeToken(tkAnd, '&&', startLine, startCol, startPos));
        end
        else if MatchChar('=') then
          Exit(MakeToken(tkBitAndAssign, '&=', startLine, startCol, startPos))
        else
          Exit(MakeToken(tkBitAnd, '&', startLine, startCol, startPos));
      end;

      '|':
      begin
        if MatchChar('|') then
        begin
          if MatchChar('=') then
            Exit(MakeToken(tkOrAssign, '||=', startLine, startCol, startPos));
          Exit(MakeToken(tkOr, '||', startLine, startCol, startPos));
        end
        else if MatchChar('=') then
          Exit(MakeToken(tkBitOrAssign, '|=', startLine, startCol, startPos))
        else
          Exit(MakeToken(tkBitOr, '|', startLine, startCol, startPos));
      end;

      '^':
      begin
        if MatchChar('=') then
          Exit(MakeToken(tkBitXorAssign, '^=', startLine, startCol, startPos))
        else
          Exit(MakeToken(tkBitXor, '^', startLine, startCol, startPos));
      end;

    else
      Exit(MakeError('Unexpected character: ''' + Chr(c) + '''', startLine, startCol, startPos));
    end;
  end;
end;

function TFloriaJSLexer.PeekToken(): TFloriaJSToken;
begin
  if not FHasPeeked then
  begin
    FPeekedToken := NextToken();
    FHasPeeked := True;
  end;
  Result := FPeekedToken;
end;

static function TFloriaJSLexer.TokenKindToString(AKind: TFloriaJSTokenKind): string;
begin
  case AKind of
    tkEOF:            Result := 'EOF';
    tkError:          Result := 'Error';
    tkReserved:       Result := 'Reserved';
  tkImport:         Result := 'import';
  tkExport:         Result := 'export';
  tkFrom:           Result := 'from';
  tkAs:             Result := 'as';
    tkComment:        Result := 'Comment';
    tkIdentifier:     Result := 'Identifier';
    tkPrivateName:    Result := 'PrivateName';
    tkNumber:         Result := 'Number';
    tkString:         Result := 'String';
    tkRegExp:         Result := 'RegExp';
    tkTemplateString: Result := 'TemplateString';
    tkTemplateHead:   Result := 'TemplateHead';
    tkTemplateMiddle: Result := 'TemplateMiddle';
    tkTemplateTail:   Result := 'TemplateTail';
    tkLet:            Result := 'let';
    tkConst:          Result := 'const';
    tkVar:            Result := 'var';
    tkFunction:       Result := 'function';
    tkAsync:          Result := 'async';
    tkAwait:          Result := 'await';
    tkYield:          Result := 'yield';
    tkReturn:         Result := 'return';
    tkIf:             Result := 'if';
    tkElse:           Result := 'else';
    tkFor:            Result := 'for';
    tkWhile:          Result := 'while';
    tkDo:             Result := 'do';
    tkBreak:          Result := 'break';
    tkContinue:       Result := 'continue';
    tkSwitch:         Result := 'switch';
    tkCase:           Result := 'case';
    tkDefault:        Result := 'default';
    tkTry:            Result := 'try';
    tkCatch:          Result := 'catch';
    tkFinally:        Result := 'finally';
    tkThrow:          Result := 'throw';
    tkNew:            Result := 'new';
    tkThis:           Result := 'this';
    tkTypeof:         Result := 'typeof';
    tkDelete:         Result := 'delete';
    tkIn:             Result := 'in';
    tkOf:             Result := 'of';
    tkInstanceof:     Result := 'instanceof';
    tkTrue:           Result := 'true';
    tkFalse:          Result := 'false';
    tkNull:           Result := 'null';
    tkUndefined:      Result := 'undefined';
    tkDebugger:       Result := 'debugger';
    tkVoid:           Result := 'void';
    tkWith:           Result := 'with';
    tkClass:          Result := 'class';
    tkExtends:        Result := 'extends';
    tkSuper:          Result := 'super';
    tkStatic:         Result := 'static';
    tkLParen:         Result := '(';
    tkRParen:         Result := ')';
    tkLBrace:         Result := '{';
    tkRBrace:         Result := '}';
    tkLBracket:       Result := '[';
    tkRBracket:       Result := ']';
    tkSemicolon:      Result := ';';
    tkColon:          Result := ':';
    tkComma:          Result := ',';
    tkDot:            Result := '.';
    tkEllipsis:       Result := '...';
    tkQuestion:       Result := '?';
    tkQuestionDot:    Result := '?.';
    tkAssign:         Result := '=';
    tkPlus:           Result := '+';
    tkPlusPlus:       Result := '++';
    tkPlusAssign:     Result := '+=';
    tkMinus:          Result := '-';
    tkMinusMinus:     Result := '--';
    tkMinusAssign:    Result := '-=';
    tkMultiply:       Result := '*';
    tkPower:          Result := '**';
    tkPowerAssign:    Result := '**=';
    tkMultiplyAssign: Result := '*=';
    tkDivide:         Result := '/';
    tkDivideAssign:   Result := '/=';
    tkModulo:         Result := '%';
    tkModuloAssign:   Result := '%=';
    tkEqual:          Result := '==';
    tkStrictEqual:    Result := '===';
    tkNotEqual:       Result := '!=';
    tkStrictNotEqual: Result := '!==';
    tkLessThan:       Result := '<';
    tkLessEqual:      Result := '<=';
    tkGreaterThan:    Result := '>';
    tkGreaterEqual:   Result := '>=';
    tkNot:            Result := '!';
    tkAnd:            Result := '&&';
    tkOr:             Result := '||';
    tkNullish:        Result := '??';
    tkNullishAssign:  Result := '??=';
    tkAndAssign:      Result := '&&=';
    tkOrAssign:       Result := '||=';
    tkBitAnd:         Result := '&';
    tkBitOr:          Result := '|';
    tkBitXor:         Result := '^';
    tkBitNot:         Result := '~';
    tkShiftLeft:      Result := '<<';
    tkShiftRight:     Result := '>>';
    tkShiftRightUnsigned: Result := '>>>';
    tkBitAndAssign:   Result := '&=';
    tkBitOrAssign:    Result := '|=';
    tkBitXorAssign:   Result := '^=';
    tkShiftLeftAssign: Result := '<<=';
    tkShiftRightAssign: Result := '>>=';
    tkShiftRightUnsignedAssign: Result := '>>>=';
    tkArrow:          Result := '=>';
  else
    Result := 'Unknown';
  end;
end;

end.
