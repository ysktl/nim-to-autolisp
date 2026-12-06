#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$1"
SITE_DIR="$2"
STATE_DIR="$3"
PLAN_FILE="${STATE_DIR}/plan.json"

if [[ ! -f "$PLAN_FILE" ]]; then
  echo "plan.json が見つかりません: $PLAN_FILE" >&2
  exit 1
fi

IS_INCREMENTAL=0
CHANGED_LIST=()
if [[ -f "${STATE_DIR}/last-commit.txt" ]]; then
  LAST_COMMIT="$(cat "${STATE_DIR}/last-commit.txt")"
  HEAD_COMMIT="$(git -C "$REPO_DIR" rev-parse HEAD)"
  if [[ "$LAST_COMMIT" != "$HEAD_COMMIT" ]]; then
    IS_INCREMENTAL=1
    mapfile -t CHANGED_LIST < <(git -C "$REPO_DIR" diff --name-only "$LAST_COMMIT" HEAD)
  else
    echo "リポジトリに変更がないため、ページ再生成をスキップします。"
    exit 0
  fi
fi

should_generate_page() {
  local out_file="${SITE_DIR}/$1"
  local sources_json="$2"

  # 出力ファイルが未作成なら必ず生成
  if [[ ! -f "$out_file" ]]; then
    return 0
  fi

  # 初回（ベースライン未作成）なら全生成
  if [[ "$IS_INCREMENTAL" -eq 0 ]]; then
    return 0
  fi

  # 変更ファイルが1件もなければスキップ
  if [[ "${#CHANGED_LIST[@]}" -eq 0 ]]; then
    return 1
  fi

  local src_path changed
  while IFS= read -r src_path; do
    [[ -z "$src_path" ]] && continue
    for changed in "${CHANGED_LIST[@]}"; do
      # ディレクトリ指定（例: "src/"）またはファイル一致で判定
      if [[ "$changed" == "$src_path" || "$changed" == "${src_path%/}/"* ]]; then
        return 0
      fi
    done
  done < <(printf '%s\n' "$sources_json" | jq -r '.[]?')

  return 1
}

jq -c '.pages[]' "$PLAN_FILE" | while IFS= read -r page; do
  PAGE_ID="$(printf '%s' "$page" | jq -r '.id')"
  OUT_REL="$(printf '%s' "$page" | jq -r '.output_path')"
  TITLE="$(printf '%s' "$page" | jq -r '.title')"
  DESC="$(printf '%s' "$page" | jq -r '.description')"
  SOURCES_JSON="$(printf '%s' "$page" | jq -c '.source_paths')"
  NEEDS_MERMAID="$(printf '%s' "$page" | jq -r '.needs_mermaid')"

  if ! should_generate_page "$OUT_REL" "$SOURCES_JSON"; then
    echo "[SKIP] ${OUT_REL}（関連ソースに変更なし）"
    continue
  fi

  echo "[GEN ] ${OUT_REL}（${TITLE}）"
  mkdir -p "$(dirname "${SITE_DIR}/${OUT_REL}")"

  SOURCE_PATHS_TEXT="$(printf '%s\n' "$SOURCES_JSON" | jq -r '.[]' | sed "s|^|${REPO_DIR}/|")"

  PROMPT=$(cat <<EOF
あなたは技術ドキュメント執筆者です。対象リポジトリのソースコードを読み込み、Rspress 用の MDX ドキュメントを 1 ファイル分作成してください。
出力は MDX 本文のみとし、冒頭や末尾に解説文を付けないでください。

## ページ仕様
- タイトル: ${TITLE}
- 概要: ${DESC}
- 出力先: ${OUT_REL}
- Mermaid 図の要否: ${NEEDS_MERMAID}

## 参照すべきリポジトリ内パス
${SOURCE_PATHS_TEXT}

## MDX / Rspress 構文ルール（厳守）
1. JSX の波括弧 \`{\` \`}\` や比較演算子 \`<\` \`>\` を散文中で生文字のまま書かないこと（コードブロック内か、必要に応じてエスケープ・言い換えを行うこと）。
2. HTML タグを書く場合は必ず正しく閉じること。
3. Mermaid 図を書く場合は \`\`\`mermaid ... \`\`\` ブロックを使い、ノードラベルに裸の丸括弧 \`()\` や二重引用符 \`"\` を入れないこと（例: A[API サーバ] --> B[DB]）。
4. ページ末尾に「参照ソース」セクションを設け、確認したリポジトリ内の相対ファイルパスを箇条書きで記載すること。
EOF
)

  MDX_OUT="$(agy -p "$PROMPT")"
  # 先頭・末尾にフェンスが付いた場合のみ剥がす
  printf '%s\n' "$MDX_OUT" \
    | awk 'NR==1 && /^```(mdx|md)?$/ {next} {lines[NR]=$0} END {for(i=1;i<=NR;i++) if(!(i==NR && lines[i]=="```")) print lines[i]}' \
    > "${SITE_DIR}/${OUT_REL}"
done
