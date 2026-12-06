#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$1"
SITE_DIR="$2"
STATE_DIR="$3"

mkdir -p "$STATE_DIR" "${SITE_DIR}/docs/target-app"

LAST_COMMIT=""
CHANGED_FILES=""
if [[ -f "${STATE_DIR}/last-commit.txt" ]]; then
  LAST_COMMIT="$(cat "${STATE_DIR}/last-commit.txt")"
  CHANGED_FILES="$(git -C "$REPO_DIR" diff --name-only "$LAST_COMMIT" HEAD || true)"
fi

FILE_TREE="$(git -C "$REPO_DIR" ls-files | head -n 500)"

PROMPT=$(cat <<EOF
あなたは技術ドキュメント設計者です。対象リポジトリを解析し、Rspress 用のドキュメント構成計画を JSON のみで出力してください。
前置きや \`\`\`json 以外の余計な文章は出力しないでください。

## 出力 JSON スキーマ
{
  "pages": [
    {
      "id": "overview",
      "output_path": "docs/target-app/overview.mdx",
      "title": "アーキテクチャ概要",
      "description": "システム全体の構成と責務分担",
      "source_paths": ["README.md", "src/"],
      "needs_mermaid": true
    }
  ],
  "meta_updates": [
    {
      "path": "docs/target-app/_meta.json",
      "content": {
        "overview": "アーキテクチャ概要"
      }
    }
  ]
}

## 制約
- output_path は必ず "docs/target-app/" で始め、拡張子は ".mdx" にすること。
- 既存に plan.json がある場合は、既存ページの id / output_path を極力維持し、新規追加や削除・名称変更があった箇所だけ更新すること。
- source_paths にはそのページを執筆するために読むべきファイルやディレクトリの相対パスを入れること。

## リポジトリファイル一覧（抜粋）
${FILE_TREE}

## 前回記録コミット
${LAST_COMMIT:-なし（初回生成）}

## 前回からの変更ファイル一覧
${CHANGED_FILES:-なし}
EOF
)

if [[ -f "${STATE_DIR}/plan.json" ]]; then
  EXISTING_PLAN="$(cat "${STATE_DIR}/plan.json")"
  PROMPT="${PROMPT}"$'\n\n'"## 既存の plan.json"$'\n'"${EXISTING_PLAN}"
fi

RAW_OUT="$(agy -p "$PROMPT")"
CLEAN_JSON="$(printf '%s\n' "$RAW_OUT" | sed -n '/^{/,/^}/p')"

# JSON妥当性検証
printf '%s\n' "$CLEAN_JSON" | jq empty
printf '%s\n' "$CLEAN_JSON" > "${STATE_DIR}/plan.json"

# _meta.json を反映
jq -c '.meta_updates[]?' "${STATE_DIR}/plan.json" | while IFS= read -r item; do
  META_REL="$(printf '%s' "$item" | jq -r '.path')"
  META_BODY="$(printf '%s' "$item" | jq '.content')"
  mkdir -p "$(dirname "${SITE_DIR}/${META_REL}")"
  printf '%s\n' "$META_BODY" > "${SITE_DIR}/${META_REL}"
done
