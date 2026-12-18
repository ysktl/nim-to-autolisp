#!/usr/bin/env bash
# Asks Claude Code, headless, to draw every eval task through the MCP server,
# grades each result, and records the pass rate.
#
#   scripts/run-evals.sh [MODEL] [TASK...]      e.g. scripts/run-evals.sh sonnet 01-base-plate
#
# A task passes when its spec grades 100% and the agent needed at most three
# failed validations to get there (the roadmap's "3 回以内の修正").
# Needs: the `claude` CLI on the host, and bin/autolispc (./dev build).
# Writes evals/runs/<stamp>/<task>/{transcript.jsonl,spec.json,grade.json}
# (gitignored) and evals/results/<stamp>-<model>.jsonl (commit it).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODEL="${1:-sonnet}"
[[ $# -gt 0 ]] && shift
TASKS=("$@")
if [[ ${#TASKS[@]} -eq 0 ]]; then
  for d in "$REPO"/evals/tasks/*/; do TASKS+=("$(basename "$d")"); done
fi
MAX_CORRECTIONS=3

CLI="$REPO/bin/autolispc"
[[ -x "$CLI" ]] || { echo "run ./dev build first: $CLI is missing" >&2; exit 2; }
command -v claude >/dev/null || { echo "the claude CLI is not on PATH" >&2; exit 2; }

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
RUNS="$REPO/evals/runs/$STAMP"
RESULTS="$REPO/evals/results/$STAMP-$MODEL.jsonl"
mkdir -p "$RUNS" "$REPO/evals/results"

MCP_CONFIG="$RUNS/mcp.json"
printf '{"mcpServers": {"autolisp": {"command": "%s", "args": ["mcp"]}}}\n' "$CLI" > "$MCP_CONFIG"
TOOLS="mcp__autolisp__describe_schema,mcp__autolisp__list_parts,mcp__autolisp__validate_spec,mcp__autolisp__preview_svg,mcp__autolisp__build_lsp,Write"

passed=0
for task in "${TASKS[@]}"; do
  dir="$REPO/evals/tasks/$task"
  out="$RUNS/$task"
  mkdir -p "$out"
  prompt="$(cat "$dir/prompt.md")

この図面を、MCP サーバー autolisp のツールを使って JSON の図面仕様として書いてください。
validate_spec が ok を返すまで直し、最後に仕様 JSON をこのディレクトリの spec.json に Write で保存してください。"
  echo "=== $task"
  (cd "$out" && claude -p "$prompt" --model "$MODEL" \
      --mcp-config "$MCP_CONFIG" --strict-mcp-config \
      --allowedTools "$TOOLS" \
      --output-format stream-json --verbose > transcript.jsonl 2> stderr.log) || true

  # A failed validation is a tool result whose report says "ok": false.
  corrections=$(grep -c '\\"ok\\": false' "$out/transcript.jsonl" || true)
  if [[ -f "$out/spec.json" ]]; then
    "$CLI" grade "$dir/checks.json" "$out/spec.json" > "$out/grade.json" || true
  else
    echo '{"valid": false, "passed": false, "score": "no spec.json"}' > "$out/grade.json"
  fi
  # The first "passed" is the task's; the later ones are each check's.
  graded=$(grep -m1 '"passed"' "$out/grade.json" | grep -q 'true' && echo true || echo false)
  score=$(sed -n 's/.*"score": "\([^"]*\)".*/\1/p' "$out/grade.json" | head -1)
  ok=false
  if [[ "$graded" == true && "$corrections" -le $MAX_CORRECTIONS ]]; then ok=true; passed=$((passed + 1)); fi
  printf '{"task": "%s", "model": "%s", "passed": %s, "graded": %s, "score": "%s", "corrections": %s}\n' \
    "$task" "$MODEL" "$ok" "$graded" "$score" "$corrections" | tee -a "$RESULTS"
done

total=${#TASKS[@]}
printf '{"summary": true, "model": "%s", "passed": %d, "total": %d}\n' "$MODEL" "$passed" "$total" | tee -a "$RESULTS"
echo "pass rate: $passed/$total  ($RESULTS)"
