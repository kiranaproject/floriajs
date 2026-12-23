{ ************************************************************************** }
{                                                                          }
{   Floria JS (floriajs) — Bytecode Instruction Set & Chunk Container      }
{                                                                          }
{   Defines virtual machine opcodes, instruction encoding, constant pool,  }
{   and bytecode chunks for the QML V4-class execution engine.             }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

unit floria.js.bytecode;


interface

uses
  Classes, SysUtils, StrUtils, Generics.Collections, floria.js.types, floria.js.value;

type
  { VM Opcode Enumeration }
  TFloriaJSOpcode = (
    opNop,
    // Stack Manipulation
    opPop,               // Pop top value
    opDup,               // Duplicate top value
    opDup2,              // Duplicate top two values
    opSwap,              // Swap top two values

    // Primitives & Constants
    opConst,             // Push constant from pool: Imm = const index
    opUndefined,         // Push undefined
    opNull,              // Push null
    opTrue,              // Push true
    opFalse,             // Push false
    opZero,              // Push number 0
    opOne,               // Push number 1

    // Variables & Environments
    opLoadLoc,           // Push local variable: Imm = slot index
    opStoreLoc,          // Store top into local slot: Imm = slot index (leaves value on stack)
    opSetLoc,            // Store top into local slot and pop: Imm = slot index
    opLoadGlobal,        // Push global by name: Imm = const index (string)
    opStoreGlobal,       // Store into global: Imm = const index (string), leaves value on stack
    opSetGlobal,         // Store into global: Imm = const index (string), pops value
    opLoadEnv,           // Push variable from environment: Imm = const index (name)
    opLoadEnvQuiet,      // Push variable from environment without ReferenceError: Imm = const index (name)
    opStoreEnv,          // Store variable into environment: Imm = const index (name)
    opDefineEnv,         // Define variable into current environment: Imm = const index (name), pops value
    opDefineConst,       // Define const variable into current environment: Imm = const index (name), pops value
    opDefineLet,         // Define let variable into current environment: Imm = const index (name), pops value
    opDeclareVar,        // Declare var into current environment if not present: Imm = const index (name)
    opDeclareLet,        // Declare uninitialized let binding: Imm = const index (name)
    opDeclareConst,      // Declare uninitialized const binding: Imm = const index (name)
    opPushEnv,           // Push child environment on current call frame
    opPushWith,          // Pop object -> push environment delegating to it
    opPopEnv,            // Pop child environment from current call frame

    // Objects & Arrays
    opNewObject,         // Push new empty object
    opNewArray,          // Push new array: Imm = element count
    opArrayMarkHole,     // Peek array -> mark element as a hole: Imm = index
    opArrayPushHole,     // Pop array -> append a hole to it (pushes nothing)
    opSpreadIterable,    // Pop iterable -> push a dense array of its items
    opGetProp,           // Pop prop, pop obj -> push obj[prop]
    opGetPropNamed,      // Pop obj -> push obj[name]: Imm = const index (name)
    opSetProp,           // Pop val, pop prop, pop obj -> obj[prop] = val, push val
    opSetPropNamed,      // Pop val, pop obj -> obj[name] = val: Imm = const index, push val
    opGetPropOptional,   // Pop prop, pop obj -> if null/undefined push undefined else obj[prop]
    opGetPropNamedOpt,   // Pop obj -> if null/undefined push undefined else obj[name]: Imm = const index
    opGetPrivate,        // Pop obj -> push obj's private name: Imm = const index (brand#name)
    opSetPrivate,        // Pop val, pop obj -> obj's private name = val: Imm = const index
    opHasPrivate,        // Pop obj -> push whether obj has the private name: Imm = const index
    opDefinePrivate,     // Pop value, pop obj -> define a private name: Imm = const index
    opDefinePrivateMethod, // Pop value, pop obj -> define a private method: Imm = const index
    opDefinePrivateGetter, // Pop getter, pop obj -> define a private getter: Imm = const index
    opDefinePrivateSetter, // Pop setter, pop obj -> define a private setter: Imm = const index
    opPrivateIn,         // Pop val, pop obj -> push whether obj carries the brand: Imm = const index
    opNewTarget,         // Push the current frame's new.target
    opToPropertyKey,     // Pop val -> convert to property key (Symbol or ToPrimitive string)
    opDefineGetter,      // Pop getter, peek obj -> define getter: Imm = const index (or -1 if key on stack)
    opDefineSetter,      // Pop setter, peek obj -> define setter: Imm = const index (or -1 if key on stack)
    opObjectRest,        // Pop N keys, pop obj -> push rest object: Imm = key count
    opDeleteProp,        // Pop prop, pop obj -> push delete obj[prop]
    opSetProto,          // Pop proto, pop obj -> set obj's prototype (class wiring)
    opDefineField,       // Pop value, pop obj -> define enumerable writable configurable prop: Imm = name
    opDefineFieldKey,    // Pop value, pop key, pop obj -> define enumerable writable configurable prop by key
    opDefineHidden,      // Pop value, pop obj -> define non-enumerable prop: Imm = name
    opDefineGetterHidden,// Pop getter, pop obj -> define non-enumerable getter: Imm = name
    opDefineSetterHidden,// Pop setter, pop obj -> define non-enumerable setter: Imm = name
    opDefineHiddenKey,   // Pop value, pop key, pop obj -> define non-enumerable prop by key
    opDefineGetterKey,   // Pop getter, pop key, pop obj -> define non-enumerable getter by key
    opDefineSetterKey,   // Pop setter, pop key, pop obj -> define non-enumerable setter by key
    opDeleteEnv,         // Push false when the named binding exists, else true
                         // (Imm = const index). Never reads the binding.
    opIn,                // Pop obj, pop prop -> push prop in obj
    opInstanceOf,        // Pop ctor, pop obj -> push obj instanceof ctor

    // Arithmetic & Bitwise
    opAdd,               // a + b
    opSub,               // a - b
    opMul,               // a * b
    opDiv,               // a / b
    opMod,               // a % b
    opPower,             // a ** b
    opNeg,               // -a
    opPos,               // +a
    opBitNot,            // ~a
    opBitAnd,            // a & b
    opBitOr,             // a | b
    opBitXor,            // a ^ b
    opShl,               // a << b
    opShr,               // a >> b (arithmetic, sign-propagating)
    opSar,               // a >>> b (logical, zero-filling)

    // Comparisons
    opEq,                // a == b
    opStrictEq,          // a === b
    opNotEq,             // a != b
    opStrictNotEq,       // a !== b
    opLt,                // a < b
    opLe,                // a <= b
    opGt,                // a > b
    opGe,                // a >= b

    // Unary & Logic
    opNot,               // !a
    opTypeOf,            // typeof a
    opVoid,              // void a -> push undefined
    opYield,             // Suspend the generator, yielding the value on top
    opAwait,             // await a -> resolve/await promise

    // Jumps & Control Flow
    opJump,              // Jump to absolute IP: Imm = target IP
    opJumpIfFalse,       // Pop cond; if falsy jump to Imm
    opJumpIfTrue,        // Pop cond; if truthy jump to Imm
    opJumpIfNullish,     // Peek cond; if not null/undefined jump to Imm, else pop cond
    opJumpNullish,       // Peek cond; if null/undefined pop cond and jump to Imm, else keep cond
    opJumpIfFalseyPeek,  // Peek cond; if falsy jump to Imm, else pop cond (for &&)
    opJumpIfTruthyPeek,  // Peek cond; if truthy jump to Imm, else pop cond (for ||)

    // Function Calls & Construction
    opCall,              // Call: Imm = arg count, stack: [callee, this, arg0..argN-1]
    opCallOpt,           // Optional call: Imm = arg count
    opCallEval,          // Direct eval call: Imm = arg count
    opCallEvalSpread,    // Direct eval with spread args: stack [callee, this, argsArray]
    opCallSpread,        // Call with spread args array: stack: [callee, this, argsArray]
    opNew,               // Construct: Imm = arg count, stack: [ctor, arg0..argN-1]
    opNewSpread,         // Construct with spread args array: stack: [ctor, argsArray]
    opReturn,            // Return top value from function
    opClosure,           // Instantiate function: Imm = function bytecode chunk index

    // Exceptions
    opThrow,             // Throw top value
    opPushTry,           // Push exception handler: Imm = catch IP offset
    opPopTry,            // Pop exception handler

    // Iteration Helpers
    opForInInit,         // Pop obj -> Push array of enumerable keys
    opForOfInit,         // Pop iterable -> push iterator
    opForAwaitInit,      // Pop iterable -> push sync or async iterator
    opSetYieldStar,      // Pop iterator -> remember it for yield* delegation
    opClearYieldStar,    // Forget the current yield* iterator
    opYieldStarDoneJump, // Jump when the delegated iterator completed
    opForOfNext,         // Peek iterator; push next value, or jump to Imm when done
    opAssertIterable,    // Peek iterable -> throw TypeError if not array/string

    // Loop & VM Control
    opHalt               // End of execution
  );

  { Single Bytecode Instruction }
  TFloriaJSInstruction = packed record
    Op: TFloriaJSOpcode;
    Imm: Int32;
    Line: Int32;
  end;

  { Bytecode Chunk for a Script or Function Prototype }
  TFloriaJSBytecode = class
  private
    FName: string;
    FCode: array of TFloriaJSInstruction;
    FCodeCount: Int32;
    FCodeCapacity: Int32;
    FConstants: array of TFloriaJSValue;
    FConstCount: Int32;
    FConstCapacity: Int32;
    FLocalNames: TStringList;
    FArgNames: TStringList;
    FSubFunctions: TList<TFloriaJSBytecode>;
    { One inline property cache per instruction index. The shape token makes
      the cached index valid only while the object's key sequence is unchanged. }
    FPropCacheShape: array of Int64;
    FPropCacheIndex: array of Int32;
    { Computed-string property sites cache the key text as well. }
    FKeyCacheShape: array of Int64;
    FKeyCacheIndex: array of Int32;
    FKeyCacheKey: array of string;
    FIsArrow: Boolean;
    FIsAsync: Boolean;
    FIsGenerator: Boolean;
    FIsAsyncGenerator: Boolean;
    FIsNamedExpression: Boolean;
    FSourceText: string;
    { The class brand whose body this code belongs to, so `eval` inside a method
      can resolve that class's private names. Empty outside a class body. }
    FClassBrand: string;
    { Space-separated private names declared by the class body this code belongs
      to, so eval inside a method can validate a private reference. }
    FClassPrivateNames: string;
    { False when the compiler resolved parameters and var declarations to
      frame slots, so the VM does not need to mirror them into the environment. }
    FLocalsInEnv: Boolean;
    { False when no code in this function can observe the arguments object. }
    FNeedsArguments: Boolean;
    FIsStrict: Boolean;
    FFunctionLength: Int32;

    procedure EnsureCodeCapacity();
    procedure EnsureConstCapacity();
  public
    constructor Create(const AName: string = '');
    destructor Destroy(); override;

    { Instruction Emission }
    function  Emit(AOp: TFloriaJSOpcode; AImm: Int32 = 0; ALine: Int32 = 0): Int32;
    procedure PatchJump(AIndex: Int32; ATarget: Int32);
    function  CurrentIP(): Int32;

    { Constant Pool }
    function  AddConstant(const AValue: TFloriaJSValue): Int32;
    function  AddStringConstant(const AStr: string): Int32;
    function  AddNumberConstant(ANum: Float64): Int32;
    function  GetConstant(AIndex: Int32): TFloriaJSValue; inline;
    function  GetStringConstant(AIndex: Int32): string; inline;
    function  GetConstantCount(): Int32;

    { Local Variables & Parameters }
    function  AddLocal(const AName: string): Int32;
    function  AddNewLocal(const APrefix: string = ''): Int32;
    function  FindLocal(const AName: string): Int32;
    function  GetLocalCount(): Int32;
    function  GetLocalName(AIndex: Int32): string;

    function  AddArgument(const AName: string): Int32;
    function  GetArgumentCount(): Int32;
    function  GetArgumentName(AIndex: Int32): string;

    { Sub-function Prototypes }
    function  AddSubFunction(AFunc: TFloriaJSBytecode): Int32;
    function  GetSubFunction(AIndex: Int32): TFloriaJSBytecode;
    function  GetSubFunctionCount(): Int32;

    { Instruction Access }
    function  GetInstruction(AIndex: Int32): TFloriaJSInstruction; inline;
    function  GetInstructionCount(): Int32; inline;

    function  LookupPropertyCache(AIP: Int32; AShape: Int64;
      out AIndex: Int32): Boolean; inline;
    procedure StorePropertyCache(AIP: Int32; AShape: Int64; AIndex: Int32);
    function  LookupKeyPropertyCache(AIP: Int32; AShape: Int64;
      const AKey: string; out AIndex: Int32): Boolean;
    procedure StoreKeyPropertyCache(AIP: Int32; AShape: Int64;
      const AKey: string; AIndex: Int32);

    { Disassembly / Debug }
    function  Disassemble(): string;
    function  DisassembleInstruction(AIndex: Int32): string;

    property Name: string read FName write FName;
    property IsArrow: Boolean read FIsArrow write FIsArrow;
    property IsAsync: Boolean read FIsAsync write FIsAsync;
    property IsAsyncGenerator: Boolean read FIsAsyncGenerator write FIsAsyncGenerator;
    property IsNamedExpression: Boolean read FIsNamedExpression write FIsNamedExpression;
    property SourceText: string read FSourceText write FSourceText;
    property ClassBrand: string read FClassBrand write FClassBrand;
    property ClassPrivateNames: string read FClassPrivateNames write FClassPrivateNames;
    property LocalsInEnv: Boolean read FLocalsInEnv write FLocalsInEnv;
    property NeedsArguments: Boolean read FNeedsArguments write FNeedsArguments;
    { A generator body runs on demand and suspends at `yield`. }
    property IsGenerator: Boolean read FIsGenerator write FIsGenerator;
    property IsStrict: Boolean read FIsStrict write FIsStrict;
    { Number of formal parameters before the first default or rest parameter. }
    property FunctionLength: Int32 read FFunctionLength write FFunctionLength;
  end;

function FloriaJSOpcodeToString(AOp: TFloriaJSOpcode): string;

implementation

function FloriaJSOpcodeToString(AOp: TFloriaJSOpcode): string;
begin
  case AOp of
    opNop:              Result := 'NOP';
    opPop:              Result := 'POP';
    opDup:              Result := 'DUP';
    opDup2:             Result := 'DUP2';
    opSwap:             Result := 'SWAP';
    opConst:            Result := 'CONST';
    opUndefined:        Result := 'UNDEFINED';
    opNull:             Result := 'NULL';
    opTrue:             Result := 'TRUE';
    opFalse:            Result := 'FALSE';
    opZero:             Result := 'ZERO';
    opOne:              Result := 'ONE';
    opLoadLoc:          Result := 'LOAD_LOC';
    opStoreLoc:         Result := 'STORE_LOC';
    opSetLoc:           Result := 'SET_LOC';
    opLoadGlobal:       Result := 'LOAD_GLOBAL';
    opStoreGlobal:      Result := 'STORE_GLOBAL';
    opSetGlobal:        Result := 'SET_GLOBAL';
    opLoadEnv:          Result := 'LOAD_ENV';
    opLoadEnvQuiet:     Result := 'LOAD_ENV_QUIET';
    opStoreEnv:         Result := 'STORE_ENV';
    opDefineEnv:        Result := 'DEFINE_ENV';
    opDefineConst:      Result := 'DEFINE_CONST';
    opDefineLet:        Result := 'DEFINE_LET';
    opDeclareVar:       Result := 'DECLARE_VAR';
    opDeclareLet:       Result := 'DECLARE_LET';
    opDeclareConst:     Result := 'DECLARE_CONST';
    opPushEnv:          Result := 'PUSH_ENV';
    opPushWith:         Result := 'PUSH_WITH';
    opPopEnv:           Result := 'POP_ENV';
    opNewObject:        Result := 'NEW_OBJECT';
    opNewArray:         Result := 'NEW_ARRAY';
    opArrayMarkHole:    Result := 'ARRAY_MARK_HOLE';
    opArrayPushHole:    Result := 'ARRAY_PUSH_HOLE';
    opSpreadIterable:   Result := 'SPREAD_ITERABLE';
    opGetProp:          Result := 'GET_PROP';
    opGetPropNamed:     Result := 'GET_PROP_NAMED';
    opSetProp:          Result := 'SET_PROP';
    opSetPropNamed:     Result := 'SET_PROP_NAMED';
    opGetPropOptional:  Result := 'GET_PROP_OPT';
    opGetPropNamedOpt:  Result := 'GET_PROP_NAMED_OPT';
    opGetPrivate:       Result := 'GET_PRIVATE';
    opSetPrivate:       Result := 'SET_PRIVATE';
    opHasPrivate:       Result := 'HAS_PRIVATE';
    opDefinePrivate:    Result := 'DEFINE_PRIVATE';
    opDefinePrivateMethod: Result := 'DEFINE_PRIV_METHOD';
    opDefinePrivateGetter: Result := 'DEFINE_PRIV_GETTER';
    opDefinePrivateSetter: Result := 'DEFINE_PRIV_SETTER';
    opPrivateIn:        Result := 'PRIVATE_IN';
    opNewTarget:        Result := 'NEW_TARGET';
    opToPropertyKey:    Result := 'TO_PROPERTY_KEY';
    opDefineGetter:     Result := 'DEFINE_GETTER';
    opDefineSetter:     Result := 'DEFINE_SETTER';
    opObjectRest:       Result := 'OBJECT_REST';
    opDeleteProp:       Result := 'DELETE_PROP';
    opSetProto:         Result := 'SET_PROTO';
    opDefineField:      Result := 'DEFINE_FIELD';
    opDefineFieldKey:   Result := 'DEFINE_FIELD_KEY';
    opDefineHidden:     Result := 'DEFINE_HIDDEN';
    opDefineGetterHidden: Result := 'DEFINE_GETTER_HIDDEN';
    opDefineSetterHidden: Result := 'DEFINE_SETTER_HIDDEN';
    opDefineHiddenKey:  Result := 'DEFINE_HIDDEN_KEY';
    opDefineGetterKey:  Result := 'DEFINE_GETTER_KEY';
    opDefineSetterKey:  Result := 'DEFINE_SETTER_KEY';
    opDeleteEnv:        Result := 'DELETE_ENV';
    opIn:               Result := 'IN';
    opInstanceOf:       Result := 'INSTANCEOF';
    opAdd:              Result := 'ADD';
    opSub:              Result := 'SUB';
    opMul:              Result := 'MUL';
    opDiv:              Result := 'DIV';
    opMod:              Result := 'MOD';
    opPower:            Result := 'POWER';
    opNeg:              Result := 'NEG';
    opPos:              Result := 'POS';
    opBitNot:           Result := 'BIT_NOT';
    opBitAnd:           Result := 'BIT_AND';
    opBitOr:            Result := 'BIT_OR';
    opBitXor:           Result := 'BIT_XOR';
    opShl:              Result := 'SHL';
    opShr:              Result := 'SHR';
    opSar:              Result := 'SAR';
    opEq:               Result := 'EQ';
    opStrictEq:         Result := 'STRICT_EQ';
    opNotEq:            Result := 'NOT_EQ';
    opStrictNotEq:      Result := 'STRICT_NOT_EQ';
    opLt:               Result := 'LT';
    opLe:               Result := 'LE';
    opGt:               Result := 'GT';
    opGe:               Result := 'GE';
    opNot:              Result := 'NOT';
    opTypeOf:           Result := 'TYPEOF';
    opVoid:             Result := 'VOID';
    opYield:            Result := 'YIELD';
    opAwait:            Result := 'AWAIT';
    opJump:             Result := 'JUMP';
    opJumpIfFalse:      Result := 'JUMP_IF_FALSE';
    opJumpIfTrue:       Result := 'JUMP_IF_TRUE';
    opJumpIfNullish:    Result := 'JUMP_IF_NULLISH';
    opJumpNullish:      Result := 'JUMP_NULLISH';
    opJumpIfFalseyPeek: Result := 'JUMP_IF_FALSEY_PEEK';
    opJumpIfTruthyPeek: Result := 'JUMP_IF_TRUTHY_PEEK';
    opCall:             Result := 'CALL';
    opCallOpt:          Result := 'CALL_OPT';
    opCallEval:         Result := 'CALL_EVAL';
    opCallEvalSpread:   Result := 'CALL_EVAL_SPREAD';
    opCallSpread:       Result := 'CALL_SPREAD';
    opNew:              Result := 'NEW';
    opNewSpread:        Result := 'NEW_SPREAD';
    opReturn:           Result := 'RETURN';
    opClosure:          Result := 'CLOSURE';
    opThrow:            Result := 'THROW';
    opPushTry:          Result := 'PUSH_TRY';
    opPopTry:           Result := 'POP_TRY';
    opForInInit:        Result := 'FOR_IN_INIT';
    opForOfInit:        Result := 'FOR_OF_INIT';
    opForAwaitInit:     Result := 'FOR_AWAIT_INIT';
    opSetYieldStar:     Result := 'SET_YIELD_STAR';
    opClearYieldStar:   Result := 'CLEAR_YIELD_STAR';
    opYieldStarDoneJump: Result := 'YIELD_STAR_DONE_JUMP';
    opForOfNext:        Result := 'FOR_OF_NEXT';
    opAssertIterable:   Result := 'ASSERT_ITERABLE';
    opHalt:             Result := 'HALT';
  else
    Result := 'UNKNOWN';
  end;
end;

{ TFloriaJSBytecode }

constructor TFloriaJSBytecode.Create(const AName: string);
begin
  inherited Create();
  FName := AName;
  FCodeCount := 0;
  FCodeCapacity := 32;
  SetLength(FCode, FCodeCapacity);

  FConstCount := 0;
  FConstCapacity := 16;
  SetLength(FConstants, FConstCapacity);

  FLocalNames := TStringList.Create();
  FArgNames := TStringList.Create();
  FSubFunctions := TList<TFloriaJSBytecode>.Create();
  FIsArrow := False;
  FIsAsync := False;
  FIsGenerator := False;
  FIsAsyncGenerator := False;
  FIsNamedExpression := False;
  FLocalsInEnv := True;
  FNeedsArguments := True;
  FIsStrict := False;
  FFunctionLength := 0;
end;

destructor TFloriaJSBytecode.Destroy();
begin
  SetLength(FCode, 0);
  SetLength(FConstants, 0);
  FLocalNames := nil;
  FArgNames := nil;
  FSubFunctions := nil;
  inherited Destroy();
end;

procedure TFloriaJSBytecode.EnsureCodeCapacity();
begin
  if FCodeCount >= FCodeCapacity then
  begin
    FCodeCapacity := FCodeCapacity * 2;
    SetLength(FCode, FCodeCapacity);
  end;
end;

procedure TFloriaJSBytecode.EnsureConstCapacity();
begin
  if FConstCount >= FConstCapacity then
  begin
    FConstCapacity := FConstCapacity * 2;
    SetLength(FConstants, FConstCapacity);
  end;
end;

function TFloriaJSBytecode.Emit(AOp: TFloriaJSOpcode; AImm: Int32; ALine: Int32): Int32;
begin
  EnsureCodeCapacity();
  FCode[FCodeCount].Op := AOp;
  FCode[FCodeCount].Imm := AImm;
  FCode[FCodeCount].Line := ALine;
  Result := FCodeCount;
  Inc(FCodeCount);
end;

procedure TFloriaJSBytecode.PatchJump(AIndex: Int32; ATarget: Int32);
begin
  if (AIndex >= 0) and (AIndex < FCodeCount) then
    FCode[AIndex].Imm := ATarget;
end;

function TFloriaJSBytecode.CurrentIP(): Int32;
begin
  Result := FCodeCount;
end;

function TFloriaJSBytecode.AddConstant(const AValue: TFloriaJSValue): Int32;
var
  i: Int32;
begin
  // De-duplicate primitives
  for i := 0 to FConstCount - 1 do
  begin
    if JSStrictEqual(FConstants[i], AValue) then
      Exit(i);
  end;

  EnsureConstCapacity();
  FConstants[FConstCount] := AValue;
  Result := FConstCount;
  Inc(FConstCount);
end;

function TFloriaJSBytecode.AddStringConstant(const AStr: string): Int32;
begin
  Result := AddConstant(JSMakeString(AStr));
end;

function TFloriaJSBytecode.AddNumberConstant(ANum: Float64): Int32;
begin
  Result := AddConstant(JSMakeNumber(ANum));
end;

function TFloriaJSBytecode.GetConstant(AIndex: Int32): TFloriaJSValue;
begin
  if (AIndex >= 0) and (AIndex < FConstCount) then
    Result := FConstants[AIndex]
  else
    Result := JSMakeUndefined();
end;

function TFloriaJSBytecode.GetStringConstant(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FConstCount) then
  begin
    if FConstants[AIndex].Kind = fjstString then
      Exit(FConstants[AIndex].StrVal);
    Exit(FConstants[AIndex].ToString());
  end;
  Result := '';
end;

function TFloriaJSBytecode.GetConstantCount(): Int32;
begin
  Result := FConstCount;
end;

function TFloriaJSBytecode.AddLocal(const AName: string): Int32;
begin
  Result := FindLocal(AName);
  if Result >= 0 then Exit;

  Result := FLocalNames.Add(AName);
end;

function TFloriaJSBytecode.AddNewLocal(const APrefix: string): Int32;
begin
  if APrefix <> '' then
    Result := FLocalNames.Add(APrefix + '_' + IntToStr(FLocalNames.Count))
  else
    Result := FLocalNames.Add('$tmp_' + IntToStr(FLocalNames.Count));
end;

function TFloriaJSBytecode.FindLocal(const AName: string): Int32;
begin
  Result := FLocalNames.IndexOf(AName);
end;

function TFloriaJSBytecode.GetLocalCount(): Int32;
begin
  Result := FLocalNames.Count;
end;

function TFloriaJSBytecode.GetLocalName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FLocalNames.Count) then
    Result := FLocalNames[AIndex]
  else
    Result := '';
end;

function TFloriaJSBytecode.AddArgument(const AName: string): Int32;
begin
  Result := FArgNames.Add(AName);
  Inc(FFunctionLength);
  AddLocal(AName);
end;

function TFloriaJSBytecode.GetArgumentCount(): Int32;
begin
  Result := FArgNames.Count;
end;

function TFloriaJSBytecode.GetArgumentName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FArgNames.Count) then
    Result := FArgNames[AIndex]
  else
    Result := '';
