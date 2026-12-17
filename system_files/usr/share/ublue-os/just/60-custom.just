# Obsidian Bloom recipes (Bazzite imports this file if it exists)

# Claude's MCP server for this desktop (read PC state, safe desktop actions, Allow/Deny for the rest): enable, disable or status
[group("obsidian-bloom")]
ob-mcp ACTION="status":
    #!/usr/bin/bash
    set -euo pipefail
    SERVER=/usr/libexec/obsidian-bloom/ob-mcp
    DESK="${XDG_CONFIG_HOME:-$HOME/.config}/Claude/claude_desktop_config.json"
    CLAUDE=$(command -v claude || echo "$HOME/.local/bin/claude"); [ -x "$CLAUDE" ] || CLAUDE=""
    desktop() {  # $1 = add|remove ; Claude Desktop runs in the "claude" distrobox, so it reaches the host via distrobox-host-exec
        [ -f "$DESK" ] || { echo "Claude Desktop: no config at $DESK (not installed?), skipped"; return; }
        cp -p "$DESK" "$DESK.bak-ob-mcp"
        python3 -I - "$DESK" "$1" "$SERVER" <<'PY'
    import json, sys
    path, action, server = sys.argv[1:]
    d = json.load(open(path))
    servers = d.setdefault("mcpServers", {})
    if action == "add":
        servers["ob-mcp"] = {"command": "distrobox-host-exec", "args": [server]}
    else:
        servers.pop("ob-mcp", None)
        if not servers: d.pop("mcpServers")
    json.dump(d, open(path, "w"), indent=2)
    PY
        [ "$1" = add ] && w=added || w=removed
        echo "Claude Desktop: ob-mcp $w (restart Claude Desktop; backup: $DESK.bak-ob-mcp)"
    }
    case "{{ ACTION }}" in
    enable)
        if [ -n "$CLAUDE" ]; then "$CLAUDE" mcp remove --scope user ob-mcp >/dev/null 2>&1 || true
            "$CLAUDE" mcp add --scope user ob-mcp -- "$SERVER" && echo "Claude Code: ob-mcp added (user scope)"
        else echo "Claude Code: not installed, skipped"; fi
        desktop add ;;
    disable)
        [ -n "$CLAUDE" ] && { "$CLAUDE" mcp remove --scope user ob-mcp >/dev/null 2>&1 && echo "Claude Code: ob-mcp removed" || echo "Claude Code: ob-mcp was not set up"; }
        desktop remove ;;
    status)
        echo "Server: $SERVER (audit log: ~/.local/state/ob-mcp/audit.log)"
        if [ -n "$CLAUDE" ]; then "$CLAUDE" mcp get ob-mcp >/dev/null 2>&1 && echo "Claude Code: enabled" || echo "Claude Code: off"; fi
        if [ -f "$DESK" ] && python3 -I -c 'import json,sys;sys.exit(0 if "ob-mcp" in json.load(open(sys.argv[1])).get("mcpServers",{}) else 1)' "$DESK"; then
            echo "Claude Desktop: enabled"; else echo "Claude Desktop: off"; fi ;;
    *) echo "usage: ujust ob-mcp enable|disable|status"; exit 2 ;;
    esac
