#!/bin/bash
# ansible/ 配下に ansible-lint を実行し、origin/main から増えた指摘だけを表示する
#
# 使い方（ロールを変更したら、レビューに出す前に実行する）:
#   bash scripts/ansible-lint.sh
#
# 既存コードの指摘は直さずに残しているため、origin/main との分岐点のコードにも ansible-lint を実行し、
# 「ファイル×ルール×指摘された行の中身」ごとの件数が増えたものだけを表示する（行番号のずれや行の削除にも左右されない）
# 件数で比べるため、同じ変更で同じ中身の違反を1件直して1件足した場合は表示されない
# ファイルを移動・リネームした場合、そのファイルの既存の指摘も新しい指摘として表示される
# 新しい指摘があれば終了コード 2、ansible-lint が見つからなければ 1、
# ansible-lint 自体のエラーはその終了コードを返す
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

ansible_lint="$(command -v ansible-lint || echo "${HOME}/.local/bin/ansible-lint")"
if [[ ! -x "$ansible_lint" ]]; then
    echo "ERROR: ansible-lint が見つかりません。install.sh を実行してインストールしてください" >&2
    exit 1
fi

# sandbox 内では ~/.ansible や ~/.cache に書き込めないため、一時ディレクトリを使う
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

# 指定したディレクトリの ansible/ に ansible-lint を実行し、結果を -p 形式でファイルに書き出す
# -p の出力は「パス:行[:列]: ルール[/]: メッセージ」（[/] は自動修正できるルールの印）
run_lint() {
    local dir="$1" out="$2" status=0
    (cd "$dir" && ANSIBLE_LOCAL_TEMP="$tmp_dir" ANSIBLE_HOME="${tmp_dir}/ansible" XDG_CACHE_HOME="${tmp_dir}/cache" \
        "$ansible_lint" --offline -p ansible >"$out" 2>"${out}.stderr") || status=$?
    # 0: 指摘なし、2: 指摘あり。それ以外は ansible-lint 自体のエラー
    if [[ "$status" -ne 0 ]] && [[ "$status" -ne 2 ]]; then
        echo "ERROR: ansible-lint が失敗しました（${dir}）" >&2
        cat "${out}.stderr" "$out" >&2
        exit "$status"
    fi
}

run_lint "$repo_dir" "${tmp_dir}/current"

# 分岐点のコードを取り出して ansible-lint を実行する（取り出せなければ、全件を新しい指摘として扱う）
: >"${tmp_dir}/base"
if base="$(git -C "$repo_dir" merge-base origin/main HEAD 2>/dev/null)"; then
    mkdir "${tmp_dir}/base_tree"
    git -C "$repo_dir" archive "$base" ansible | tar -x -C "${tmp_dir}/base_tree"
    run_lint "${tmp_dir}/base_tree" "${tmp_dir}/base"
else
    echo "WARNING: origin/main との分岐点が分からないため、すべての指摘を表示します" >&2
fi

# 「ファイル×ルール×指摘された行の中身」ごとの件数が分岐点より増えたものだけを表示する
# 行番号ではなく行の中身で比べるので、上に行を足したり消したりしてずれても、既存の指摘は表示しない
new_violations="$(awk -v base_dir="${tmp_dir}/base_tree" -v current_dir="$repo_dir" '
    function key(line, dir,    loc, rule, file, text, i) {
        split(line, loc, ":")
        rule = line
        sub(/^[^ ]* /, "", rule)
        sub(/:.*$/, "", rule)
        sub(/\[\/\]$/, "", rule)
        file = dir "/" loc[1]
        text = ""
        i = 0
        while ((getline text_line < file) > 0) {
            if (++i == loc[2] + 0) { text = text_line; break }
        }
        close(file)
        gsub(/^[ \t]+|[ \t]+$/, "", text)
        return loc[1] SUBSEP rule SUBSEP text
    }
    FILENAME == ARGV[1] { base_count[key($0, base_dir)]++; next }
    { n++; lines[n] = $0; keys[n] = key($0, current_dir); count[keys[n]]++ }
    # 同じキーの既存の違反まで表示しないよう、増えた件数分だけ表示する（どの行を表示するかは区別できないため、後ろの行を表示する）
    END {
        for (i = 1; i <= n; i++) {
            k = keys[i]
            if (count[k] > base_count[k] && ++seen[k] > base_count[k]) print lines[i]
        }
    }
' "${tmp_dir}/base" "${tmp_dir}/current")"

if [[ -n "$new_violations" ]]; then
    echo "$new_violations"
    exit 2
fi
echo "ansible-lint: 新しい指摘はありません"
