#!/bin/bash
# PostToolUse(Edit|Write) hook: シェルスクリプト（*.sh）を編集したら shellcheck を実行する
#
# warning 以上の指摘があれば終了コード 2 で内容を Claude に返す
# コマンドの shellcheck・jq が見つからない場合や、sh・bash 以外のスクリプト（shebang なしを含む）は何もしない
set -euo pipefail

command -v jq >/dev/null 2>&1 || exit 0
command -v shellcheck >/dev/null 2>&1 || exit 0

file_path="$(jq -r '.tool_input.file_path // empty')"

if [[ "$file_path" != *.sh ]] || [[ ! -f "$file_path" ]]; then
    exit 0
fi

shebang_re='^#!.*[/[:space:]](ba|da|k)?sh([[:space:]]|$)'
first_line="$(head -n 1 "$file_path")"
if [[ ! "$first_line" =~ $shebang_re ]]; then
    exit 0
fi

if ! output="$(shellcheck --severity=warning --external-sources "$file_path" 2>&1)"; then
    echo "ERROR: shellcheck の指摘があります（${file_path}）" >&2
    echo "今回の変更で増えた指摘だけを直してください（以前からある指摘は、依頼の範囲外なら直さない）。" >&2
    echo "$output" >&2
    exit 2
fi
