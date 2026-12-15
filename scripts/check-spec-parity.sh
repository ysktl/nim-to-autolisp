#!/usr/bin/env sh
# Builds every examples/*.json spec with autolispc into out/<name>.spec.lsp
# and its preview out/<name>.svg.
# When examples/<name>.nim also exists, its out/<name>.lsp must be
# byte-identical: the JSON entry point and the Nim API produce the same file.
# Run after the Nim examples, inside the toolchain (./dev examples, CI).
set -eu
mkdir -p out bin
nim c --hints:off --warnings:on --path:src --out:bin/autolispc src/autolispc.nim
status=0
for spec in examples/*.json; do
  n=$(basename "$spec" .json)
  ./bin/autolispc build "$spec" -o "out/$n.spec.lsp" >/dev/null
  ./bin/autolispc preview "$spec" -o "out/$n.svg" >/dev/null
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
