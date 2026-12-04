---
name: warn-personal-info
enabled: true
event: file
action: warn
conditions:
  - field: content
    operator: regex_match
    pattern: '[\w.+-]+@[\w-]+(\.[\w-]+)*\.[a-z]{2,}|/(Users|home)/[\w.-]+/'
---

**個人情報らしき文字列を書き込もうとしています。**

メールアドレスか、個人のホームディレクトリの絶対パス（`/Users/<name>/`・`/home/<name>/`）が含まれています。

このリポジトリは public に公開されます。個人を特定できる情報は書かず、パスは `~` や `{{ ansible_facts['env']['HOME'] }}` で書いてください。汎用的な例（`noreply@` のアドレス等）であれば、そのまま進めてかまいません。
