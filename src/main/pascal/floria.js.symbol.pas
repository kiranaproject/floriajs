{ ************************************************************************** }
{                                                                          }
{   Floria JS (floriajs) — Symbol Global & Primitive Support               }
{                                                                          }
{   Provides standard JavaScript Symbol primitive factory, global symbol  }
{   registry (Symbol.for, Symbol.keyFor), and well-known symbols.         }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

unit floria.js.symbol;


interface

uses
  Classes, SysUtils, Generics.Collections, floria.js.types, floria.js.value, floria.js.env;

procedure FloriaJSRegisterSymbol(AEnv: TFloriaJSEnvironment; AHeap: TFloriaJSHeap);

{ Returns the well-known symbol with the given description (for example
  'Symbol.matchAll'), or undefined when it has not been registered yet. }
function JSWellKnownSymbol(const ADescription: string): TFloriaJSValue;
{ True when the symbol came from `Symbol.for`, so it lives forever. }
function JSSymbolIsRegistered(const AValue: TFloriaJSValue): Boolean;

implementation

var
  GSymbolRegistry: TDictionary<string, Int32> = nil;
  GWellKnownSymbols: TDictionary<string, Int32> = nil;
  GNextSymbolId: Int32 = 1000;

function NextSymbolId(): Int32;
begin
  Inc(GNextSymbolId);
  Result := GNextSymbolId;
end;

function JSSymbolIsRegistered(const AValue: TFloriaJSValue): Boolean;
var
  targetId, i: Int32;
  keys: TList<string>;
begin
  Result := False;
  if (not AValue.IsSymbol()) or (GSymbolRegistry = nil) then
    Exit;
  targetId := Trunc(AValue.NumVal);
  keys := GSymbolRegistry.Keys();
  for i := 0 to keys.Count - 1 do
    if GSymbolRegistry[keys[i]] = targetId then
      Exit(True);
end;

function JSWellKnownSymbol(const ADescription: string): TFloriaJSValue;
var
  id: Int32;
begin
  if GWellKnownSymbols = nil then
    Exit(JSMakeUndefined());
  if not GWellKnownSymbols.TryGetValue(ADescription, id) then
    Exit(JSMakeUndefined());
  Result := JSMakeSymbol(ADescription, id);
end;

