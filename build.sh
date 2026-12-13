#!/usr/bin/env bash
set -euo pipefail

# Build script for floriajs supporting compile, test, examples, and clean with Blaise

BLAISE="${BLAISE:-blaise}"
if ! command -v "${BLAISE}" >/dev/null 2>&1 && [ -x "${HOME}/.local/bin/blaise" ]; then
  BLAISE="${HOME}/.local/bin/blaise"
fi

TARGET="${1:-compile}"

case "${TARGET}" in
  compile|blaise)
    echo "==> Compiling floriajs with Blaise..."
    shift 1 || true
    pasbuild compile --compiler "${BLAISE}" "$@"
    ;;
  test)
    echo "==> Building and running floriajs tests with Blaise..."
    shift 1 || true
    pasbuild test --compiler "${BLAISE}" "$@"
    ;;
  install)
    echo "==> Installing floriajs to local Pasbuild repository..."
    shift 1 || true
    pasbuild install --compiler "${BLAISE}" "$@"
    ;;
  examples)
    echo "==> Building floriajs examples..."
    shift 1 || true
    ./examples/build_examples.sh "$@"
    ;;
  clean)
    pasbuild clean
    rm -f examples/hello_floriajs examples/parse_ftml_demo examples/reactive_ftml_demo
    ;;
  *)
    echo "Usage: $0 [compile|blaise|test|install|examples|clean]"
    exit 1
    ;;
esac
