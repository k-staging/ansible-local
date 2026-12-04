#!/bin/bash
# git push・gh pr create/edit の前に、公開すると困る情報が含まれていないかを機械的に検査する
#
# 使い方（.claude/settings.json の PreToolUse(Bash) フックから呼ぶ）:
#   bash scripts/public-safety-guard.sh  # 標準入力でフックの JSON を受け取る
#
# 検査対象: origin/main からの追加行・コミットメッセージ・PR ディスクリプション（--body-file / --body）
# 検査内容は public-safety-check スキルの「機械的な検査」と同じ。内容を読んで判断する検査はスキルで行う
# 見つかったら終了コード 2 で、検査項目と場所だけを Claude に返す（検出した値そのものは出さない）
set -euo pipefail

input="$(cat)"
command="$(jq -r '.tool_input.command // empty' <<<"$input")"
cwd="$(jq -r '.cwd // empty' <<<"$input")"
work_dir="${cwd:-.}"

# コマンドに書かれたパスの ~ と $HOME を展開し、相対パスは作業ディレクトリからのパスにする
expand_path() {
    local path="$1"
    path="${path/#\~/$HOME}"
    path="${path/#\$HOME/$HOME}"
    path="${path/#\$\{HOME\}/$HOME}"
    [[ "$path" = /* ]] || path="${work_dir}/${path}"
    echo "$path"
}

# 同じコマンド内（; & | 改行 で区切られるまで）だけを見る
sep='[^;&|'$'\n'']'
# コマンドの先頭にある git の、サブコマンドの位置だけを見る（git commit -m "... git push ..." では反応しない）
push_re='(^|[;&|('$'\n''])[[:space:]]*git([[:space:]]+(-[Cc][[:space:]]+("[^"]+"|'"'"'[^'"'"']+'"'"'|[^[:space:];&|]+)|--[a-z-]+(=[^[:space:]]*)?))*[[:space:]]+push([[:space:];)]|$)'
pr_re='(^|[;&|(]|[[:space:]])gh[[:space:]]+pr[[:space:]]+(create|edit)([[:space:]]|$)'

if [[ "$command" =~ $push_re ]]; then
    # git -C <dir> push のときは、そのディレクトリを検査する
    git_c_re='git[[:space:]]+-C[[:space:]]+("[^"]+"|'"'"'[^'"'"']+'"'"'|[^[:space:];&|]+)'"$sep"'*[[:space:]]push'
    if [[ "$command" =~ $git_c_re ]]; then
        target="${BASH_REMATCH[1]}"
        target="${target#[\"\']}"
        target="$(expand_path "${target%[\"\']}")"
        work_dir="$target"
    fi
elif ! [[ "$command" =~ $pr_re ]]; then
    exit 0
fi

# このリポジトリ以外（~/src の別リポジトリ等）への push は対象外
repo_dir="$(git -C "$work_dir" rev-parse --show-toplevel 2>/dev/null)" || exit 0
if [[ ! -f "${repo_dir}/scripts/public-safety-guard.sh" ]]; then
    exit 0
fi
if ! git -C "$repo_dir" rev-parse --verify --quiet origin/main >/dev/null; then
    exit 0
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

# 追加行を「ファイル:行番号<TAB>内容」の形で書き出す
git -C "$repo_dir" diff -U0 --no-color origin/main...HEAD | awk '
    /^\+\+\+ / { file = substr($0, 7); next }
    /^@@ / { split($3, a, ","); line = substr(a[1], 2) + 0; next }
    /^\+/ { printf "%s:%d\t%s\n", file, line, substr($0, 2); line++ }
' >"${tmp_dir}/added"

git -C "$repo_dir" log origin/main..HEAD --format=%B | awk '{ printf "コミットメッセージ:%d\t%s\n", NR, $0 }' >>"${tmp_dir}/added"

body_file_re='(--body-file[[:space:]=]+|-F[[:space:]]+)("[^"]+"|'"'"'[^'"'"']+'"'"'|[^[:space:];&|]+)'
if [[ "$command" =~ $pr_re ]]; then
    if [[ "$command" =~ $body_file_re ]]; then
        body_file="${BASH_REMATCH[2]}"
        body_file="${body_file#[\"\']}"
        body_file="$(expand_path "${body_file%[\"\']}")"
        if [[ -f "$body_file" ]]; then
            awk '{ printf "PR ディスクリプション:%d\t%s\n", NR, $0 }' "$body_file" >>"${tmp_dir}/added"
        fi
    fi
    # --body/--title をコマンドに直接書いた場合に備えて、コマンド全体もメールアドレスだけ検査する
    # （worktree の絶対パスなどで誤検知するため、パス・ユーザー名は検査しない）
    awk '{ printf "コマンド:%d\t%s\n", NR, $0 }' <<<"$command" >"${tmp_dir}/command"
fi
touch "${tmp_dir}/command"

found=""

# 検査対象のファイル, 検査項目名, grep のオプション, パターン, 除外パターン（なければ空）
check() {
    local file="$1" label="$2" opts="$3" pattern="$4" exclude="$5" hits
    hits="$(cut -f2- "$file" | grep -n "$opts" -e "$pattern" | cut -d: -f1 || true)"
    if [[ -n "$exclude" ]] && [[ -n "$hits" ]]; then
        hits="$(while read -r n; do
            sed -n "${n}p" "$file" | cut -f2- | grep "$opts" -o -e "$pattern" | grep -qvE "$exclude" && echo "$n"
        done <<<"$hits" || true)"
    fi
    if [[ -n "$hits" ]]; then
        found+="- ${label}: $(while read -r n; do sed -n "${n}p" "$file" | cut -f1; done <<<"$hits" | paste -sd, -)"$'\n'
    fi
}

email_re='[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
email_exclude='^(git@github\.com|[A-Za-z0-9._%+-]+@users\.noreply\.github\.com|noreply@anthropic\.com)$'
check "${tmp_dir}/added" "メールアドレス" -E "$email_re" "$email_exclude"
check "${tmp_dir}/command" "メールアドレス" -E "$email_re" "$email_exclude"
check "${tmp_dir}/added" "個人の絶対パス" -E '/(Users|home)/[A-Za-z0-9._-]+' '^/home/linuxbrew$'
if [[ -n "${USER:-}" ]]; then
    check "${tmp_dir}/added" "実行環境のユーザー名" -iwF "$USER" ""
fi

if [[ -n "$found" ]]; then
    echo "ERROR: 公開すると困る情報が含まれている可能性があります。該当箇所を修正してから実行し直してください。" >&2
    echo "誤検知の場合は、ユーザーに該当箇所を示して確認を取り、ユーザー自身に ! で実行してもらってください。" >&2
    printf '%s' "$found" >&2
    exit 2
fi