end;

function TFloriaJSBytecode.AddSubFunction(AFunc: TFloriaJSBytecode): Int32;
begin
  FSubFunctions.Add(AFunc);
  Result := FSubFunctions.Count - 1;
end;

function TFloriaJSBytecode.GetSubFunction(AIndex: Int32): TFloriaJSBytecode;
begin
  if (AIndex >= 0) and (AIndex < FSubFunctions.Count) then
    Result := TFloriaJSBytecode(FSubFunctions[AIndex])
  else
    Result := nil;
end;

function TFloriaJSBytecode.GetSubFunctionCount(): Int32;
begin
  Result := FSubFunctions.Count;
end;

function TFloriaJSBytecode.GetInstruction(AIndex: Int32): TFloriaJSInstruction;
begin
  if (AIndex >= 0) and (AIndex < FCodeCount) then
    Result := FCode[AIndex]
  else
  begin
    Result.Op := opHalt;
    Result.Imm := 0;
    Result.Line := 0;
  end;
end;

function TFloriaJSBytecode.GetInstructionCount(): Int32;
begin
  Result := FCodeCount;
end;

function TFloriaJSBytecode.LookupPropertyCache(AIP: Int32; AShape: Int64;
  out AIndex: Int32): Boolean;
begin
  AIndex := -1;
  if (AIP < 0) or (AIP >= System.Length(FPropCacheShape)) then
    Exit(False);
  Result := (FPropCacheShape[AIP] = AShape) and (AShape >= 0);
  if Result then
    AIndex := FPropCacheIndex[AIP];
