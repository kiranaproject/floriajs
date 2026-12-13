{ ************************************************************************** }
{                                                                          }
{   Floria JS (floriajs) — JavaScript Number Formatting & Parsing          }
{                                                                          }
{   ECMAScript-compatible double-to-string and string-to-double            }
{   conversion, done on exact decimal digit strings.                       }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

unit floria.js.number;

{ JavaScript numbers are IEEE-754 doubles, and both directions of conversion
  are observable from a script (`String(x)`, `Number(s)`, and anything that
  stringifies a number). The host formatter and parser are not correctly
  rounded for every value on every target, so this unit converts through exact
  decimal digit strings instead:

  - `JSNumberToStr` produces the shortest decimal that round-trips, in the
    fixed/scientific notation ECMAScript specifies.
  - `JSTryStrToNumber` produces the nearest double, ties to even.

  All arithmetic is on digit strings, so no step can drift. }

interface
uses SysUtils, Math, StrUtils;

{ ECMAScript Number::toString. }
function JSNumberToStr(const V: Float64): string;

{ ---------------- arbitrary-precision integers ----------------

  BigInts are canonical signed decimal strings: an optional '-' followed by
  digits with no leading zeros ('0' for zero). These helpers implement the
  arithmetic the language needs; all of them are exact at any size. }

