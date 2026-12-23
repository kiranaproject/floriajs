# floriajs — Floria JavaScript Runtime & Interop Engine

**floriajs** is a standalone Object Pascal JavaScript engine compiled with the **Blaise** compiler (`>= 0.16.0`) with zero external library dependencies. JavaScript is compiled to bytecode and executed on a stack-based virtual machine.

---

## Documentation

Full documentation lives in [`docs/`](docs/README.md):

- [Getting started](docs/getting-started.md) — build, embed, and call between Pascal and JavaScript.
- [Language support](docs/language-support.md) — implemented syntax, built-ins, and semantic differences.
- [Architecture](docs/architecture.md) — lexer, parser, compiler, bytecode VM, values, and memory model.
- [Bytecode VM](docs/bytecode-vm.md) — opcodes, compiler output, stack machine, and extension points.
- [API reference](docs/README.md#api-reference) — engine, values, and pipeline APIs.
- [Development guide](docs/development.md) — tests, gap scan, conventions, and adding features.
- [Roadmap](docs/roadmap.md) — prioritised missing features.

---

## Architecture & Unit Hierarchy

`floriajs` follows a clean, dotted-namespace unit structure. You can import individual modules or simply use `uses floriajs;` for single-unit convenience:

| Unit | Purpose | Key Classes & Types |
| :--- | :--- | :--- |
| **`floria.js.types`** | Fundamental types, result codes, and value tags | `TFloriaJSType`, `TFloriaJSResult`, `FLORIA_JS_OK` |
| **`floria.js.lexer`** | JavaScript tokenizer | `TFloriaJSLexer`, `TFloriaJSToken` |
| **`floria.js.ast`** | Expression and statement AST nodes | `TFloriaJSExprNode`, `TFloriaJSStmtNode` |
| **`floria.js.parser`** | Pratt expression parser and recursive-descent statement parser | `TFloriaJSParser` |
| **`floria.js.bytecode`** | Opcodes, instructions, constants, bytecode chunks | `TFloriaJSBytecode`, `TFloriaJSOpcode` |
| **`floria.js.compiler`** | AST-to-bytecode compiler | `TFloriaJSCompiler` |
| **`floria.js.vm`** | Stack-based bytecode interpreter | `TFloriaJSVM` |
| **`floria.js.value`** | Values, objects, arrays, functions, errors, promises, heap | `TFloriaJSValue`, `TFloriaJSHeap` |
| **`floria.js.env`** | Lexical scopes and bindings | `TFloriaJSEnvironment` |
| **`floria.js.arrays` / `.strings` / `.objects` / `.json`** | Built-in prototype and static methods | Array/String/Object/JSON support |
| **`floria.js.collections` / `.date` / `.symbol` / `.regexp` / `.uri` / `.timers`** | Advanced standard-library types and host globals | Map/Set, Date, Symbol, RegExp, URI, timers |
| **`floria.js.stdlib`** | Global library registration | `console`, `Math`, `Promise`, globals |
| **`floria.js.core`** | Runtime execution engine and context management | `TFloriaJSEngine`, `TFloriaJSContext` |
| **`floriajs`** | Umbrella unit re-exporting the public API | Single-unit inclusion (`uses floriajs;`) |

See [Architecture](docs/architecture.md) for the execution pipeline and the memory model.

## Quickstart

```pascal
program hello_floriajs;

uses
  SysUtils, floriajs;

var
  engine: TFloriaJSEngine;
  ctx: TFloriaJSContext;
  res: TFloriaJSResult;
begin
  engine := TFloriaJSEngine.Create();
  try
    ctx := engine.DefaultContext;
    ctx.SetVariable('version', FLORIA_JS_VERSION_STRING);

    res := ctx.Evaluate('console.log("Hello from FloriaJS!");');
    if res.Success then
      WriteLn('Execution succeeded: ', res.StringValue)
    else
      WriteLn('Execution failed: ', res.ErrorMessage);
  finally
    engine := nil;
  end;
end.
```

---

## Building & Testing

`floriajs` is built with **[PasBuild](https://github.com/graemeg/pasbuild)** and the **Blaise** compiler (`>= 0.16.0`) using `project.xml`.

### 1. Compile Library
```bash
./build.sh compile
# or
pasbuild compile -c blaise
```

### 2. Run Test Suite
```bash
./build.sh test
# or
pasbuild test -c blaise
```

### 3. Build Examples, CLI, & Install to Local PasBuild Repository
```bash
./build.sh examples
./build.sh install
./build.sh cli
```

### 4. Standalone CLI & REPL
```bash
./cli/target/floriajs --help
./cli/target/floriajs -e 'console.log(1 + 2)'
./cli/target/floriajs path/to/script.mjs
./cli/target/floriajs --strict -e 'let x = 21; console.log(x * 2)'
./cli/target/floriajs --disasm -e '1 + 2'
./cli/target/floriajs   # interactive REPL (.help, .clear, .exit)
```

### 5. Clean Build Artifacts
```bash
./build.sh clean
```

---

## Coding Conventions & Guidelines

All development in `floriajs` strictly follows the Floria coding guidelines:
- **`project.xml` is the only project descriptor**: `pasbuild.json` does not exist.
- **Mandatory empty parentheses `()`**: Every procedure, function, constructor, destructor, and call site with zero parameters must include `()`.
- **Dotted namespaces**: All units use dotted Pascal naming (`floria.js.*`).
- **Identifier casing**: Types prefixed with `T`, private fields with `F`, arguments with `A`, constants in `ALL_CAPS_WITH_UNDERSCORES`.
- **Display Server**: Strictly native X11/XCB desktop integration (No Wayland).

See [GEMINI.md](GEMINI.md) and [.agents/rules/floria_development.md](.agents/rules/floria_development.md) for full project rules.