end;

procedure TFloriaJSBytecode.StorePropertyCache(AIP: Int32; AShape: Int64;
  AIndex: Int32);
var
  i, oldLen, targetLen: Int32;
begin
  if AIP < 0 then
    Exit;
  if AIP >= System.Length(FPropCacheShape) then
  begin
    oldLen := System.Length(FPropCacheShape);
    targetLen := FCodeCount;
    if AIP + 1 > targetLen then
      targetLen := AIP + 1;
    SetLength(FPropCacheShape, targetLen);
    SetLength(FPropCacheIndex, targetLen);
    for i := oldLen to targetLen - 1 do
      FPropCacheShape[i] := -1;
  end;
  FPropCacheShape[AIP] := AShape;
  FPropCacheIndex[AIP] := AIndex;
end;

function TFloriaJSBytecode.LookupKeyPropertyCache(AIP: Int32; AShape: Int64;
  const AKey: string; out AIndex: Int32): Boolean;
begin
  AIndex := -1;
  if (AIP < 0) or (AIP >= System.Length(FKeyCacheShape)) then
    Exit(False);
  Result := (FKeyCacheShape[AIP] = AShape) and (AShape >= 0) and
    (FKeyCacheKey[AIP] = AKey);
  if Result then
    AIndex := FKeyCacheIndex[AIP];