{ Canonicalises a digit string: strips leading zeros and normalises "-0". }
function BigIntNormalize(const ADigits: string): string;
function BigIntAdd(const A, B: string): string;
function BigIntSub(const A, B: string): string;
function BigIntMul(const A, B: string): string;
{ Truncating division. Raises EDivByZero when B is zero. }
function BigIntDiv(const A, B: string): string;
{ Remainder with the sign of the dividend, as JavaScript's % requires. }
function BigIntMod(const A, B: string): string;
function BigIntIsNegative(const A: string): Boolean;
function BigIntCompare(const A, B: string): Int32;
function BigIntNegate(const A: string): string;
function BigIntToString(const A: string): string;
function BigIntBitAnd(const A, B: string): string;
function BigIntBitOr(const A, B: string): string;
function BigIntBitXor(const A, B: string): string;
function BigIntShiftLeft(const A: string; AShift: Int32): string;
function BigIntShiftRight(const A: string; AShift: Int32): string;

function JSNaN(): Float64;
function JSInfinity(): Float64;

{ Number.prototype.toFixed: fixed-point notation with ADigits decimals. }
function JSNumberToFixed(const V: Float64; ADigits: Int32): string;
{ Number.prototype.toPrecision: APrecision significant digits. }
function JSNumberToPrecision(const V: Float64; APrecision: Int32): string;
{ Number.prototype.toExponential: exponential notation with ADigits decimals. }
function JSNumberToExponential(const V: Float64; ADigits: Int32): string;

{ Appends the UTF-8 encoding of ACode to AResult. Assigning a WideChar above
  0x7F to a UTF-8 string yields '?', which silently replaces every non-ASCII
  character, so callers must encode explicitly. }
procedure AppendUTF8CodePoint(var AResult: string; ACode: UInt32);
{ Converts a digit string in ARadix (2, 8, or 16) to a canonical decimal string. }
function BigIntFromRadix(const ADigits: string; ARadix: Int32): string;
{ True when the BigInt equals the double exactly. The double is converted to an
  integer first, so 2n == 2.0 holds while 2n == 2.5 does not. }
function BigIntEqualsDouble(const ADigits: string; V: Float64): Boolean;

{ Parses a JavaScript decimal numeral ("[+-]digits[.digits][e[+-]digits]") to
  the nearest double, ties to even. Returns False when the text is not a valid
  numeral. }
function JSTryStrToNumber(const S: string; out V: Float64): Boolean;

{ Number::toString(radix) for radix 2..36. The integer part is exact; the
  fractional part is expanded digit by digit until it terminates or the
  available precision is exhausted, as ECMAScript specifies. }
function JSNumberToRadixStr(const V: Float64; ARadix: Int32): string;

implementation

const
  EXP_MASK = UInt64($7FF0000000000000);
  MANTISSA_MASK = UInt64($000FFFFFFFFFFFFF);

{ Reinterprets IEEE-754 bits without variant records. }
function DoubleToBits(const V: Float64): UInt64;
var
  tmp: Float64;
begin
  tmp := V;
  Result := 0;
  Move(tmp, Result, 8);
end;

function BitsToDouble(const Q: UInt64): Float64;
var
  tmp: UInt64;
begin
  tmp := Q;
  Result := 0.0;
  Move(tmp, Result, 8);
end;

function JSNaN(): Float64;
begin
  Result := BitsToDouble(UInt64($7FF8000000000000));
end;

function JSInfinity(): Float64;
begin
  Result := BitsToDouble(EXP_MASK);
end;

type

  { Exact decimal: value = (-1)^Neg * Digits * 10^P, with Digits free of
    leading and trailing zeros. }
  TDecimal = record
    Neg: Boolean;
    Digits: string;
    P: Int32;
  end;

{ ---------------- digit-string helpers ---------------- }

function MulDigits(const ADigits: string; AMul: UInt64): string;
var
  i: Int32;
  carry, cur: UInt64;
begin
  if (ADigits = '0') or (AMul = 0) then Exit('0');
  Result := '';
  carry := 0;
  for i := Length(ADigits) - 1 downto 0 do
  begin
    cur := UInt64(ADigits[i] - Ord('0')) * AMul + carry;
    Result := Chr(Ord('0') + Int32(cur mod 10)) + Result;
    carry := cur div 10;
  end;
  while carry > 0 do
  begin
    Result := Chr(Ord('0') + Int32(carry mod 10)) + Result;
    carry := carry div 10;
  end;
end;

function StripLeadingZeros(const S: string): string;
var
  i: Int32;
begin
  i := 0;
  while (i < Length(S) - 1) and (S[i] = Ord('0')) do
    Inc(i);
  Result := Copy(S, i, Length(S) - i);
end;

function IncDigits(const S: string): string;
var
  i: Int32;
begin
  Result := S;
  i := Length(Result) - 1;
  while i >= 0 do
  begin
    if Result[i] = Ord('9') then
    begin
      Result[i] := Ord('0');
      Dec(i);
    end
    else
    begin
      Result[i] := Result[i] + 1;
      Exit;
    end;
  end;
  Result := '1' + Result;
end;

function DecDigits(const S: string): string;
var
  i: Int32;
begin
  Result := S;
  i := Length(Result) - 1;
  while i >= 0 do
  begin
    if Result[i] = Ord('0') then
    begin
      Result[i] := Ord('9');
      Dec(i);
    end
    else
    begin
      Result[i] := Result[i] - 1;
      Exit(StripLeadingZeros(Result));
    end;
  end;
  Result := '0';
end;

function Pow10Digits(AExp: Int32): string;
begin
  Result := '1' + DupeString('0', AExp);
end;

{ ---------------- exact decimals ---------------- }

function DecZero(): TDecimal;
begin
  Result.Neg := False;
  Result.Digits := '0';
  Result.P := 0;
end;

function DecMake(const ADigits: string; AP: Int32; ANeg: Boolean): TDecimal;
var
  shift: Int32;
begin
  Result.Neg := ANeg;
  Result.P := AP;
  Result.Digits := StripLeadingZeros(ADigits);
  if (Result.Digits = '') or (Result.Digits = '0') then Exit(DecZero());
  shift := 0;
  while (Length(Result.Digits) > 1) and (Result.Digits[Length(Result.Digits) - 1] = Ord('0')) do
  begin
    Delete(Result.Digits, Length(Result.Digits) - 1, 1);
    Inc(shift);
  end;
  Inc(Result.P, shift);
end;

{ Exact decimal of a positive finite double. }
function DecFromDouble(const V: Float64): TDecimal;
var
  q: UInt64;
  biased: Int32;
  m: UInt64;
  e, k: Int32;
  d: TDecimal;
begin
  Result := DecZero();
  if IsNaN(V) or IsInfinite(V) or (V = 0) then Exit;

  q := DoubleToBits(Abs(V));
  biased := Int32((q and EXP_MASK) shr 52);
  m := q and MANTISSA_MASK;
  if biased = 0 then
    e := -1074                     { subnormal: no implicit leading bit }
  else
  begin
    m := m or (UInt64(1) shl 52);   { implicit leading bit }
    e := biased - 1075;
  end;
  if m = 0 then Exit;

  d := DecMake(IntToStr(Int64(m)), 0, False);
  if e >= 0 then
  begin
    while e >= 31 do
    begin
      d := DecMake(MulDigits(d.Digits, UInt64(1) shl 31), d.P, False);
      Dec(e, 31);
    end;
    if e > 0 then
      d := DecMake(MulDigits(d.Digits, UInt64(1) shl e), d.P, False);
    Exit(d);
  end;

  { m / 2^k = m * 5^k / 10^k. }
  k := -e;
  while k >= 13 do
  begin
    d := DecMake(MulDigits(d.Digits, 1220703125), d.P, False); { 5^13 }
    Dec(k, 13);
  end;
  if k > 0 then
    d := DecMake(MulDigits(d.Digits, UInt64(Trunc(Power(5, k)))), d.P, False);
  Result := DecMake(d.Digits, d.P - (-e), False);
end;

function CompareAbs(const A, B: TDecimal): Int32;
var
  da, db: string;
  i, len, ea, eb: Int32;
begin
  if A.Digits = '0' then
  begin
    if B.Digits = '0' then Exit(0);
    Exit(-1);
  end;
  if B.Digits = '0' then Exit(1);

  ea := A.P + Length(A.Digits) - 1;
  eb := B.P + Length(B.Digits) - 1;
  if ea <> eb then
  begin
    if ea > eb then Exit(1) else Exit(-1);
  end;

  len := Max(Length(A.Digits), Length(B.Digits));
  da := A.Digits + DupeString('0', len - Length(A.Digits));
  db := B.Digits + DupeString('0', len - Length(B.Digits));
  for i := 0 to len - 1 do
    if da[i] <> db[i] then
    begin
      if da[i] > db[i] then Exit(1) else Exit(-1);
    end;
  Result := 0;
end;

function AddAbs(const A, B: TDecimal): TDecimal;
var
  da, db, sum: string;
  p, i, len, s, carry: Int32;
begin
  if A.Digits = '0' then Exit(B);
  if B.Digits = '0' then Exit(A);

  p := Min(A.P, B.P);
  da := A.Digits + DupeString('0', A.P - p);
  db := B.Digits + DupeString('0', B.P - p);
  len := Max(Length(da), Length(db));
  da := DupeString('0', len - Length(da)) + da;
  db := DupeString('0', len - Length(db)) + db;

  sum := '';
  carry := 0;
  for i := len - 1 downto 0 do
  begin
    s := Int32(da[i]) - Ord('0') + Int32(db[i]) - Ord('0') + carry;
    carry := s div 10;
    sum := Chr(Ord('0') + (s mod 10)) + sum;
  end;
  if carry > 0 then
    sum := Chr(Ord('0') + carry) + sum;
  Result := DecMake(sum, p, False);
end;

{ |A| - |B|; requires |A| >= |B|. }
function SubAbs(const A, B: TDecimal): TDecimal;
var
  da, db, diff: string;
  p, i, len, s, borrow: Int32;
begin
  if B.Digits = '0' then Exit(A);
  p := Min(A.P, B.P);
  da := A.Digits + DupeString('0', A.P - p);
  db := B.Digits + DupeString('0', B.P - p);
  len := Max(Length(da), Length(db));
  da := DupeString('0', len - Length(da)) + da;
  db := DupeString('0', len - Length(db)) + db;
  diff := '';
  borrow := 0;
  for i := len - 1 downto 0 do
  begin
    s := Int32(da[i]) - Ord('0') - (Int32(db[i]) - Ord('0')) - borrow;
    if s < 0 then
    begin
      Inc(s, 10);
      borrow := 1;
    end
    else
      borrow := 0;
    diff := Chr(Ord('0') + s) + diff;
  end;
  Result := DecMake(diff, p, False);
end;

function HalfDec(const A: TDecimal): TDecimal;
begin
  if A.Digits = '0' then Exit(DecZero());
  Result := DecMake(MulDigits(A.Digits, 5), A.P - 1, False);
end;

function MantissaIsEven(const V: Float64): Boolean;
begin
  Result := (DoubleToBits(V) and 1) = 0;
end;

function NextUp(const V: Float64): Float64;
var
  q: UInt64;
begin
  q := DoubleToBits(V);
  if (q and EXP_MASK) = EXP_MASK then Exit(V);
  if q = 0 then q := 1 else Inc(q);
  Result := BitsToDouble(q);
end;

function NextDown(const V: Float64): Float64;
var
  q: UInt64;
begin
  q := DoubleToBits(V);
  if (q = 0) or ((q and EXP_MASK) = EXP_MASK) then Exit(V);
  Dec(q);
  Result := BitsToDouble(q);
end;

{ ---------------- scaling helpers ---------------- }

{ Integer floor of value * 10^AScale. }
function ScaledFloor(const A: TDecimal; AScale: Int32): string;
var
  p: Int32;
begin
  p := A.P + AScale;
  if p >= 0 then
    Result := A.Digits + DupeString('0', p)
  else if Length(A.Digits) + p <= 0 then
    Result := '0'
  else
    Result := Copy(A.Digits, 0, Length(A.Digits) + p);
  Result := StripLeadingZeros(Result);
end;

{ True when value * 10^AScale is an exact integer. }
function IsExactInteger(const A: TDecimal; AScale: Int32): Boolean;
var
  p, i: Int32;
begin
  p := A.P + AScale;
  if p >= 0 then Exit(True);
  if Length(A.Digits) + p <= 0 then Exit(A.Digits = '0');
  for i := Length(A.Digits) + p to Length(A.Digits) - 1 do
    if A.Digits[i] <> Ord('0') then Exit(False);
  Result := True;
end;

{ Rounds a positive exact decimal to the nearest integer, ties to even. }
function RoundToInteger(const A: TDecimal): string;
var
  pointPos, i: Int32;
  intPart, fracPart: string;
  firstFrac: Byte;
  restNonZero, roundUp: Boolean;
begin
  { Number of digits before the decimal point. }
  pointPos := Length(A.Digits) + A.P;

  if pointPos >= Length(A.Digits) then
    Exit(A.Digits + DupeString('0', pointPos - Length(A.Digits)));

  if pointPos <= 0 then
  begin
    { The value is below one. Compare it with a half. }
    if pointPos < 0 then Exit('0');
    if A.Digits[0] > Ord('5') then Exit('1');
    if A.Digits[0] < Ord('5') then Exit('0');
    for i := 1 to Length(A.Digits) - 1 do
      if A.Digits[i] <> Ord('0') then Exit('1');
    Exit('0');  { exactly one half, and zero is the even neighbour }
  end;

  intPart := Copy(A.Digits, 0, pointPos);
  fracPart := Copy(A.Digits, pointPos, Length(A.Digits) - pointPos);
  firstFrac := fracPart[0];
  restNonZero := False;
  for i := 1 to Length(fracPart) - 1 do
    if fracPart[i] <> Ord('0') then
    begin
      restNonZero := True;
      Break;
    end;

  if (firstFrac = Ord('5')) and (not restNonZero) then
    roundUp := ((Int32(intPart[Length(intPart) - 1]) - Ord('0')) mod 2) = 1
  else
    roundUp := (firstFrac > Ord('5')) or ((firstFrac = Ord('5')) and restNonZero);

  if roundUp then
    Result := IncDigits(intPart)
  else
    Result := intPart;
end;

{ ---------------- shortest round-tripping decimal ---------------- }

{ True when the k-digit integer AM, in units of 10^(-AScale), lies inside the
  rounding interval of V. }
function CandidateRoundsTo(const AM: string; AScale: Int32;
  const AMidLow, AMidHigh: TDecimal; AEvenMantissa: Boolean): Boolean;
var
  cand: TDecimal;
  cmpLow, cmpHigh: Int32;
begin
  cand := DecMake(AM, -AScale, False);
  cmpLow := CompareAbs(cand, AMidLow);
  cmpHigh := CompareAbs(cand, AMidHigh);
  if (cmpLow < 0) or (cmpHigh > 0) then Exit(False);
  { An endpoint is inclusive only for an even mantissa. }
  if (cmpLow = 0) or (cmpHigh = 0) then Exit(AEvenMantissa);
  Result := True;
end;

{ Shortest decimal that rounds back to V.

  For each digit count k the exact value is rounded to k significant digits,
  and that candidate together with its two neighbours is tested against the
  exact rounding interval of V. The first candidate that round-trips is the
  shortest representation, preferring the rounded one because it is nearest. }
function ShortestDecimal(const V: Float64; out ADigits: string; out AN: Int32): Boolean;
var
  exact, midLow, midHigh, scaled: TDecimal;
  evenMantissa: Boolean;
  k, scale, n, candScale: Int32;
  upperUnbounded: Boolean;
  rounded, best: string;
  hasBest: Boolean;
  bestDist: TDecimal;

  { Records AM when it is a valid k-digit candidate, keeping the nearest. }
  procedure Consider(const AM: string);
  var
    c, dist: TDecimal;
    cmpLow, cmpHigh: Int32;
  begin
    if (AM = '') or (AM = '0') or (Length(AM) > k + 1) then Exit;
    { The candidate is m * 10^candScale. }
    c := DecMake(AM, candScale, False);
    cmpLow := CompareAbs(c, midLow);
    if cmpLow < 0 then Exit;
    cmpHigh := CompareAbs(c, midHigh);
    if cmpHigh > 0 then Exit;
    { An endpoint belongs to the interval only for an even mantissa. }
    if ((cmpLow = 0) or (cmpHigh = 0)) and (not evenMantissa) then Exit;

    if CompareAbs(c, exact) >= 0 then
      dist := SubAbs(c, exact)
    else
      dist := SubAbs(exact, c);
    if (not hasBest) or (CompareAbs(dist, bestDist) < 0) then
    begin
      hasBest := True;
      best := AM;
      bestDist := dist;
    end;
  end;

begin
  Result := False;
  ADigits := '';
  AN := 0;

  exact := DecFromDouble(V);
  if exact.Digits = '0' then Exit;

  midLow := HalfDec(AddAbs(exact, DecFromDouble(NextDown(V))));
  { The largest finite double has no finite upper neighbour. Its rounding
    interval still ends at the overflow threshold, which is 2^1024 - 2^970
    (halfway between the max double and 2^1024), so that midpoint is used
    instead of a neighbour-derived one. }
  upperUnbounded := IsInfinite(NextUp(V));
  if upperUnbounded then
  begin
    { The interval ends at the overflow threshold, halfway between the max
      double and 2^1024. Since V is that max double, the threshold is
      exact + 2^970. }
    midHigh := AddAbs(exact, DecFromDouble(Power(2.0, 970)));
  end
  else
    midHigh := HalfDec(AddAbs(exact, DecFromDouble(NextUp(V))));
  evenMantissa := MantissaIsEven(V);

  { V = 0.Digits * 10^n, so a k-significant-digit candidate is an integer in
    units of 10^(n-k). }
  n := exact.P + Length(exact.Digits);

  for k := 1 to 17 do
  begin
    scale := n - k;
    scaled := exact;
    Inc(scaled.P, -scale);
    rounded := RoundToInteger(scaled);

    { Rounding can carry into an extra digit (9.9 -> 10), in which case the
      k-digit form is 10^(k-1) one decade higher. }
    candScale := scale;
    if Length(rounded) = k + 1 then
    begin
      rounded := '1' + DupeString('0', k - 1);
      Inc(candScale);
    end;

    hasBest := False;
    best := '';
    Consider(rounded);
    if rounded <> '0' then
    begin
      Consider(DecDigits(rounded));
      Consider(IncDigits(rounded));
    end;

    if hasBest then
    begin
      ADigits := best;
      AN := Length(best) + candScale;
      Exit(True);
    end
    else if GetEnvironmentVariable('NUMFMT_DEBUG') = '1' then
      WriteLn('k=', k, ' scale=', candScale, ' rounded=', Copy(rounded, 0, 20),
        ' midLowLen=', Length(midLow.Digits), ' midHighLen=', Length(midHigh.Digits));
  end;

  ADigits := exact.Digits;
  AN := n;
  Result := True;
end;



{ ---------------- arbitrary-precision integers ---------------- }

function BigIntNormalize(const ADigits: string): string;
var
  i: Int32;
  neg: Boolean;
begin
  if ADigits = '' then Exit('0');
  neg := ADigits[0] = Ord('-');
  if neg then
    i := 1
  else
    i := 0;
  while (i < Length(ADigits)) and (ADigits[i] = Ord('0')) do
    Inc(i);
  if i >= Length(ADigits) then
    Exit('0');
  Result := Copy(ADigits, i, Length(ADigits) - i);
  if neg then
    Result := '-' + Result;
end;

function BigIntAbs(const ADigits: string): string;
begin
  if (ADigits <> '') and (ADigits[0] = Ord('-')) then
    Result := Copy(ADigits, 1, Length(ADigits) - 1)
  else
    Result := ADigits;
end;

function BigIntIsNeg(const ADigits: string): Boolean;
begin
  Result := (ADigits <> '') and (ADigits[0] = Ord('-'));
end;

{ Adds two non-negative digit strings. }
function BigIntAddAbs(const A, B: string): string;
var
  i, j, sum, carry: Int32;
  digits: string;
begin
  digits := '';
  carry := 0;
  i := Length(A) - 1;
  j := Length(B) - 1;
  while (i >= 0) or (j >= 0) or (carry > 0) do
  begin
    sum := carry;
    if i >= 0 then
    begin
      Inc(sum, Int32(A[i]) - Ord('0'));
      Dec(i);
    end;
    if j >= 0 then
    begin
      Inc(sum, Int32(B[j]) - Ord('0'));
      Dec(j);
    end;
    carry := sum div 10;
    digits := Chr(Ord('0') + (sum mod 10)) + digits;
  end;
  if digits = '' then
    digits := '0';
  Result := digits;
end;

{ A - B for non-negative A >= B. }
function BigIntSubAbs(const A, B: string): string;
var
  i, j, diff, borrow: Int32;
  digits: string;
begin
  digits := '';
  borrow := 0;
  i := Length(A) - 1;
  j := Length(B) - 1;
  while i >= 0 do
  begin
    diff := (Int32(A[i]) - Ord('0')) - borrow;
    if j >= 0 then
    begin
      Dec(diff, Int32(B[j]) - Ord('0'));
      Dec(j);
    end;
    if diff < 0 then
    begin
      Inc(diff, 10);
      borrow := 1;
    end
    else
      borrow := 0;
    digits := Chr(Ord('0') + diff) + digits;
    Dec(i);
  end;
  Result := BigIntNormalize(digits);
end;

{ Compares two non-negative digit strings. }
function BigIntCompareAbs(const A, B: string): Int32;
begin
  if Length(A) <> Length(B) then
  begin
    if Length(A) < Length(B) then
      Exit(-1);
    Exit(1);
  end;
  if A < B then
    Exit(-1);
  if A > B then
    Exit(1);
  Result := 0;
end;

function BigIntIsNegative(const A: string): Boolean;
begin
  Result := (A <> '') and (A[0] = Ord('-')) and (A <> '0');
end;

function BigIntCompare(const A, B: string): Int32;
var
  negA, negB: Boolean;
begin
  negA := BigIntIsNeg(A);
  negB := BigIntIsNeg(B);
  if negA <> negB then
  begin
    if negA then Exit(-1) else Exit(1);
  end;
  Result := BigIntCompareAbs(BigIntAbs(A), BigIntAbs(B));
  if negA then
    Result := -Result;
end;

function BigIntNegate(const A: string): string;
begin
  if A = '0' then
    Exit('0');
  if BigIntIsNeg(A) then
    Result := Copy(A, 1, Length(A) - 1)
  else
    Result := '-' + A;
end;

function BigIntAdd(const A, B: string): string;
var
  negA, negB: Boolean;
  absA, absB: string;
  cmp: Int32;
begin
  negA := BigIntIsNeg(A);
  negB := BigIntIsNeg(B);
  absA := BigIntAbs(A);
  absB := BigIntAbs(B);

  if negA = negB then
  begin
    Result := BigIntAddAbs(absA, absB);
    if negA then
      Result := BigIntNormalize('-' + Result);
    Exit;
  end;

  { Opposite signs: subtract the smaller magnitude from the larger. }
  cmp := BigIntCompareAbs(absA, absB);
  if cmp = 0 then
    Exit('0');
  if cmp > 0 then
  begin
    Result := BigIntSubAbs(absA, absB);
    if negA then Result := BigIntNormalize('-' + Result);
  end
  else
  begin
    Result := BigIntSubAbs(absB, absA);
    if negB then Result := BigIntNormalize('-' + Result);
  end;
end;

function BigIntSub(const A, B: string): string;
begin
  Result := BigIntAdd(A, BigIntNegate(B));
end;

function BigIntMul(const A, B: string): string;
var
  absA, absB: string;
  acc, product: string;
  i, j, carry, d: Int32;
  row: string;
begin
  absA := BigIntAbs(A);
  absB := BigIntAbs(B);
  if (absA = '0') or (absB = '0') then
    Exit('0');

  acc := '0';
  for i := Length(absB) - 1 downto 0 do
  begin
    carry := 0;
    row := '';
    for j := Length(absA) - 1 downto 0 do
    begin
      d := (Int32(absA[j]) - Ord('0')) * (Int32(absB[i]) - Ord('0')) + carry;
      carry := d div 10;
      row := Chr(Ord('0') + (d mod 10)) + row;
    end;
    while carry > 0 do
    begin
      row := Chr(Ord('0') + (carry mod 10)) + row;
      carry := carry div 10;
    end;
    { Shift by the number of digits already processed. }
    product := row + DupeString('0', Length(absB) - 1 - i);
    acc := BigIntAddAbs(acc, product);
  end;

  Result := BigIntNormalize(acc);
  if BigIntIsNeg(A) <> BigIntIsNeg(B) then
    Result := BigIntNegate(Result);
end;

{ Long division: returns the truncating quotient of non-negative operands. }
function BigIntDivAbs(const A, B: string): string;
var
  quotient: string;
  remainder: string;
  i: Int32;
  digit: Int32;
  trial: string;
begin
  if B = '0' then
    raise EDivByZero.Create('Division by zero');

  quotient := '';
  remainder := '0';
  for i := 0 to Length(A) - 1 do
  begin
    if remainder = '0' then
      remainder := Chr(A[i])
    else
      remainder := remainder + Chr(A[i]);
    remainder := BigIntNormalize(remainder);

    digit := 0;
    while BigIntCompareAbs(remainder, B) >= 0 do
    begin
      remainder := BigIntSubAbs(remainder, B);
      Inc(digit);
    end;
    quotient := quotient + Chr(Ord('0') + digit);
  end;

  trial := BigIntNormalize(quotient);
  Result := trial;
end;

function BigIntDiv(const A, B: string): string;
begin
  if BigIntAbs(B) = '0' then
    raise EDivByZero.Create('Division by zero');
  Result := BigIntDivAbs(BigIntAbs(A), BigIntAbs(B));
  if BigIntIsNeg(A) <> BigIntIsNeg(B) then
    Result := BigIntNegate(Result);
end;

function BigIntMod(const A, B: string): string;
var
  q, product: string;
begin
  if BigIntAbs(B) = '0' then
    raise EDivByZero.Create('Division by zero');
  q := BigIntDiv(A, B);
  product := BigIntMul(q, B);
  { The remainder takes the sign of the dividend. }
  Result := BigIntSub(A, product);
end;

function BigIntToString(const A: string): string;
begin
  Result := BigIntNormalize(A);
end;

{ Returns the magnitude as bits, least significant bit first. }
function BigIntAbsToBits(const A: string): string;
var
  decimal, quotient: string;
  i, current, carry, digit: Int32;
begin
  decimal := BigIntAbs(A);
  Result := '';
  while decimal <> '0' do
  begin
    quotient := '';
    carry := 0;
    for i := 0 to Length(decimal) - 1 do
    begin
      current := carry * 10 + Int32(decimal[i]) - Ord('0');
      digit := current div 2;
      carry := current mod 2;
      if (quotient <> '') or (digit <> 0) then
        quotient := quotient + Chr(Ord('0') + digit);
    end;
    Result := Result + Chr(Ord('0') + carry);
    if quotient = '' then
      decimal := '0'
    else
      decimal := quotient;
  end;
  if Result = '' then
    Result := '0';
end;

function BigIntBitsToDecimal(const ABits: string; ANegative: Boolean): string;
var
  i: Int32;
begin
  Result := '0';
  for i := Length(ABits) - 1 downto 0 do
    Result := BigIntAdd(BigIntMul(Result, '2'), Chr(ABits[i]));
  if ANegative and (Result <> '0') then
    Result := '-' + Result;
end;

{ Converts a positive magnitude to a fixed-width two's-complement value. }
function BigIntTwosComplement(const ABits: string; AWidth: Int32): string;
var
  i, bit, carry: Int32;
begin
  Result := ABits + DupeString('0', AWidth - Length(ABits));
  for i := 0 to AWidth - 1 do
    if Result[i] = Ord('0') then
      Result[i] := Ord('1')
    else
      Result[i] := Ord('0');
  carry := 1;
  for i := 0 to AWidth - 1 do
  begin
    bit := Int32(Result[i]) - Ord('0') + carry;
    if bit = 2 then
    begin
      Result[i] := '0';
      carry := 1;
    end
    else
    begin
      Result[i] := Chr(Ord('0') + bit);
      carry := 0;
    end;
  end;
end;

{ AOperation is 0 for and, 1 for or, and 2 for xor. }
function BigIntBitwise(const A, B: string; AOperation: Int32): string;
var
  bitsA, bitsB, bitsResult: string;
  i, width: Int32;
  negative: Boolean;
begin
  bitsA := BigIntAbsToBits(A);
  bitsB := BigIntAbsToBits(B);
  width := Max(Length(bitsA), Length(bitsB)) + 1;
  if BigIntIsNegative(A) then
    bitsA := BigIntTwosComplement(bitsA, width)
  else
    bitsA := bitsA + DupeString('0', width - Length(bitsA));
  if BigIntIsNegative(B) then
    bitsB := BigIntTwosComplement(bitsB, width)
  else
    bitsB := bitsB + DupeString('0', width - Length(bitsB));

  SetLength(bitsResult, width);
  for i := 0 to width - 1 do
    case AOperation of
      0:
        if (bitsA[i] = Ord('1')) and (bitsB[i] = Ord('1')) then
          bitsResult[i] := Ord('1')
        else
          bitsResult[i] := Ord('0');
      1:
        if (bitsA[i] = Ord('1')) or (bitsB[i] = Ord('1')) then
          bitsResult[i] := Ord('1')
        else
          bitsResult[i] := Ord('0');
      2:
        if bitsA[i] <> bitsB[i] then
          bitsResult[i] := Ord('1')
        else
          bitsResult[i] := Ord('0');
    end;

  negative := bitsResult[width - 1] = Ord('1');
  if negative then
    bitsResult := BigIntTwosComplement(bitsResult, width);
  Result := BigIntBitsToDecimal(bitsResult, negative);
end;

function BigIntBitAnd(const A, B: string): string;
begin
  Result := BigIntBitwise(A, B, 0);
end;

function BigIntBitOr(const A, B: string): string;
begin
  Result := BigIntBitwise(A, B, 1);
end;

function BigIntBitXor(const A, B: string): string;
begin
  Result := BigIntBitwise(A, B, 2);
end;

function BigIntShiftLeft(const A: string; AShift: Int32): string;
var
  bits: string;
begin
  if A = '0' then
    Exit('0');
  bits := DupeString('0', AShift) + BigIntAbsToBits(A);
  Result := BigIntBitsToDecimal(bits, BigIntIsNegative(A));
end;

function BigIntShiftRight(const A: string; AShift: Int32): string;
var
  bits: string;
  i: Int32;
  discardedOne: Boolean;
begin
  if A = '0' then
    Exit('0');
  bits := BigIntAbsToBits(A);
  if AShift >= Length(bits) then
  begin
    if BigIntIsNegative(A) then
      Exit('-1')
    else
      Exit('0');
  end;

  discardedOne := False;
  for i := 0 to AShift - 1 do
    if bits[i] = Ord('1') then
      discardedOne := True;
  bits := Copy(bits, AShift, Length(bits) - AShift);
  Result := BigIntBitsToDecimal(bits, BigIntIsNegative(A));
  if BigIntIsNegative(A) and discardedOne then
    Result := BigIntSub(Result, '1');
end;

{ Appends the UTF-8 encoding of ACode to AResult. Assigning a WideChar above
  0x7F to a UTF-8 string yields '?', which silently replaces every non-ASCII
  character, so callers must encode explicitly. }
procedure AppendUTF8CodePoint(var AResult: string; ACode: UInt32);
begin
  if ACode < $80 then
    AResult := AResult + Chr(ACode)
  else if ACode < $800 then
  begin
    AResult := AResult + Chr($C0 or (ACode shr 6));
    AResult := AResult + Chr($80 or (ACode and $3F));
  end
  else if ACode < $10000 then
  begin
    AResult := AResult + Chr($E0 or (ACode shr 12));
    AResult := AResult + Chr($80 or ((ACode shr 6) and $3F));
    AResult := AResult + Chr($80 or (ACode and $3F));
  end
  else
  begin
    AResult := AResult + Chr($F0 or (ACode shr 18));
    AResult := AResult + Chr($80 or ((ACode shr 12) and $3F));
    AResult := AResult + Chr($80 or ((ACode shr 6) and $3F));
    AResult := AResult + Chr($80 or (ACode and $3F));
  end;
end;

{ Converts a digit string in ARadix (2, 8, or 16) to a canonical decimal string. }
function BigIntFromRadix(const ADigits: string; ARadix: Int32): string;
var
  acc: string;
  i, d: Int32;
begin
  acc := '0';
  for i := 0 to Length(ADigits) - 1 do
  begin
    if (ADigits[i] >= Ord('0')) and (ADigits[i] <= Ord('9')) then
      d := Int32(ADigits[i]) - Ord('0')
    else if (ADigits[i] >= Ord('a')) and (ADigits[i] <= Ord('f')) then
      d := Int32(ADigits[i]) - Ord('a') + 10
    else if (ADigits[i] >= Ord('A')) and (ADigits[i] <= Ord('F')) then
      d := Int32(ADigits[i]) - Ord('A') + 10
    else
      Continue;
    acc := BigIntAdd(BigIntMul(acc, IntToStr(ARadix)), IntToStr(d));
  end;
  Result := BigIntNormalize(acc);
end;

{ True when the BigInt equals the double exactly. The double is converted to an
  integer first, so 2n == 2.0 holds while 2n == 2.5 does not. }
function BigIntEqualsDouble(const ADigits: string; V: Float64): Boolean;
var
  asInt: string;
begin
  if IsNaN(V) or IsInfinite(V) then
    Exit(False);
  if Frac(V) <> 0.0 then
    Exit(False);
  asInt := FloatToStrF(V, ffFixed, 0, 0);
  Result := BigIntCompare(ADigits, BigIntNormalize(asInt)) = 0;
end;


{ ---------------- toFixed / toPrecision / toExponential ---------------- }

{ Splits a positive finite double into its shortest round-tripping digits and
  the position of the decimal point, then formats from those. }
function NumberDigitsAndPoint(const V: Float64; out ADigits: string; out AN: Int32): Boolean;
begin
  Result := ShortestDecimal(V, ADigits, AN);
end;

{ The exact decimal expansion of a positive finite double, so that rounding to
  a fixed number of places matches ECMAScript, which rounds the true binary
  value: 1.005 is stored slightly below 1.005, so toFixed(2) is '1.00'. }
function NumberExactDigitsAndPoint(const V: Float64; out ADigits: string; out AN: Int32): Boolean;
var
  dec: TDecimal;
begin
  dec := DecFromDouble(V);
  ADigits := StripLeadingZeros(dec.Digits);
  { TDecimal stores value = Digits * 10^P, while the formatters here expect
    value = 0.Digits * 10^N, so N = Length(Digits) + P. }
  AN := Length(ADigits) + dec.P;
  Result := (ADigits <> '') and (ADigits <> '0');
end;

function JSNumberToFixed(const V: Float64; ADigits: Int32): string;
var
  digits, intPart, frac: string;
  n, cut, i: Int32;
  neg: Boolean;
begin
  if IsNaN(V) then Exit('NaN');
  if IsInfinite(V) then
  begin
    if V < 0 then Exit('-Infinity') else Exit('Infinity');
  end;
  if ADigits < 0 then ADigits := 0;
  if ADigits > 100 then ADigits := 100;

  neg := V < 0;
  if V = 0 then
  begin
    if ADigits > 0 then
      Result := '0.' + DupeString('0', ADigits)
    else
      Result := '0';
    Exit;
  end;

  if not NumberExactDigitsAndPoint(Abs(V), digits, n) then
    Exit('0');

  { `n` is the decimal point position: the value is 0.<digits> * 10^n, so the
    integer part is digits[1..n]. Keep `ADigits` digits after the point, which
    means rounding at position n + ADigits. }
  cut := n + ADigits;
  if Length(digits) < cut + 1 then
    digits := digits + DupeString('0', cut + 1 - Length(digits));

  if (cut >= 0) and (cut < Length(digits)) and (digits[cut] >= Ord('5')) then
  begin
    i := cut - 1;
    while i >= 0 do
    begin
      if digits[i] = Ord('9') then
      begin
        digits[i] := Ord('0');
        Dec(i);
      end
      else
      begin
        digits[i] := digits[i] + 1;
        Break;
      end;
    end;
    if i < 0 then
    begin
      digits := '1' + digits;
      Inc(n);
      Inc(cut);
    end;
  end;

  if n > 0 then
    intPart := Copy(digits, 0, n)
  else
    intPart := '0';

  if ADigits = 0 then
    frac := ''
  else if n >= 0 then
    frac := Copy(digits, n, ADigits)
  else
    frac := DupeString('0', -n) + Copy(digits, 0, ADigits + n);

  if Length(frac) < ADigits then
    frac := frac + DupeString('0', ADigits - Length(frac));
  if intPart = '' then
    intPart := '0';

  if ADigits > 0 then
    Result := intPart + '.' + frac
  else
    Result := intPart;

  { A value that rounds to zero is not negative in JavaScript's output. }
  if neg and (Pos('1', Result) >= 0) then
    Result := '-' + Result;
end;

function JSNumberToExponential(const V: Float64; ADigits: Int32): string;
var
  digits: string;
  n, i: Int32;
  neg: Boolean;
  mantissa: string;
begin
  if IsNaN(V) then Exit('NaN');
  if IsInfinite(V) then
  begin
    if V < 0 then Exit('-Infinity') else Exit('Infinity');
  end;
  if ADigits < 0 then ADigits := 0;
  if ADigits > 100 then ADigits := 100;

  neg := V < 0;
  if V = 0 then
  begin
    mantissa := '0';
    if ADigits > 0 then
      mantissa := mantissa + '.' + DupeString('0', ADigits);
    Result := mantissa + 'e+0';
    if neg then Result := '-' + Result;
    Exit;
  end;

  if not NumberDigitsAndPoint(Abs(V), digits, n) then
    Exit('0');
  if Length(digits) < ADigits + 1 then
    digits := digits + DupeString('0', ADigits + 1 - Length(digits));
  if (Length(digits) > ADigits + 1) and (digits[ADigits + 1] >= Ord('5')) then
  begin
    i := ADigits;
    while i >= 0 do
    begin
      if digits[i] = Ord('9') then
      begin
        digits[i] := Ord('0');
        Dec(i);
      end
      else
      begin
        digits[i] := digits[i] + 1;
        Break;
      end;
    end;
    if i < 0 then
    begin
      digits := '1' + digits;
      Inc(n);
    end;
  end;

  mantissa := Copy(digits, 0, 1);
  if ADigits > 0 then
    mantissa := mantissa + '.' + Copy(digits, 1, ADigits);
  if n - 1 >= 0 then
    Result := mantissa + 'e+' + IntToStr(n - 1)
  else
    Result := mantissa + 'e-' + IntToStr(-(n - 1));
  if neg then Result := '-' + Result;
end;

function JSNumberToPrecision(const V: Float64; APrecision: Int32): string;
var
  digits: string;
  n: Int32;
begin
  if IsNaN(V) then Exit('NaN');
  if IsInfinite(V) then
  begin
    if V < 0 then Exit('-Infinity') else Exit('Infinity');
  end;
  { toPrecision falls back to the default string form for a missing argument,
    which the caller handles; here APrecision is always in range. }
  if APrecision < 1 then APrecision := 1;
  if APrecision > 100 then APrecision := 100;

  if V = 0 then
  begin
    digits := DupeString('0', APrecision);
    Result := '0.' + Copy(digits, 1, APrecision - 1);
    if APrecision = 1 then Result := '0';
    Exit;
  end;

  if not NumberDigitsAndPoint(Abs(V), digits, n) then
    Exit('0');
  { Use fixed notation when the exponent is in [-6, APrecision), as specified. }
  if (n - 1 >= -6) and (n - 1 < APrecision) then
    Result := JSNumberToFixed(V, APrecision - n)
  else
    Result := JSNumberToExponential(V, APrecision - 1);
end;

{ ---------------- correctly rounded string -> double ---------------- }

{ Rounds a positive exact decimal to the nearest double, ties to even. The host
  parser supplies a seed; the exact rounding interval of that seed then decides
  whether to keep it or step to a neighbour. This corrects the host parser,
  which is not correctly rounded for every input. }
function DecToDoubleAbs(const A: TDecimal; out V: Float64): Boolean;
var
  target, exact, midLow, midHigh: TDecimal;
  d, next: Float64;
  guard: Int32;
  cmpLow, cmpHigh: Int32;
begin
  Result := False;
  V := 0;
  if A.Digits = '0' then
  begin
    Result := True;
    Exit;
  end;

  target := A;
  target.Neg := False;
  if target.P + Length(target.Digits) > 310 then
  begin
    V := BitsToDouble(EXP_MASK);
    Result := True;
    Exit;
  end;

  { Seed from the host. Only its neighbourhood is used, so an off-by-one seed
    is corrected by the loop below. }
  d := 0;
  if not TryStrToFloat('0.' + target.Digits + 'E' + IntToStr(target.P + Length(target.Digits)), d) then
    Exit;
  if IsNaN(d) then Exit;
  if IsInfinite(d) then
  begin
    V := BitsToDouble(EXP_MASK);
    Result := True;
    Exit;
  end;
  if d < 0 then Exit;
  if d = 0 then
  begin
    { Underflow: the nearest double is zero when below half the smallest
      subnormal, and the smallest subnormal otherwise. The seed is already the
      correctly rounded result in both cases. }
    V := 0;
    Result := True;
    Exit;
  end;

  guard := 0;
  repeat
    Inc(guard);
    if guard > 12 then Exit;

    exact := DecFromDouble(d);
    midLow := HalfDec(AddAbs(exact, DecFromDouble(NextDown(d))));

    if IsInfinite(NextUp(d)) then
    begin
      { The top double's interval ends at the overflow threshold, halfway
        between the max double and 2^1024. }
      midHigh := AddAbs(exact, DecFromDouble(Power(2.0, 970)));
    end
    else
      midHigh := HalfDec(AddAbs(exact, DecFromDouble(NextUp(d))));

    cmpLow := CompareAbs(target, midLow);
    cmpHigh := CompareAbs(target, midHigh);

    if cmpHigh > 0 then
    begin
      next := NextUp(d);
      if IsInfinite(next) then
      begin
        { Above the overflow threshold the result saturates. }
        V := BitsToDouble(EXP_MASK);
        Result := True;
        Exit;
      end;
      d := next;
      Continue;
    end;
    if cmpLow < 0 then
    begin
      next := NextDown(d);
      if next = 0 then Exit;
      d := next;
      Continue;
    end;

    { Exactly on a midpoint: keep the even mantissa. }
    if (cmpHigh = 0) and (not MantissaIsEven(d)) then
    begin
      next := NextUp(d);
      if IsInfinite(next) then
      begin
        V := BitsToDouble(EXP_MASK);
        Result := True;
        Exit;
      end;
      d := next;
      Continue;
    end;
    if (cmpLow = 0) and (not MantissaIsEven(d)) then
    begin
      next := NextDown(d);
      if next = 0 then Exit;
      d := next;
      Continue;
    end;

    V := d;
    Result := True;
    Exit;
  until False;
end;

function JSTryStrToNumber(const S: string; out V: Float64): Boolean;
var
  i, n: Int32;
  neg: Boolean;
  intPart, fracPart, expPart: string;
  expVal: Int32;
  magnitude: TDecimal;
  mag: Float64;
begin
  Result := False;
  V := 0;
  n := Length(S);
  if n = 0 then Exit;

  i := 0;
  neg := False;
  if S[i] = Ord('+') then
    Inc(i)
  else if S[i] = Ord('-') then
  begin
    neg := True;
    Inc(i);
  end;

  intPart := '';
  while (i < n) and (S[i] >= Ord('0')) and (S[i] <= Ord('9')) do
  begin
    intPart := intPart + Chr(S[i]);
    Inc(i);
  end;
  fracPart := '';
  if (i < n) and (S[i] = Ord('.')) then
  begin
    Inc(i);
    while (i < n) and (S[i] >= Ord('0')) and (S[i] <= Ord('9')) do
    begin
      fracPart := fracPart + Chr(S[i]);
      Inc(i);
    end;
  end;
  if (intPart = '') and (fracPart = '') then Exit;

  expVal := 0;
  if (i < n) and ((S[i] = Ord('e')) or (S[i] = Ord('E'))) then
  begin
    Inc(i);
    expPart := '';
    if (i < n) and ((S[i] = Ord('+')) or (S[i] = Ord('-'))) then
    begin
      expPart := Chr(S[i]);
      Inc(i);
    end;
    while (i < n) and (S[i] >= Ord('0')) and (S[i] <= Ord('9')) do
    begin
      expPart := expPart + Chr(S[i]);
      Inc(i);
    end;
    if (expPart = '') or (expPart = '+') or (expPart = '-') then Exit;
    if not TryStrToInt(expPart, expVal) then Exit;
  end;
  if i < n then Exit;  { trailing junk }

  { The digits are an integer scaled by the fraction length and the exponent. }
  magnitude := DecMake(intPart + fracPart, expVal - Length(fracPart), False);
  if magnitude.Digits = '0' then
  begin
    V := 0;
    Result := True;
    Exit;
  end;

  if not DecToDoubleAbs(magnitude, mag) then Exit;

  if neg then
    V := -mag
  else
    V := mag;
  Result := True;
end;


{ ---------------- radix conversion ---------------- }

function DigitChar(ADigit: Int32): string;
begin
  if ADigit < 10 then
    Result := Chr(Ord('0') + ADigit)
  else
    Result := Chr(Ord('a') + ADigit - 10);
end;

function JSNumberToRadixStr(const V: Float64; ARadix: Int32): string;
var
  neg: Boolean;
  value, intPart, fracPart: Float64;
  intDigits, fracDigits: string;
  d: Int32;
  guard: Int32;
begin
  if (ARadix < 2) or (ARadix > 36) then
    raise EConvertError.Create('radix out of range');
  if IsNaN(V) then Exit('NaN');
  if IsInfinite(V) then
  begin
    if V > 0 then Exit('Infinity');
    Exit('-Infinity');
  end;
  if V = 0 then Exit('0');
  if ARadix = 10 then Exit(JSNumberToStr(V));

  neg := V < 0;
  value := Abs(V);

  { Integer part, built from the exact double. }
  intPart := value - Frac(value);
  if intPart = 0 then
    intDigits := '0'
  else
  begin
    intDigits := '';
    while intPart >= 1 do
    begin
      d := Trunc(intPart mod ARadix);
      intDigits := DigitChar(d) + intDigits;
      intPart := (intPart / ARadix) - Frac(intPart / ARadix);
    end;
  end;

  { Fractional part: multiply by the radix and take the leading digit. The
    loop is bounded because a double's expansion terminates in every radix that
    divides a power of two; other radices stop at the available precision. }
  fracPart := Frac(value);
  fracDigits := '';
  guard := 0;
  while (fracPart > 0) and (guard < 1100) do
  begin
    fracPart := fracPart * ARadix;
    d := Trunc(fracPart);
    if d >= ARadix then d := ARadix - 1;
    fracDigits := fracDigits + DigitChar(d);
    fracPart := fracPart - d;
    Inc(guard);
  end;

  Result := intDigits;
  if fracDigits <> '' then
    Result := Result + '.' + fracDigits;
  if neg then
    Result := '-' + Result;
end;

{ ---------------- formatting ---------------- }

function FormatFixed(const ADigits: string; AN: Int32): string;
begin
  if AN <= 0 then
    Result := '0.' + DupeString('0', -AN) + ADigits
  else if AN >= Length(ADigits) then
    Result := ADigits + DupeString('0', AN - Length(ADigits))
  else
    Result := Copy(ADigits, 0, AN) + '.' + Copy(ADigits, AN, Length(ADigits) - AN);
end;

function FormatExponential(const ADigits: string; AN: Int32): string;
var
  e: Int32;
begin
  e := AN - 1;
  Result := Chr(ADigits[0]);
  if Length(ADigits) > 1 then
    Result := Result + '.' + Copy(ADigits, 1, Length(ADigits) - 1);
  if e >= 0 then
    Result := Result + 'e+' + IntToStr(e)
  else
    Result := Result + 'e-' + IntToStr(-e);
end;

function JSNumberToStr(const V: Float64): string;
var
  digits: string;
  n: Int32;
begin
  if IsNaN(V) then Exit('NaN');
  if IsInfinite(V) then
  begin
    if V > 0 then Exit('Infinity');
    Exit('-Infinity');
  end;
  if V = 0 then Exit('0');

  if not ShortestDecimal(Abs(V), digits, n) then Exit('0');

  if (n > 21) or (n <= -6) then
    Result := FormatExponential(digits, n)
  else
    Result := FormatFixed(digits, n);

  if V < 0 then
    Result := '-' + Result;
end;

end.
