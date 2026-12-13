{ ************************************************************************** }
{                                                                          }
{   Floria JS (floriajs) — UTF-16 code-unit helpers                        }
{                                                                          }
{   The runtime stores strings as UTF-8. ECMAScript exposes UTF-16 code    }
{   units, so the JS-visible string operations convert at this boundary.   }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                          }
{   SPDX-License-Identifier: MPL-2.0                                        }
{                                                                          }
{ ************************************************************************** }

unit floria.js.utf16;


interface

uses
  SysUtils, StrUtils;

function JSUTF16Length(const AText: string): Int32;
function JSUTF16CharAt(const AText: string; AIndex: Int32): string;
function JSUTF16CharCodeAt(const AText: string; AIndex: Int32): Int32;
function JSUTF16Slice(const AText: string; AStart, ACount: Int32): string;
function JSUTF16FromCharCode(ACodeUnit: UInt32): string;
function JSUTF16FromCodePoint(ACodePoint: UInt32): string;
function JSUTF16IndexOf(const AText, ANeedle: string; AFrom: Int32): Int32;
function JSUTF16LastIndexOf(const AText, ANeedle: string; AFrom: Int32): Int32;
{ Returns the UTF-8 text of the code point beginning at UTF-16 index AIndex,
  and advances AIndex past it. Returns '' at the end. }
function JSUTF16NextCodePoint(const AText: string; var AIndex: Int32): string;

implementation

type
  TUTF16Units = array of UInt16;

procedure AppendCodePointUTF8(ASB: TStringBuilder; ACodePoint: UInt32);
begin
  if ACodePoint < $80 then
    ASB.AppendByte(Byte(ACodePoint))
  else if ACodePoint < $800 then
  begin
    ASB.AppendByte(Byte($C0 or (ACodePoint shr 6)));
    ASB.AppendByte(Byte($80 or (ACodePoint and $3F)));
  end
  else if ACodePoint < $10000 then
  begin
    ASB.AppendByte(Byte($E0 or (ACodePoint shr 12)));
    ASB.AppendByte(Byte($80 or ((ACodePoint shr 6) and $3F)));
    ASB.AppendByte(Byte($80 or (ACodePoint and $3F)));
  end
  else
  begin
    ASB.AppendByte(Byte($F0 or (ACodePoint shr 18)));
    ASB.AppendByte(Byte($80 or ((ACodePoint shr 12) and $3F)));
    ASB.AppendByte(Byte($80 or ((ACodePoint shr 6) and $3F)));
    ASB.AppendByte(Byte($80 or (ACodePoint and $3F)));
  end;
end;

function DecodeUTF8ToUnits(const AText: string): TUTF16Units;
var
  i, len, cap, n, need, k: Int32;
  b, c: Byte;
  cp: UInt32;
  procedure PushUnit(U: UInt16);
  begin
    if n >= cap then
    begin
      if cap = 0 then cap := 16 else cap := cap * 2;
      SetLength(Result, cap);
    end;
    Result[n] := U;
    Inc(n);
  end;
begin
  Result := nil;
  len := Length(AText);
  if len = 0 then
    Exit;
  cap := len;
  SetLength(Result, cap);
  n := 0;
  i := 0;
  while i < len do
  begin
    b := AText[i];
    if b < $80 then
    begin
      PushUnit(UInt16(b));
      Inc(i);
      Continue;
    end;
    if (b and $E0) = $C0 then
    begin
      need := 1;
      cp := b and $1F;
    end
    else if (b and $F0) = $E0 then
    begin
      need := 2;
      cp := b and $0F;
    end
    else if (b and $F8) = $F0 then
    begin
      need := 3;
      cp := b and $07;
    end
    else
    begin
      PushUnit($FFFD);
      Inc(i);
      Continue;
    end;
    if i + need >= len then
    begin
      PushUnit($FFFD);
      Inc(i);
      Continue;
    end;
    k := 1;
    while k <= need do
    begin
      c := AText[i + k];
      if (c and $C0) <> $80 then
        Break;
      cp := (cp shl 6) or UInt32(c and $3F);
      Inc(k);
    end;
    if k <= need then
    begin
      PushUnit($FFFD);
      Inc(i);
      Continue;
    end;
    Inc(i, need + 1);
    if cp >= $10000 then
    begin
      if cp > $10FFFF then
        PushUnit($FFFD)
      else
      begin
        cp := cp - $10000;
        PushUnit(UInt16($D800 or (cp shr 10)));
        PushUnit(UInt16($DC00 or (cp and $3FF)));
      end;
    end
    else
      PushUnit(UInt16(cp));
  end;
  SetLength(Result, n);
end;

function EncodeUnitsToUTF8(const AUnits: TUTF16Units; AStart, ACount: Int32): string;
var
  sb: TStringBuilder;
  i, endIdx: Int32;
  u, lo, cp: UInt32;
