#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

BLAISE="${BLAISE:-blaise}"
if ! command -v "${BLAISE}" >/dev/null 2>&1 && [ -x "${HOME}/.local/bin/blaise" ]; then
  BLAISE="${HOME}/.local/bin/blaise"
fi

mkdir -p ../target/units

echo "Building floriajs examples..."
for ex in hello_floriajs parse_ftml_demo reactive_ftml_demo; do
    echo "  Compiling ${ex}.pas..."
    "${BLAISE}" --unit-cache ../target/units --unit-path ../src/main/pascal --source "${ex}.pas" --output "${ex}"
done
echo "All examples built successfully."