end;

procedure TFloriaJSBytecode.StoreKeyPropertyCache(AIP: Int32; AShape: Int64;
  const AKey: string; AIndex: Int32);
var
  i, oldLen, targetLen: Int32;
begin
  if AIP < 0 then
    Exit;
  if AIP >= System.Length(FKeyCacheShape) then
  begin
    oldLen := System.Length(FKeyCacheShape);
    targetLen := FCodeCount;
    if AIP + 1 > targetLen then
      targetLen := AIP + 1;
    SetLength(FKeyCacheShape, targetLen);
    SetLength(FKeyCacheIndex, targetLen);
    SetLength(FKeyCacheKey, targetLen);
    for i := oldLen to targetLen - 1 do
      FKeyCacheShape[i] := -1;
  end;
  FKeyCacheShape[AIP] := AShape;
  FKeyCacheIndex[AIP] := AIndex;
  FKeyCacheKey[AIP] := AKey;
end;

function TFloriaJSBytecode.Disassemble(): string;
var
  sb: TStringBuilder;
  i: Int32;
begin
  sb := TStringBuilder.Create();
  try
    if FName <> '' then
      sb.AppendLine('=== Disassembly: ' + FName + ' ===')
    else
      sb.AppendLine('=== Disassembly: <anonymous> ===');

    sb.AppendLine(Format('Locals: %d, Args: %d, Constants: %d', [FLocalNames.Count, FArgNames.Count, FConstCount]));

    for i := 0 to FCodeCount - 1 do
      sb.AppendLine(DisassembleInstruction(i));

    Result := sb.ToString();
  finally
    sb := nil;
  end;
