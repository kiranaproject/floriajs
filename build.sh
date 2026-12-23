#!/usr/bin/env bash
set -euo pipefail

# Build script for floriajs supporting compile, test, examples, install, and clean with Blaise

if [ -n "${BLAISE:-}" ] && command -v "${BLAISE}" >/dev/null 2>&1; then
  BLAISE="$(command -v "${BLAISE}")"
elif command -v blaise >/dev/null 2>&1; then
  BLAISE="$(command -v blaise)"
elif [ -x "${HOME}/.local/bin/blaise" ]; then
  BLAISE="${HOME}/.local/bin/blaise"
else
  echo "Error: Blaise compiler binary not found in PATH or ~/.local/bin/blaise" >&2
  exit 1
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
  cli)
    echo "==> Installing floriajs and building floriajs CLI with Blaise..."
    shift 1 || true
    pasbuild install --compiler "${BLAISE}" >/dev/null
    (cd cli && pasbuild compile --compiler "${BLAISE}" "$@")
    ;;
  examples)
    echo "==> Building floriajs examples..."
    shift 1 || true
    ./examples/build_examples.sh "$@"
    ;;
  clean)
    pasbuild clean
    rm -f examples/hello_floriajs
    rm -rf cli/target
    ;;
  *)
    echo "Usage: $0 [compile|blaise|test|install|cli|examples|clean]"
    exit 1
    ;;
esac
