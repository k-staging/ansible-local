#!/bin/bash
# ansible/ 配下の YAML を編集したら、playbook の構文チェックを実行する
#
# 使い方（.claude/settings.json の PostToolUse(Edit|Write) フックから呼ぶ）:
#   bash scripts/ansible-syntax-check.sh  # 標準入力でフックの JSON を受け取る
#
# 構文エラーがあれば終了コード 2 でエラー内容を Claude に返す
# ansible-playbook が見つからない場合は何もしない
set -euo pipefail

file_path="$(jq -r '.tool_input.file_path // empty')"

if [[ ! "$file_path" =~ \.ya?ml$ ]] || [[ ! -f "$file_path" ]]; then
    exit 0
fi

# worktree で編集した場合もそのファイルのある checkout を検査するため、編集したファイルからリポジトリのルートを求める
repo_dir="$(git -C "$(dirname "$file_path")" rev-parse --show-toplevel 2>/dev/null)" || exit 0
if [[ "$file_path" != "${repo_dir}/ansible/"* ]] || [[ ! -f "${repo_dir}/ansible/site.yml" ]]; then
    exit 0
fi

ansible_playbook="$(command -v ansible-playbook || echo "${HOME}/.local/bin/ansible-playbook")"
if [[ ! -x "$ansible_playbook" ]]; then
    exit 0
fi

# sandbox 内では ~/.ansible/tmp に書き込めないため、一時ディレクトリを使う
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

if ! output="$(cd "${repo_dir}/ansible" && ANSIBLE_LOCAL_TEMP="$tmp_dir" "$ansible_playbook" site.yml -i inventory --syntax-check 2>&1)"; then
    echo "ERROR: ansible-playbook --syntax-check が失敗しました（${file_path}）" >&2
    echo "$output" >&2
    exit 2
fi