begin
  if ACount <= 0 then
    Exit('');
  sb := TStringBuilder.Create();
  endIdx := AStart + ACount;
  i := AStart;
  while i < endIdx do
  begin
    u := AUnits[i];
    if (u >= $D800) and (u <= $DBFF) and (i + 1 < endIdx) then
    begin
      lo := AUnits[i + 1];
      if (lo >= $DC00) and (lo <= $DFFF) then
      begin
        cp := $10000 + ((u - $D800) shl 10) + (lo - $DC00);
        AppendCodePointUTF8(sb, cp);
        Inc(i, 2);
        Continue;
      end;
    end;
    AppendCodePointUTF8(sb, u);
    Inc(i);
  end;
  Result := sb.ToString();
end;

function JSUTF16Length(const AText: string): Int32;
begin
  Result := Length(DecodeUTF8ToUnits(AText));
end;

function JSUTF16CharAt(const AText: string; AIndex: Int32): string;
var
  units: TUTF16Units;
  sb: TStringBuilder;
begin
  units := DecodeUTF8ToUnits(AText);
  if (AIndex < 0) or (AIndex >= Length(units)) then
    Exit('');
  sb := TStringBuilder.Create();
  AppendCodePointUTF8(sb, units[AIndex]);
  Result := sb.ToString();
end;

function JSUTF16CharCodeAt(const AText: string; AIndex: Int32): Int32;
var
  units: TUTF16Units;
begin
  units := DecodeUTF8ToUnits(AText);
  if (AIndex < 0) or (AIndex >= Length(units)) then
    Exit(-1);
  Result := Int32(units[AIndex]);
end;

function JSUTF16Slice(const AText: string; AStart, ACount: Int32): string;
var
  units: TUTF16Units;
begin
  units := DecodeUTF8ToUnits(AText);
  if AStart < 0 then
    AStart := 0;
  if AStart > Length(units) then
    AStart := Length(units);
  if ACount < 0 then
    ACount := 0;
  if AStart + ACount > Length(units) then
    ACount := Length(units) - AStart;
  if ACount = 0 then
    Exit('');
  Result := EncodeUnitsToUTF8(units, AStart, ACount);
end;

function JSUTF16FromCharCode(ACodeUnit: UInt32): string;
var
  sb: TStringBuilder;
begin
  sb := TStringBuilder.Create();
  AppendCodePointUTF8(sb, ACodeUnit and $FFFF);
  Result := sb.ToString();
end;

function JSUTF16FromCodePoint(ACodePoint: UInt32): string;
var
  sb: TStringBuilder;
begin
  sb := TStringBuilder.Create();
  AppendCodePointUTF8(sb, ACodePoint);
  Result := sb.ToString();
end;

function JSUTF16IndexOf(const AText, ANeedle: string; AFrom: Int32): Int32;
var
  units, needle: TUTF16Units;
  i, j, uLen, nLen: Int32;
  matched: Boolean;
begin
  units := DecodeUTF8ToUnits(AText);
  needle := DecodeUTF8ToUnits(ANeedle);
  uLen := Length(units);
  nLen := Length(needle);
  if AFrom < 0 then
    AFrom := 0;
  if AFrom > uLen then
    Exit(-1);
  if nLen = 0 then
    Exit(AFrom);
  for i := AFrom to uLen - nLen do
  begin
    matched := True;
    for j := 0 to nLen - 1 do
    begin
      if units[i + j] <> needle[j] then
      begin
        matched := False;
        Break;
      end;
    end;
    if matched then
      Exit(i);
  end;
  Result := -1;
end;

function JSUTF16LastIndexOf(const AText, ANeedle: string; AFrom: Int32): Int32;
var
  units, needle: TUTF16Units;
  i, j, uLen, nLen: Int32;
  matched: Boolean;
begin
  units := DecodeUTF8ToUnits(AText);
  needle := DecodeUTF8ToUnits(ANeedle);
  uLen := Length(units);
  nLen := Length(needle);
  if AFrom < 0 then
    AFrom := 0;
  if AFrom > uLen then
    AFrom := uLen;
  if nLen = 0 then
    Exit(AFrom);
  if AFrom > uLen - nLen then
    AFrom := uLen - nLen;
  for i := AFrom downto 0 do
  begin
    matched := True;
    for j := 0 to nLen - 1 do
    begin
      if units[i + j] <> needle[j] then
      begin
        matched := False;
        Break;
      end;
    end;
    if matched then
      Exit(i);
  end;
  Result := -1;
end;

function JSUTF16NextCodePoint(const AText: string; var AIndex: Int32): string;
var
  units: TUTF16Units;
  ch, lo: UInt16;
  count: Int32;
begin
  units := DecodeUTF8ToUnits(AText);
  if (AIndex < 0) or (AIndex >= Length(units)) then
  begin
    AIndex := Length(units);
    Exit('');
  end;

  ch := units[AIndex];
  count := 1;
  if (ch >= $D800) and (ch <= $DBFF) and (AIndex + 1 < Length(units)) then
  begin
    lo := units[AIndex + 1];
    if (lo >= $DC00) and (lo <= $DFFF) then
      count := 2;
  end;
  Result := EncodeUnitsToUTF8(units, AIndex, count);
  Inc(AIndex, count);
end;

end.
