# Bytecode VM

floriajs executes JavaScript through a **bytecode compiler and stack-based
virtual machine**. The old recursive tree-walking evaluator has been retired;
the AST is still the parser's output, but it is compiled to flat bytecode
before execution.

This page explains the VM architecture, the instruction set, the execution
model, and the extension points.

## Pipeline

```text
JavaScript source
       │
       ▼
 TFloriaJSLexer ── tokens ──► TFloriaJSParser
                                  │
                                  ▼
                             AST (floria.js.ast)
                                  │
                                  ▼
                        TFloriaJSCompiler
                                  │
                                  ▼
                    TFloriaJSBytecode chunk
                    (code, constants, locals,
                     arguments, sub-functions)
                                  │
                                  ▼
                           TFloriaJSVM
                    (value stack, call frames,
                     try handlers, environments)
                                  │
                    ┌─────────────┴─────────────┐
                    ▼                           ▼
           TFloriaJSEnvironment           TFloriaJSHeap
           (lexical scopes)               (values, objects,
                                           prototypes, jobs)
```

`TFloriaJSContext` owns the whole pipeline: a heap, global environment,
bytecode compiler, VM, and console buffer. It compiles and runs a script on
each `Evaluate` call; there is currently no persistent compilation cache.

## Units

| Unit | Responsibility |
| :--- | :--- |
| `floria.js.bytecode` | Opcode enum, instruction record, constant pool, chunks, disassembler. |
| `floria.js.compiler` | AST → bytecode compiler. |
| `floria.js.vm` | Stack machine, call frames, exception handlers, execution loop. |
| `floria.js.compiler` / `.vm` are re-exported by `floriajs` as `TFloriaJSCompiler` and `TFloriaJSVM`. |

## Bytecode chunk

`TFloriaJSBytecode` is both the compiled unit and the function prototype:

```pascal
TFloriaJSInstruction = packed record
  Op: TFloriaJSOpcode;
  Imm: Int32;    // operand: constant index, local slot, jump target, arg count
  Line: Int32;   // source line for diagnostics
end;
```

A chunk contains:

- **Code**: an array of instructions.
- **Constants**: a pool of `TFloriaJSValue` constants (numbers, strings, etc.).
- **Local names**: named local slots (used by compiler temporaries and
  function locals).
- **Argument names**: the function signature.
- **Function length**: the observable `fn.length`, counted before the first
  default-valued or rest parameter.
- **Sub-functions**: nested function chunks created by `opClosure`.
- **Flags**: `IsArrow`, `IsAsync`.
- **Reference count**: `Retain`/`Release`, so closures can outlive the script
  that declared them.

Key methods:

```pascal
function  Emit(AOp: TFloriaJSOpcode; AImm: Int32 = 0; ALine: Int32 = 0): Integer;
procedure PatchJump(AIndex: Integer; ATarget: Integer);
function  AddConstant(const AValue: TFloriaJSValue): Integer;
function  AddStringConstant(const AStr: string): Integer;
function  AddNumberConstant(ANum: Double): Integer;
function  AddLocal(const AName: string): Integer;
function  AddArgument(const AName: string): Integer;
function  AddSubFunction(AFunc: TFloriaJSBytecode): Integer;
function  Disassemble(): string;
```

`Disassemble` is the main inspection tool when debugging the compiler.

## Compiler

`TFloriaJSCompiler` walks the AST and emits bytecode.

```pascal
function CompileProgram(AProgram: TFloriaJSProgram): TFloriaJSBytecode;
function CompileExpression(AExpr: TFloriaJSExprNode): TFloriaJSBytecode;
function CompileFunctionBody(const AName: string; AParams: TStringList;
  ABody: TFloriaJSStmtNode; AIsAsync: Boolean = False;
  AIsArrow: Boolean = False): TFloriaJSBytecode;
```

Coverage:

- **Expressions**: literals, identifiers, unary/binary/conditional,
  assignment/compound assignment, member access (named/computed/optional),
  calls (plain, optional, spread, `new`), arrays/objects (including spread,
  holes, methods, getters/setters), functions/arrows, template interpolation,
  `delete`, `typeof`, `in`, `instanceof`, comma.
- **Statements**: declarations and destructuring, blocks, `if`, classic
  `for`, `for…in`/`for…of`, `while`/`do…while`, `switch`, `try`/`catch`/
  `finally`, `throw`, `return`, `break`/`continue`, labeled statements,
  function declarations, and classes (lowered to constructor functions plus
  prototype wiring via `SET_PROTO` and `DEFINE_HIDDEN`).
