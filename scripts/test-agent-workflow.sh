#!/usr/bin/env bash
# Optional host-side Python tests; build Nim through ./dev unless CI built it.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"
command -v python3 >/dev/null || { echo 'Python 3.10+ is required for the optional agent runner' >&2; exit 2; }
if [[ "${1:-}" == --no-build && $# == 1 ]]; then
  : # CI supplies the freshly built bin/autolispc.
elif [[ $# == 0 ]]; then
  ./dev cli version
else
  echo 'usage: scripts/test-agent-workflow.sh [--no-build]' >&2
  exit 2
fi
[[ -x bin/autolispc ]] || { echo 'bin/autolispc is missing; run ./dev build' >&2; exit 2; }
export AUTOLISP_CLI="$REPO/bin/autolispc"
exec python3 -m unittest discover -s integrations/runner/tests -v
