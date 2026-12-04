---
name: block-direct-claude-config
enabled: true
event: bash
action: block
pattern: (^|[;&|]\s*)claude\s+(plugins?\s+(install|uninstall|enable|disable|update|marketplace\s+(add|remove))|mcp\s+(add|remove))\b
---

**Claude Code の設定を直接変更するコマンドは禁止です。**

プラグイン・マーケットプレイス・MCP サーバーは、このリポジトリの playbook で管理しています。

- プラグイン: `ansible/roles/claudecode/defaults/main.yml` の `claude_code_plugins`
- MCP サーバー: `ansible/roles/claudecode/templates/mcpServers.json.j2`

これらを修正する PR を作り、merge 後に playbook を実行して反映してください。
