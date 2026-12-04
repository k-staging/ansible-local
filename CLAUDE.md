# CLAUDE.md

このファイルは、Claude Code (claude.ai/code) がこのリポジトリのコードを扱う際のガイダンスを提供します。

## リポジトリ概要

このリポジトリは、macOSおよびWSL（Windows Subsystem for Linux）の開発環境をセットアップするためのAnsibleベースの構成管理リポジトリです。プログラミング言語環境、エディタ、ユーティリティなど、様々な開発ツールのインストールと設定にAnsibleロールを使用しています。

## よく使うコマンド

### インストール
```bash
# macOSの場合
cd mac && bash install.sh

# WSL/Ubuntuの場合
cd wsl && bash install.sh
```

### 特定のロールの実行
```bash
# タグを使って特定のロールを実行
ansible-playbook ansible/site.yml -i ansible/inventory --tags "mise,tmux"

# すべてのロールを実行
ansible-playbook ansible/site.yml -i ansible/inventory
```

### 手動でのAnsible実行
```bash
# ansibleディレクトリから
cd ansible
~/.local/bin/ansible-playbook site.yml -i inventory
```

## アーキテクチャ

### ディレクトリ構造
- `/ansible/` - Ansibleのコア設定
  - `site.yml` - すべてのロールを統括するメインプレイブック
  - `inventory` - 接続設定
  - `group_vars/all/versions.yml` - バージョン定義（言語ランタイム、ツール、npm/Go/pip パッケージ、neovim プラグイン）
  - `roles/` - 個別の設定ロール
  - `install.sh` - ベースインストールスクリプト
- `/mac/` - macOS専用セットアップラッパー
- `/wsl/` - WSL専用セットアップラッパー

### Ansibleロール
1. **common** - 基本システムパッケージと設定
2. **mise** - 多言語バージョン管理（Node.js, Ruby, Go）
3. **tmux** - ターミナルマルチプレクサセットアップ
4. **claudecode** - Claude Code設定
5. **neovim** - Neovimエディタ設定

### 主要なパターン
- mise による多言語バージョン管理（Node.js, Ruby, Go を統合管理）
- MacとUbuntu/Debian固有のタスクに`ansible_facts['distribution']`によるプラットフォーム検出を使用
- ローカル接続モード - Ansibleが実行されているマシン自体を設定
- バージョンは`ansible/group_vars/all/versions.yml`で一元管理（理由があって固定しているものは「固定」とコメントする）

## 開発ワークフロー

1. `ansible/roles/<role_name>/`内のロールファイルを変更
2. タグを使って特定のロールを実行して変更をテスト
   - レビューに出す前に `bash scripts/ansible-lint.sh` を実行し、新しい指摘があれば直す（既存コードの指摘は直さずに残しているため、origin/main から増えた指摘だけを表示する）
3. インストールスクリプトはuvによるPythonのセットアップとAnsibleのインストールを自動的に処理
4. WSLの場合、設定後にポストタスクでWSLインスタンスを再起動

## 重要なルール

### 個人依存設定の禁止（最重要）
**このリポジトリ (`ansible-local`) は public であり、汎用的な playbook 管理のみを行う。個人を特定できる情報を絶対に含めないこと。**

禁止事項:
- 個人名・フルネーム・メールアドレス・ID などをファイルに書き込まない
- 個人の絶対パス（例: `/Users/<name>/src/...`）をコミット対象に含めない
- マシン固有・ユーザー固有の設定をこのリポジトリに書かない
- `host_vars/` や個人向け変数ファイルをこのリポジトリに追加しない
- コミットメッセージ・PRディスクリプション・Issueに、他のリポジトリ／プロジェクトの詳細（プロジェクト名、連携先サービス名、内部API仕様等）を書かない
- プロジェクト固有の文言（業務で扱う機能名・環境構成・サービス名など）を例文やルールに入れない。例やルールは誰にでも当てはまる汎用的な内容で書く

個人依存の設定はこのリポジトリの外で管理する。このリポジトリはあくまで「誰でも再利用できる汎用 playbook」の置き場所。

**push・PR 作成の前に、必ず `public-safety-check` スキルを実行する。** NG があれば push・PR 作成に進まない。

### ローカル設定変更時の原則
**macOS/WSLのローカル設定を変更・追加する場合は、まずこのリポジトリで管理できないか確認すること。**

- シェル設定、エディタ設定、ツール設定 → 該当するロールに追加
- 新しいツールのインストール → 既存ロールに追加、または新規ロール作成
- Claude Code関連の設定 → `roles/claudecode` に追加

直接ローカルファイルを編集するのではなく、Ansibleで管理することで：
- 複数マシン間で設定を同期できる
- 設定の履歴がGitで追跡できる
- 再セットアップ時に自動適用される

### claudecodeロールの構造
`roles/claudecode/` には Claude Code の設定が集約されている：
- `files/CLAUDE.md` - グローバル CLAUDE.md（~/.claude/CLAUDE.md にコピーされる）
- `files/claude-agents/` - サブエージェント定義
- `files/claude-skills/` - スキル定義
- `files/claude-rules/` - `~/.claude/rules/` に配置されるルールファイル
- `templates/settings.json.j2` - Claude Code の settings.json
- `templates/mcpServers.json.j2` - MCP サーバー設定

Claude Code の挙動を変更したい場合は、これらのファイルを修正する。

## 最近の更新
- mise による多言語バージョン管理への移行（nodenv, rbenv, goenv を統合）
- Claude Code CLI など npm パッケージは mise 経由でインストール
- `~/.claude/rules/` ディレクトリによるルール管理を追加
- MCP サーバー設定を Ansible テンプレートで管理