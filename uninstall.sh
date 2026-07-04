#!/bin/bash
# Removes exactly what install.sh recorded in its manifests. Does not touch
# anything that predates this toolkit or was added independently afterward.
set -uo pipefail

CLAUDE_DIR="${CLAUDE_DIR:-$HOME/.claude}"
MANIFEST_DIR="$CLAUDE_DIR/.bugbounty-toolkit"

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
log_ok()   { echo -e "${GREEN}[+]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[!]${NC} $1"; }

if [ ! -d "$MANIFEST_DIR" ]; then
    log_warn "No manifest found at $MANIFEST_DIR — nothing to uninstall"
    exit 0
fi

remove_from_manifest() {
    local manifest="$1" destparent="$2"
    [ -f "$manifest" ] || return 0
    while IFS=$'\t' read -r srcname installed; do
        [ -z "$installed" ] && continue
        rm -rf "$destparent/$installed"
        echo "  removed $destparent/$installed"
    done < "$manifest"
}

remove_from_manifest "$MANIFEST_DIR/cbb-skills.manifest" "$CLAUDE_DIR/skills"
remove_from_manifest "$MANIFEST_DIR/cbb-commands.manifest" "$CLAUDE_DIR/commands"
remove_from_manifest "$MANIFEST_DIR/cbb-agents.manifest" "$CLAUDE_DIR/agents"
remove_from_manifest "$MANIFEST_DIR/ponytail-skills.manifest" "$CLAUDE_DIR/skills"

# nuclei-ai-prompts is wholly ours (fixed name, no collision handling needed) — safe to remove directly.
rm -rf "$CLAUDE_DIR/skills/nuclei-ai-prompts"
echo "  removed $CLAUDE_DIR/skills/nuclei-ai-prompts"

# Claude-BugHunter's baseline skills/commands are intentionally left alone:
# it may have been installed independently before this toolkit ran, and
# install.sh doesn't manifest-track it since it never needs collision
# handling (it's always installed first, under its own plain names).
log_warn "Claude-BugHunter baseline skills were left in place (not toolkit-exclusive — see README)"

rm -rf "$MANIFEST_DIR"
log_ok "Uninstall complete. Cloned source repos under \$BBTOOLKIT_SRC (default ~) were left in place — remove manually if desired."
