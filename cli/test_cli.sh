#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="${ROOT}/cli/target/floriajs"

if [[ ! -x "${CLI}" ]]; then
  echo "CLI binary not found at ${CLI}; run ./build.sh cli first" >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

assert_eq() {
  local label="$1"
  local actual="$2"
  local expected="$3"
  if [[ "${actual}" != "${expected}" ]]; then
    echo "FAIL [${label}]: expected '${expected}', got '${actual}'" >&2
    exit 1
  fi
}

# 1. --version and --help
ver="$("${CLI}" --version)"
if [[ "${ver}" != floriajs\ * ]]; then
  echo "FAIL [--version]: unexpected output '${ver}'" >&2
  exit 1
fi
"${CLI}" --help | grep -q "Usage: floriajs"

# 2. Inline eval (-e / --eval)
out="$("${CLI}" -e 'console.log(1 + 2)')"
assert_eq "eval" "${out}" "3"

# 3. --strict catches undeclared assignment
if "${CLI}" --strict -e 'undeclaredVar = 1' >/dev/null 2>"${TMP}/strict.err"; then
  echo "FAIL [--strict]: expected non-zero exit code" >&2
  exit 1
fi
grep -q "ReferenceError" "${TMP}/strict.err"

# 4. --disasm prints bytecode and does not execute side effects
dis="$("${CLI}" --disasm -e '1 + 2')"
echo "${dis}" | grep -q "RETURN"

# 5. File execution and stdin (-)
printf 'console.log("from-file", 6 * 7);\n' > "${TMP}/script.js"
out="$("${CLI}" "${TMP}/script.js")"
assert_eq "file" "${out}" "from-file 42"

out="$(printf 'console.log("from-stdin");\n' | "${CLI}" -)"
assert_eq "stdin" "${out}" "from-stdin"

# 6. Relative .mjs ES module + JSON import
cat > "${TMP}/data.json" <<'EOF'
{ "multiplier": 3 }
EOF
cat > "${TMP}/helper.mjs" <<'EOF'
import data from './data.json';
export function scale(n) { return n * data.multiplier; }
EOF
cat > "${TMP}/main.mjs" <<'EOF'
import { scale } from './helper.mjs';
console.log(scale(14));
EOF
out="$("${CLI}" "${TMP}/main.mjs")"
assert_eq "mjs+json" "${out}" "42"

# 7. Promise microtasks and setTimeout event loop draining
out="$("${CLI}" -e '
  const log = [];
  Promise.resolve().then(() => log.push("microtask"));
  setTimeout(() => {
    log.push("timer");
    console.log(log.join(","));
  }, 5);
  log.push("sync");
')"
assert_eq "async-drain" "${out}" "sync,microtask,timer"

# 8. Syntax error and runtime throw exit non-zero and write stderr
if "${CLI}" -e 'function (' >/dev/null 2>"${TMP}/syntax.err"; then
  echo "FAIL [syntax-error]: expected non-zero exit" >&2
  exit 1
fi
grep -q "SyntaxError" "${TMP}/syntax.err"

if "${CLI}" -e 'throw new TypeError("cli-boom");' >/dev/null 2>"${TMP}/throw.err"; then
  echo "FAIL [runtime-throw]: expected non-zero exit" >&2
  exit 1
fi
grep -q "TypeError: cli-boom" "${TMP}/throw.err"

# 9. Interactive REPL session (.help, persistence, .clear, .exit)
repl_out="$(printf 'let x = 20;\nx + 22\n.clear\ntypeof x\n.help\n.exit\n' | "${CLI}")"
echo "${repl_out}" | grep -q "42"
echo "${repl_out}" | grep -q "Context cleared."
echo "${repl_out}" | grep -q "undefined"
echo "${repl_out}" | grep -q ".clear"

echo "All floriajs CLI checks passed."
