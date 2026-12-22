#!/usr/bin/env sh
# Builds every examples/*.json spec with autolispc into out/<name>.spec.lsp
# and its preview out/<name>.svg.
# When examples/<name>.nim also exists, its out/<name>.lsp must be
# byte-identical: the JSON entry point and the Nim API produce the same file.
# The .lsp must match examples/golden/<name>.lsp, so any change to what the
# tool emits for a spec shows up in review and gets a CHANGELOG line
# (docs/design/0006-compatibility.md). When docs/gallery/<name>.svg exists,
# the new preview must match it too, so the README pictures never drift.
# Run after the Nim examples, inside the toolchain (./dev examples, CI).
set -eu
mkdir -p out bin
nim c --hints:off --warnings:on --path:src --out:bin/autolispc src/autolispc.nim
status=0
for spec in examples/*.json; do
  n=$(basename "$spec" .json)
  ./bin/autolispc build "$spec" -o "out/$n.spec.lsp" >/dev/null
  ./bin/autolispc preview "$spec" -o "out/$n.svg" >/dev/null
  if ! cmp -s "out/$n.spec.lsp" "examples/golden/$n.lsp"; then
    echo "=== $n.json: .lsp DIFFERS from examples/golden/$n.lsp (if intended: copy out/$n.spec.lsp there, add a CHANGELOG line)" >&2
    diff "examples/golden/$n.lsp" "out/$n.spec.lsp" >&2 || true
    status=1
  fi
  if [ -f "docs/gallery/$n.svg" ] && ! cmp -s "out/$n.svg" "docs/gallery/$n.svg"; then
    echo "=== $n.json: preview DIFFERS from docs/gallery/$n.svg (copy out/$n.svg there)" >&2
    status=1
  fi
  if [ -f "examples/$n.nim" ]; then
    if cmp -s "out/$n.lsp" "out/$n.spec.lsp"; then
      echo "=== $n.json: identical to $n.nim"
    else
      echo "=== $n.json: DIFFERS from $n.nim" >&2
      diff "out/$n.lsp" "out/$n.spec.lsp" >&2 || true
      status=1
    fi
  else
    echo "=== $n.json: built"
  fi
done
exit $status