- **Scopes**: block-scoped `let`/`const` emit `PUSH_ENV`/`POP_ENV`; `var`
  declarations bind in the enclosing function/top-level environment. Classic
  `for` headers with `let`/`const` get an outer loop environment and a fresh
  per-iteration environment for each body execution; `for…in`/`for…of` also
  create per-iteration environments. Function calls get a call environment
  when they need one; slot-safe leaf functions skip it. Closures capture the
  environment they need.
- **Control flow**: loops and conditionals emit jumps patched after the body;
  `break`/`continue` are collected per loop context and patched to the right
  targets.
- **Exceptions**: `try` emits `PUSH_TRY`/`POP_TRY` around the protected range,
  with catch/finally targets patched by the compiler.
- **Top-level completion value**: the compiler keeps a hidden `$result` local
  and stores each top-level expression statement into it, matching the
  completion-value behaviour of scripts.

### Locals and environments

The VM has stack local slots. The compiler uses them for compiler temporaries
and, in leaf functions with simple parameters and no closures/`eval`/`with`, for
parameters and `var` bindings. Other variables are resolved through
`TFloriaJSEnvironment` (`LOAD_ENV`/`STORE_ENV`/`DEFINE_ENV`) so closures,
block scoping, destructuring, `eval`, and delegate-object item scopes keep their
semantics. This is a pragmatic hybrid: slots remove name lookup from the hot
leaf-function path, while environments remain the source of truth where
dynamic scope is observable.

## VM

`TFloriaJSVM` is a stack machine.

```pascal
constructor Create(AHeap: TFloriaJSHeap = nil; AGlobalEnv: TFloriaJSEnvironment = nil);
destructor Destroy(); override;

function Execute(ABytecode: TFloriaJSBytecode;
  AEnv: TFloriaJSEnvironment = nil): TFloriaJSValue;
function CallFunction(const AFuncVal: TFloriaJSValue;
  const AArgs: array of TFloriaJSValue): TFloriaJSValue;
function CallFunction(const AFuncVal: TFloriaJSValue;
  const AArgs: array of TFloriaJSValue;
  const AThisVal: TFloriaJSValue): TFloriaJSValue;
function ConstructObject(const AFuncVal: TFloriaJSValue;
  const AArgs: array of TFloriaJSValue): TFloriaJSValue;

property Heap: TFloriaJSHeap read FHeap;
property GlobalEnv: TFloriaJSEnvironment read FGlobalEnv write FGlobalEnv;
property MaxCallDepth: Integer read FMaxCallDepth write FMaxCallDepth;
```

Internals:

- **Value stack** (`FStack`/`FSP`): operands and temporary values.
- **Call frames** (`FFrames`/`FFP`): bytecode, instruction pointer, base
  stack pointer, `this`, lexical and variable environments, initial
  environment, ownership flag, constructor flag/object.
- **Try handlers** (`FTryHandlers`): catch instruction pointer, frame index,
  stack depth, and environment to restore.
- **Environments**: a frame starts in the environment it needs (a call
  environment, the supplied binding environment, or the enclosing environment
  for a slot-safe leaf function) and can push child environments for blocks.
- **Calls**: `CallFunction` pushes local slots and runs a nested `RunLoop`.
  Functions that need environments bind parameters, `this`, and (only when
  used) `arguments` there. Native callbacks are invoked directly.
- **Errors**: `opThrow` and runtime errors call `HandleThrow`, which unwinds
  frames/stack to the nearest `PUSH_TRY` handler. Uncaught values are
  re-raised as `EFloriaJSThrow`.
- **Max call depth**: defaults to 512; exceeding it raises a `RangeError`.

### Instruction set

The opcode enum lives in `floria.js.bytecode`. The main groups are:

| Group | Opcodes |
| :--- | :--- |
| Stack | `NOP`, `POP`, `DUP`, `DUP2`, `SWAP` |
| Constants | `CONST`, `UNDEFINED`, `NULL`, `TRUE`, `FALSE`, `ZERO`, `ONE` |
| Locals | `LOAD_LOC`, `STORE_LOC`, `SET_LOC` |
| Globals/environments | `LOAD_GLOBAL`, `STORE_GLOBAL`, `SET_GLOBAL`, `LOAD_ENV`, `STORE_ENV`, `DEFINE_ENV`, `PUSH_ENV`, `POP_ENV` |
| Objects | `NEW_OBJECT`, `GET_PROP`, `GET_PROP_NAMED`, `SET_PROP`, `SET_PROP_NAMED`, `GET_PROP_OPT`, `GET_PROP_NAMED_OPT`, `DEFINE_GETTER`, `DEFINE_SETTER`, `OBJECT_REST`, `DELETE_PROP`, `DELETE_ENV`, `IN`, `INSTANCEOF` |
| Arrays | `NEW_ARRAY`, `ARRAY_MARK_HOLE`, `ARRAY_PUSH_HOLE`, `SPREAD_ITERABLE` |
| Arithmetic | `ADD`, `SUB`, `MUL`, `DIV`, `MOD`, `POWER`, `NEG`, `POS`, `BIT_NOT`, `BIT_AND`, `BIT_OR`, `BIT_XOR`, `SHL`, `SHR`, `SAR` |
| Comparison | `EQ`, `STRICT_EQ`, `NOT_EQ`, `STRICT_NOT_EQ`, `LT`, `LE`, `GT`, `GE` |
| Unary/logic | `NOT`, `TYPEOF`, `VOID`, `AWAIT` |
| Jumps | `JUMP`, `JUMP_IF_FALSE`, `JUMP_IF_TRUE`, `JUMP_IF_NULLISH`, `JUMP_IF_FALSEY_PEEK`, `JUMP_IF_TRUTHY_PEEK` |
| Calls | `CALL`, `CALL_OPT`, `CALL_SPREAD`, `NEW`, `NEW_SPREAD`, `RETURN`, `CLOSURE` |
| Exceptions | `THROW`, `PUSH_TRY`, `POP_TRY` |
| Iteration | `FOR_IN_INIT`, `FOR_OF_INIT` |
| Control | `HALT` |

