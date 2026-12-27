#!/bin/sh
# The suite uses only Nim's standard library: do not resolve Nimble packages.
# Shared by ./dev test and CI so a fresh checkout can run without a registry.
set -eu
cd "$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
mkdir -p bin/tests

for source in tests/t*.nim; do
  if [ ! -f "$source" ]; then
    echo 'No Nim test sources found in tests/t*.nim' >&2
    exit 1
  fi
  name=$(basename "$source" .nim)
  echo "=== $name"
  nim c -r --hints:off --warnings:on --path:src --out:"bin/tests/$name" "$@" "$source"
done
