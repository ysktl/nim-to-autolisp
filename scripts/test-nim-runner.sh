#!/bin/sh
# Check test discovery, compiler arguments and failure propagation without Nim.
set -eu
repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT HUP INT TERM
mkdir -p "$fixture/project with spaces/scripts" "$fixture/project with spaces/tests" "$fixture/tools"
project="$fixture/project with spaces"
cp "$repo/scripts/test-nim.sh" "$project/scripts/"
for name in talpha tbeta tgamma; do
  : > "$project/tests/$name.nim"
done
: > "$project/tests/ignored.txt"
cat > "$fixture/tools/nim" <<'NIM'
#!/bin/sh
set -eu
printf '<%s>' "$@" >> "$CALLS"
printf '\n' >> "$CALLS"
for arg in "$@"; do
  if [ -n "${FAIL_SOURCE:-}" ] && [ "$arg" = "$FAIL_SOURCE" ]; then
    exit 7
  fi
done
NIM
chmod +x "$fixture/tools/nim"
export PATH="$fixture/tools:$PATH" CALLS="$fixture/calls"
unset FAIL_SOURCE

# Work from outside the checkout, including a path with spaces.
cd "$fixture"
"$project/scripts/test-nim.sh" -d:release
[ -d "$project/bin/tests" ]
[ "$(wc -l < "$CALLS")" -eq 3 ]
for name in talpha tbeta tgamma; do
  grep -Fx "<c><-r><--hints:off><--warnings:on><--path:src><--out:bin/tests/$name><-d:release><tests/$name.nim>" "$CALLS"
done

# A compiler/test failure must be returned, and later tests must not run.
: > "$CALLS"
export FAIL_SOURCE=tests/tbeta.nim
status=0
"$project/scripts/test-nim.sh" || status=$?
[ "$status" -eq 7 ]
[ "$(wc -l < "$CALLS")" -eq 2 ]
! grep -F 'tests/tgamma.nim' "$CALLS"

# Missing test files must fail rather than silently pass.
rm "$project"/tests/*.nim
: > "$CALLS"
status=0
"$project/scripts/test-nim.sh" || status=$?
[ "$status" -eq 1 ]
[ ! -s "$CALLS" ]
echo 'Nim test runner contracts passed'
