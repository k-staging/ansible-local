#!/bin/bash
# PreToolUse(Bash) hook: CLAUDE.md で禁止している書き方のコマンドを止める
#
# - cd <dir> && git push … → git -C <dir> push を使う
# - gh pr create/edit --body-file に、リポジトリ名を含まないファイルを指定する
#   （/tmp/pr_description.md のような共通名だと、別リポジトリの古い内容が混ざる）
#
# 止める場合は終了コード 2 で理由を Claude に返す
set -euo pipefail

command -v jq >/dev/null 2>&1 || exit 0

input="$(cat)"
command="$(jq -r '.tool_input.command // empty' <<<"$input")"
cwd="$(jq -r '.cwd // empty' <<<"$input")"

# 同じコマンド内（; & | 改行 で区切られるまで）だけを見る
sep='[^;&|'$'\n'']'

# cd の引数は区切り文字までに限る（引用符の中の「cd」や、git -C を使った push では止めない）
cd_push_re='(^|[;&|(]|[[:space:]])cd[[:space:]]'"$sep"'*(&&|;|'$'\n'')(.*(&&|;|'$'\n''))?[[:space:]]*git[[:space:]]+push([[:space:];)]|$)'
if [[ "$command" =~ $cd_push_re ]]; then
    echo "ERROR: cd と git push をつなげて実行しないでください。git -C <repo_path> push の形式で実行してください。" >&2
    exit 2
fi

body_file_re='gh[[:space:]]+pr[[:space:]]+(create|edit)[[:space:]]'"$sep"'*(--body-file[[:space:]=]+|-F[[:space:]]+)("[^"]+"|'"'"'[^'"'"']+'"'"'|[^[:space:];&|]+)'
if [[ "$command" =~ $body_file_re ]]; then
    body_file="${BASH_REMATCH[3]}"
    body_file="${body_file#[\"\']}"
    body_file="${body_file%[\"\']}"
    if [[ "$body_file" == "-" ]]; then
        exit 0
    fi

    # worktree でも本体の checkout 名を使うため、共通の .git ディレクトリからリポジトリ名を求める
    git_common_dir="$(git -C "${cwd:-.}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || exit 0
    repo_name="$(basename "$(dirname "$git_common_dir")")"

    if [[ "$(basename "$body_file")" != *"$repo_name"* ]]; then
        echo "ERROR: PR ディスクリプションのファイル名にリポジトリ名（${repo_name}）が含まれていません（${body_file}）。" >&2
        echo "別リポジトリの古い内容が混ざらないよう、/tmp/pr_description_<リポジトリ名>_<ブランチ名>.md に書き出してから指定してください。" >&2
        exit 2
    fi
fi