`FloriaJSOpcodeToString` maps opcodes to names for dumps. Note that some
opcode names are historical; for example `SHR`/`SAR` correspond to the two
right-shift forms in the parser.

`ARRAY_MARK_HOLE` (peek the array, mark `Imm` as a hole) and `ARRAY_PUSH_HOLE`
(pop the array, append a hole) carry the elisions of an array literal. They are
needed because `NEW_ARRAY` builds a dense array. `SPREAD_ITERABLE` pops a
value and pushes a dense array of its items, so spread of a holey array yields
explicit `undefined` elements and strings expand to characters.

## Engine integration

`TFloriaJSContext` exposes:

```pascal
property VM: TFloriaJSVM read FVM;
property Compiler: TFloriaJSCompiler read FCompiler;
property Backend: TFloriaJSExecutionBackend read FBackend write FBackend;
```

The public backend enum is:

```pascal
TFloriaJSExecutionBackend = (fjbInterpreter, fjbBytecodeVM);
```

`fjbBytecodeVM` is the default. `fjbInterpreter` is retained as a
compatibility enum value; the tree-walking evaluator no longer exists, and
both values currently execute through the bytecode VM. `EvaluateBytecode`
(and `TFloriaJSEngine.ExecuteBytecode`) exists as an explicit VM entry point;
`Evaluate` also uses the VM.

`Evaluate` parses and compiles the source each time. If the same script is
executed repeatedly, keep the returned `TFloriaJSBytecode` and call
`VM.Execute` yourself instead of re-parsing.

## FTML integration

- Each reactive binding compiles its expression **once**, when the binding is
  created, and reuses the chunk on every dependency update.
- Signal handlers are compiled lazily on first dispatch and cached on the
  signal entry.
- `TFloriaFTMLBindingManager` holds the VM and compiler and executes binding
  chunks with the item's environment.
- `IFloriaFTMLEngineContext` exposes `GetVM` and `GetCompiler` to items.

See the [FTML guide](ftml.md) and [FTML API](api/ftml.md).

## Performance

The VM replaces recursive AST dispatch with a flat instruction loop, local
slots for temporaries, jump-based control flow, and cached bytecode for
bindings. The roadmap records roughly **3–4×** throughput improvement over the
retired tree-walking evaluator on micro-benchmarks.

It is a **bytecode interpreter** with several hot-path reductions:

- Leaf-function parameters and `var` bindings use frame slots; other variables
  walk environments by name.
- Property access uses shape tokens and per-site inline caches for own data
  properties, with linear fallback for prototypes, accessors, and unusual
  receivers.
- The dispatch loop enters one Pascal `try`/`except` per run so a JavaScript
  throw can be routed to `HandleThrow`.
- Simple FTML binding expressions compile to AOT snippets and run without a VM
  frame.
- There is no machine-code JIT and no persistent bytecode cache.

The remaining optional performance work is the machine-code JIT described in
the roadmap.

## Debugging and extending

- Use `TFloriaJSBytecode.Disassemble` to inspect emitted code, constants, and
  sub-functions.
- To add an opcode:
  1. Add it to `TFloriaJSOpcode` and `FloriaJSOpcodeToString`.
  2. Emit it from `floria.js.compiler.pas`.
  3. Implement it in the `RunLoop` case in `floria.js.vm.pas`.
  4. Add a VM test in `TFloriaJSVMTest`, then a JavaScript-level test.
- Keep instruction operands in `Imm` (constant index, local slot, jump target,
  or argument count) and keep stack effects consistent with the compiler.
- Treat `TFloriaJSBytecode` as shareable: `Retain` before sharing with a
  function or binding, and `Release` when done.
