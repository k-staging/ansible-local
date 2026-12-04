#!/bin/bash
# SessionStart hook: セッションを開いたリポジトリの worktree のうち、先頭が merge 済みの PR の最終コミットと一致するブランチの
# worktree とローカルブランチをバックグラウンドで削除する。リモートブランチには何もしない。
set -euo pipefail

command -v gh >/dev/null 2>&1 || exit 0
# worktree を使っているプロセスを判定できないときは何もしない
command -v lsof >/dev/null 2>&1 || exit 0

git_dir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
# worktree で起動したセッションでも、本体の checkout を基準にする
repo=$(dirname "$git_dir")

prune() {
    local default_branch cwds="" path branch locked line merged_oids local_oid
    cd "$repo"
    default_branch=$(gh repo view --json defaultBranchRef --jq '.defaultBranchRef.name' 2>/dev/null) || return 0

    path=""; branch=""; locked=""
    # 最後の worktree の後にも空行が出力されるが、念のため末尾に空行を足す
    while IFS= read -r line; do
        case "$line" in
            "worktree "*) path="${line#worktree }" ;;
            "branch refs/heads/"*) branch="${line#branch refs/heads/}" ;;
            locked*) locked=1 ;;
            "")
                if [ -n "$path" ] && [ -n "$branch" ] && [ -z "$locked" ] && [ "$path" != "$repo" ]; then
                    case "$branch" in
                        main | master | develop | "$default_branch") ;;
                        *)
                            # merge された PR の最終コミットとローカルブランチの先頭が一致するときだけ消す
                            # （ブランチ名だけで判定すると、merge 後に積んだコミットや、同じ名前の別の PR で消してしまう）
                            merged_oids=$(gh pr list --head "$branch" --state merged --json headRefOid --jq '.[].headRefOid' 2>/dev/null || true)
                            local_oid=$(git rev-parse "refs/heads/$branch" 2>/dev/null || true)
                            if [ -n "$merged_oids" ] && [ -n "$local_oid" ] && printf '%s\n' "$merged_oids" | grep -qxF -e "$local_oid"; then
                                # 削除の直前に、自分のユーザーの全プロセスの作業ディレクトリを取る。
                                # 正常なら少なくとも親の claude プロセスの cwd が出力されるので、空なら判定できないとみなして何もしない
                                cwds=$(lsof -a -d cwd -Fn -u "$(id -un)" 2>/dev/null | sed -n 's/^n//p' || true)
                                [ -n "$cwds" ] || return 0
                                # worktree（とその配下）を作業ディレクトリにしているプロセスがあれば残す。
                                # 未コミットの変更・未追跡ファイルがある worktree は git が削除を拒否するので残る（ignore されたファイルは消える）
                                if ! printf '%s\n' "$cwds" | grep -qxF -e "$path" && ! printf '%s\n' "$cwds" | grep -qF -e "$path/" \
                                    && git worktree remove "$path" 2>/dev/null; then
                                    git branch -D "$branch" >/dev/null 2>&1 || true
                                fi
                            fi
                            ;;
                    esac
                fi
                path=""; branch=""; locked=""
                ;;
        esac
    done < <(git worktree list --porcelain; echo)
}

(
    trap '' HUP
    prune
) < /dev/null > /dev/null 2>&1 &
disown
