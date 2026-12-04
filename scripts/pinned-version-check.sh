#!/bin/bash
# versions.yml を編集したら、「固定」とコメントしたバージョンが変わっていないかを確認する
#
# 使い方（.claude/settings.json の PostToolUse(Edit|Write) フックから呼ぶ）:
#   bash scripts/pinned-version-check.sh  # 標準入力でフックの JSON を受け取る
#
# 「固定」のコメントは、同じ行か、直前に続くコメント行に書く（versions.yml の冒頭の説明を参照）
# origin/main と比べて固定した行が変わっていたら、終了コード 2 で Claude に警告を返す
set -euo pipefail

file_path="$(jq -r '.tool_input.file_path // empty')"
rel_path="ansible/group_vars/all/versions.yml"

if [[ "$file_path" != *"/${rel_path}" ]] || [[ ! -f "$file_path" ]]; then
    exit 0
fi

# worktree で編集した場合もそのファイルのある checkout を見る
repo_dir="$(git -C "$(dirname "$file_path")" rev-parse --show-toplevel 2>/dev/null)" || exit 0
base="$(git -C "$repo_dir" show "origin/main:${rel_path}" 2>/dev/null)" || exit 0

# 固定した行（コメント行でなく、同じ行か直前に続くコメント行に「固定」があるもの）を取り出す
pinned_lines="$(awk '
    /^[[:space:]]*#/ { if ($0 ~ /固定/) pinned = 1; next }
    /^[[:space:]]*$/ { pinned = 0; next }
    { if (pinned || $0 ~ /固定/) print; pinned = 0 }
' <<<"$base")"

changed=""
while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    if ! grep -qxF -- "$line" "$file_path"; then
        changed+="  ${line}"$'\n'
    fi
done <<<"$pinned_lines"

if [[ -n "$changed" ]]; then
    echo "WARNING: 「固定」とコメントしたバージョンが変わっています（${file_path}）。" >&2
    printf '%s' "$changed" >&2
    echo "固定したバージョンは、ユーザーの指示がない限り変更しないでください。ユーザーの指示による変更であれば、そのままでかまいません。" >&2
    exit 2
fi