{ Symbol([description]) }
function JSSymbolCtor(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
var
  desc: string;
begin
  // Calling new Symbol() is a TypeError in standard JS
  if AThis.IsObject() and (AThis.ObjVal <> nil) and (AThis.ObjVal.Prototype = AThis.ObjVal) then
    raise EFloriaJSThrow.Create(JSMakeObject(TFloriaJSError.Create('TypeError', 'Symbol is not a constructor')));

  desc := '';
  if (Length(AArgs) > 0) and not AArgs[0].IsUndefined() then
    desc := AArgs[0].ToString();

  Result := JSMakeSymbol(desc, NextSymbolId());
end;

{ Symbol.for(key) }
function JSSymbolFor(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
var
  key: string;
  idx: Int32;
  symId: Int32;
begin
  key := '';
  if Length(AArgs) > 0 then
    key := AArgs[0].ToString();

  if GSymbolRegistry = nil then
    GSymbolRegistry := TDictionary<string, Int32>.Create();

  if GSymbolRegistry.TryGetValue(key, symId) then
    Result := JSMakeSymbol(key, symId)
  else
  begin
    symId := NextSymbolId();
    GSymbolRegistry.Add(key, symId);
    Result := JSMakeSymbol(key, symId);
  end;
end;

{ Symbol.keyFor(sym) }
function JSSymbolKeyFor(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
var
  symVal: TFloriaJSValue;
  targetId, i: Int32;
  keys: TList<string>;
begin
  if Length(AArgs) = 0 then
    Exit(JSMakeUndefined());

  symVal := AArgs[0];
  if not symVal.IsSymbol() then
    Exit(JSMakeUndefined());

  targetId := Round(symVal.NumVal);
  if GSymbolRegistry <> nil then
  begin
    keys := GSymbolRegistry.Keys();
    for i := 0 to keys.Count - 1 do
    begin
      if GSymbolRegistry[keys[i]] = targetId then
        Exit(JSMakeString(keys[i]));
    end;
  end;

  Result := JSMakeUndefined();
end;

{ Symbol.prototype.toString() }
function JSSymbolProtoToString(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsSymbol() then
    Exit(JSMakeString('Symbol()'));
  Result := JSMakeString(AThis.ToString());
end;

{ Symbol.prototype.valueOf() }
function JSSymbolProtoValueOf(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  Result := AThis;
end;

{ Symbol.prototype.description getter }
function JSSymbolProtoGetDescription(const AArgs: array of TFloriaJSValue; AThis: TFloriaJSValue): TFloriaJSValue;
begin
  if not AThis.IsSymbol() then
    Exit(JSMakeUndefined());
  if AThis.StrVal = '' then
    Exit(JSMakeUndefined())
  else
    Exit(JSMakeString(AThis.StrVal));
end;

procedure AddWellKnownSymbol(ACtor: TFloriaJSFunction; const AName, ADescription: string);
var
  id: Int32;
begin
  id := NextSymbolId();
  ACtor.SetProperty(AName, JSMakeSymbol(ADescription, id));
  GWellKnownSymbols[ADescription] := id;
end;

procedure FloriaJSRegisterSymbol(AEnv: TFloriaJSEnvironment; AHeap: TFloriaJSHeap);
var
  symCtor: TFloriaJSFunction;
  symProto: TFloriaJSObject;
  descGetter: TFloriaJSFunction;
begin
  if (AEnv = nil) or (AHeap = nil) then Exit;

  symProto := AHeap.NewObject();
  symProto.SetProperty('toString', JSMakeFunction(AHeap.NewNativeFunction('toString', @JSSymbolProtoToString)));
  symProto.SetProperty('valueOf', JSMakeFunction(AHeap.NewNativeFunction('valueOf', @JSSymbolProtoValueOf)));

  descGetter := AHeap.NewNativeFunction('get description', @JSSymbolProtoGetDescription);
  symProto.DefineGetter('description', JSMakeFunction(descGetter));

  symCtor := AHeap.NewNativeFunction('Symbol', @JSSymbolCtor);
  symCtor.SetProperty('prototype', JSMakeObject(symProto));
  symProto.DefineDataProperty('constructor', JSMakeFunction(symCtor), True, False, True);
  symCtor.SetProperty('for', JSMakeFunction(AHeap.NewNativeFunction('for', @JSSymbolFor)));
  symCtor.SetProperty('keyFor', JSMakeFunction(AHeap.NewNativeFunction('keyFor', @JSSymbolKeyFor)));

  // Well-known symbols
  if GWellKnownSymbols = nil then
    GWellKnownSymbols := TDictionary<string, Int32>.Create();
  AddWellKnownSymbol(symCtor, 'iterator', 'Symbol.iterator');
  AddWellKnownSymbol(symCtor, 'toStringTag', 'Symbol.toStringTag');
  AddWellKnownSymbol(symCtor, 'hasInstance', 'Symbol.hasInstance');
  AddWellKnownSymbol(symCtor, 'isConcatSpreadable', 'Symbol.isConcatSpreadable');
  AddWellKnownSymbol(symCtor, 'species', 'Symbol.species');
  AddWellKnownSymbol(symCtor, 'toPrimitive', 'Symbol.toPrimitive');
  AddWellKnownSymbol(symCtor, 'asyncIterator', 'Symbol.asyncIterator');
  AddWellKnownSymbol(symCtor, 'match', 'Symbol.match');
  AddWellKnownSymbol(symCtor, 'matchAll', 'Symbol.matchAll');
  AddWellKnownSymbol(symCtor, 'replace', 'Symbol.replace');
  AddWellKnownSymbol(symCtor, 'search', 'Symbol.search');
  AddWellKnownSymbol(symCtor, 'split', 'Symbol.split');

  AEnv.Define('Symbol', JSMakeFunction(symCtor));
end;

initialization

finalization
  if GSymbolRegistry <> nil then
    GSymbolRegistry := nil;
  if GWellKnownSymbols <> nil then
    GWellKnownSymbols := nil;

end.
