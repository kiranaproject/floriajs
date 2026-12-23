---
name: floriajs-builder
description: Compiles, tests, and verifies Floria JS (floriajs) library using Pasbuild with the Blaise compiler.
version: 1.0.0
triggers:
  - build floriajs
  - compile floriajs
  - test floriajs
---

# Floria JS (floriajs) Build & Test Skill

Orchestrates the build pipeline for Floria JS (`floriajs`) using Pasbuild and the Blaise compiler with dotted unit names, runs automated test suites, and verifies JavaScript engine integrations.

## Prerequisites
- Blaise Compiler (`blaise` >= 0.16.0)
- Pasbuild (`pasbuild` >= 1.9.0)
- Standard build tools (`bash`, `make`)

## Build & Test Workflow

1. **Compile**:
   ```bash
   ./build.sh compile
   # or
   pasbuild compile -c blaise
   ```
2. **Run Tests**:
   ```bash
   ./build.sh test
   # or
   pasbuild test -c blaise
   ```
3. **Compile Examples**:
   ```bash
   ./build.sh examples
   ```
4. **Install to Local PasBuild Repository**:
   ```bash
   ./build.sh install
   ```
5. **Clean Artifacts**:
   ```bash
   ./build.sh clean
   ```

## Key Invariants
- **`project.xml` is the only project descriptor**: Never create or reference `pasbuild.json`.
- **Blaise-only builds**: Always use `./build.sh` or `pasbuild ... -c blaise`. Free Pascal (`fpc`) is not used.
- **Mandatory empty parentheses `()`**: Every parameterless procedure, function, constructor, destructor, and call site must have `()`.
- **Dotted namespaces**: All units must follow dotted hierarchy (`floria.js.types`, `floria.js.core`, `floriajs`).
- **Dependencies**: Zero external PasBuild dependencies (`florialib` and `fpgui-framework` are not used).
- **Strictly native X11/XCB**: Never introduce non-X11 Linux display server dependencies or documentation.
