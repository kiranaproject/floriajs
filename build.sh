#!/usr/bin/env bash
set -euo pipefail

# Build script for floriajs supporting compile, test, examples, and clean with Blaise

BLAISE="${BLAISE:-blaise}"
if ! command -v "${BLAISE}" >/dev/null 2>&1 && [ -x "${HOME}/.local/bin/blaise" ]; then
  BLAISE="${HOME}/.local/bin/blaise"
fi

TARGET="${1:-compile}"

case "${TARGET}" in
  compile)
    echo "==> Checking floriajs library with Blaise..."
    shift 1 || true
    "${BLAISE}" --check --unit-path src/main/pascal --source src/main/pascal/floriajs.pas "$@"
    ;;
  test)
    echo "==> Building and running floriajs tests with Blaise..."
    shift 1 || true
    mkdir -p target/units
    "${BLAISE}" --unit-cache target/units --unit-path src/main/pascal --source src/test/pascal/TestRunner.pas --output target/TestRunner
    ./target/TestRunner "$@"
    ;;
  examples)
    echo "==> Building floriajs examples..."
    shift 1 || true
    ./examples/build_examples.sh "$@"
    ;;
  clean)
    rm -rf target
    rm -f examples/hello_floriajs examples/parse_ftml_demo examples/reactive_ftml_demo
    ;;
  *)
    echo "Usage: $0 [compile|test|examples|clean]"
    exit 1
    ;;
esac