end;

function TFloriaJSBytecode.DisassembleInstruction(AIndex: Int32): string;
var
  inst: TFloriaJSInstruction;
  opStr, comment: string;
begin
  if (AIndex < 0) or (AIndex >= FCodeCount) then
    Exit(Format('%04d  INVALID', [AIndex]));

  inst := FCode[AIndex];
  opStr := FloriaJSOpcodeToString(inst.Op);
  comment := '';

  case inst.Op of
    opConst:
      comment := '; ' + GetConstant(inst.Imm).ToString();
    opLoadLoc, opStoreLoc, opSetLoc:
      comment := '; ' + GetLocalName(inst.Imm);
    opLoadGlobal, opStoreGlobal, opSetGlobal, opLoadEnv, opStoreEnv, opDefineEnv, opDefineConst, opDefineLet, opDeclareVar, opDeclareLet, opDeclareConst, opGetPropNamed, opSetPropNamed, opGetPropNamedOpt, opGetPrivate, opSetPrivate, opHasPrivate, opDefinePrivate, opDefinePrivateMethod, opDefinePrivateGetter, opDefinePrivateSetter, opPrivateIn, opNewTarget, opDefineField, opDefineHidden, opDefineGetterHidden, opDefineSetterHidden, opDefineHiddenKey, opDefineGetterKey, opDefineSetterKey, opDeleteEnv:
      comment := '; ' + GetConstant(inst.Imm).ToString();
    opJump, opJumpIfFalse, opJumpIfTrue, opJumpIfNullish, opJumpNullish, opJumpIfFalseyPeek, opJumpIfTruthyPeek, opPushTry:
      comment := Format('-> %04d', [inst.Imm]);
    opCall, opCallOpt, opCallEval, opNew:
      comment := Format('argc: %d', [inst.Imm]);
    opClosure:
      begin
        if (inst.Imm >= 0) and (inst.Imm < FSubFunctions.Count) then
          comment := '; ' + TFloriaJSBytecode(FSubFunctions[inst.Imm]).Name;
      end;
  end;

  if comment <> '' then
    Result := Format('%04d  %-20s %-8d %s', [AIndex, opStr, inst.Imm, comment])
  else
    Result := Format('%04d  %-20s %d', [AIndex, opStr, inst.Imm]);
end;

end.
