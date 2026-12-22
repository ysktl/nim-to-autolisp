#!/usr/bin/env sh
# Cross-compiles autolispc.exe for 64-bit Windows with mingw-w64 and packs the
# release zip: dist/autolispc-<version>-windows-x64.zip and its .sha256.
# The exe is linked statically, so it needs only Windows' own DLLs.
# Needs the Nim toolchain plus the mingw-w64 and zip packages (CI installs
# them; locally use ./dev windows).
set -eu
version=$(sed -n 's/^version *= *"\(.*\)"/\1/p' autolisp.nimble)
name="autolispc-$version-windows-x64"
stage="dist/$name"
rm -rf "$stage" "dist/$name.zip"
mkdir -p "$stage/docs/agents"
nim c --hints:off -d:release -d:mingw --cpu:amd64 --passL:-static \
  --out:"$stage/autolispc.exe" src/autolispc.nim
cp README.md README_JP.md LICENSE CHANGELOG.md "$stage/"
cp -r examples schema "$stage/"
rm -rf "$stage/examples/golden" "$stage"/examples/*.nim
cp docs/agents/*.md "$stage/docs/agents/"
cp docs/mcp.md docs/windows.md "$stage/docs/"
(cd dist && zip -qr "$name.zip" "$name" && sha256sum "$name.zip" > "$name.zip.sha256")
echo "dist/$name.zip"
