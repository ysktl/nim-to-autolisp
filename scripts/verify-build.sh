#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$1"
SITE_DIR="$2"
MAX_RETRIES="${3:-3}"

LOG_FILE="$(mktemp)"
trap 'rm -f "$LOG_FILE"' EXIT

for attempt in $(seq 1 "$MAX_RETRIES"); do
  echo "[BUILD] Rspress ビルド検証（試行 ${attempt}/${MAX_RETRIES}）..."
  if (cd "$SITE_DIR" && npm run build) >"$LOG_FILE" 2>&1; then
    echo "[OK] Rspress ビルドに成功しました。"
    exit 0
  fi

  echo "[WARN] ビルドエラーを検出しました。自動修復を実行します..."
  ERROR_LOG="$(tail -n 120 "$LOG_FILE")"

  REPAIR_PROMPT=$(cat <<EOF
Rspress のビルド（rspress build）が以下のエラーで失敗しました。
エラーメッセージと該当する ${SITE_DIR}/docs/ 配下の MDX / _meta.json ファイルを特定し、直接ファイルを修正してください。

## 制約
- ビルドエラーの原因箇所（MDX 構文、閉じタグ、特殊記号、存在しないリンク、_meta.json のキー不整合など）のみを最小限かつ正確に修正すること。
- 必要に応じて ${REPO_DIR} の実コードと突き合わせて事実誤認も正すこと。

## ビルドエラーログ（末尾抜粋）
${ERROR_LOG}
EOF
)

  agy -p "$REPAIR_PROMPT"
done

echo "[FAIL] ${MAX_RETRIES} 回の修復試行後もビルドが通りませんでした。ログを確認してください:" >&2
cat "$LOG_FILE" >&2
exit 1
