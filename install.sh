#!/bin/bash
# =============================================================================
# bugbounty-toolkit installer
#
# Wires up a full bug-bounty recon/hunt setup for Claude Code in one shot:
#   - Claude-BugHunter   (baseline ~70 hunt-*/methodology skills)
#   - claude-bug-bounty  (full framework: skills, commands, agents, tools/)
#   - nuclei-ai-prompts  (curated `nuclei -ai "..."` prompt catalog, wrapped as a skill)
#   - ponytail           (optional, unrelated code-minimalism skill)
#   - recon/hunt binaries (subfinder, naabu, katana, gau, dalfox, arjun, ...)
#
# Idempotent: safe to re-run. Re-running updates everything in place and
# never re-prompts you for choices already recorded in the manifest.
# =============================================================================
set -uo pipefail

CLAUDE_DIR="${CLAUDE_DIR:-$HOME/.claude}"
SRC_DIR="${BBTOOLKIT_SRC:-$HOME}"
SKIP_TOOLS=false
SKIP_PONYTAIL=false
TOOLS_ONLY=false

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

GREEN='\033[0;32m'; RED='\033[0;31m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log_ok()   { echo -e "${GREEN}[+]${NC} $1"; }
log_err()  { echo -e "${RED}[-]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[!]${NC} $1"; }
log_info() { echo -e "${CYAN}[*]${NC} $1"; }

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --claude-dir DIR   Claude Code config dir (default: ~/.claude)
  --src-dir DIR      Where upstream repos get cloned (default: ~)
  --skip-tools       Don't install recon/hunt CLI binaries (go/pipx)
  --skip-ponytail    Don't install the unrelated ponytail code-style skill
  --tools-only       Only install/update CLI binaries, skip skills/commands
  -h, --help         Show this help
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --claude-dir) shift; CLAUDE_DIR="${1:?--claude-dir requires a value}" ;;
        --src-dir) shift; SRC_DIR="${1:?--src-dir requires a value}" ;;
        --skip-tools) SKIP_TOOLS=true ;;
        --skip-ponytail) SKIP_PONYTAIL=true ;;
        --tools-only) TOOLS_ONLY=true ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

mkdir -p "$CLAUDE_DIR/skills" "$CLAUDE_DIR/commands" "$CLAUDE_DIR/agents"
MANIFEST_DIR="$CLAUDE_DIR/.bugbounty-toolkit"
mkdir -p "$MANIFEST_DIR"

# -----------------------------------------------------------------------------
# clone_or_update <git-url> <dest-dir>
# -----------------------------------------------------------------------------
clone_or_update() {
    local url="$1" dest="$2"
    if [ -d "$dest/.git" ]; then
        log_info "Updating $(basename "$dest")..."
        git -C "$dest" pull --ff-only --depth 1 2>&1 | sed 's/^/    /' || log_warn "Could not fast-forward $dest — leaving as-is"
    else
        log_info "Cloning $(basename "$dest")..."
        git clone --depth 1 "$url" "$dest" 2>&1 | sed 's/^/    /'
    fi
}

# -----------------------------------------------------------------------------
# install_item <manifest-file> <source-name> <src-path> <dest-parent> <is-dir>
# Records source-name -> installed-name in the manifest so re-runs update the
# same target instead of re-deciding (and potentially re-prefixing) it.
# -----------------------------------------------------------------------------
install_item() {
    local manifest="$1" srcname="$2" srcpath="$3" destparent="$4" isdir="$5"
    local installed_name=""

    if [ -f "$manifest" ]; then
        installed_name="$(awk -F'\t' -v k="$srcname" '$1==k{print $2}' "$manifest")"
    fi

    if [ -z "$installed_name" ]; then
        if [ -e "$destparent/$srcname" ]; then
            installed_name="cbb-$srcname"
        else
            installed_name="$srcname"
        fi
        printf '%s\t%s\n' "$srcname" "$installed_name" >> "$manifest"
    fi

    rm -rf "$destparent/$installed_name"
    if [ "$isdir" = "true" ]; then
        cp -R "$srcpath" "$destparent/$installed_name"
    else
        cp "$srcpath" "$destparent/$installed_name"
    fi
    echo "$installed_name"
}

rewrite_tool_paths() {
    local file="$1" cbb_repo="$2"
    sed -i \
        -e "s#\`tools/#\`$cbb_repo/tools/#g" \
        -e "s# tools/# $cbb_repo/tools/#g" \
        -e "s#(tools/#($cbb_repo/tools/#g" \
        "$file"
}

# =============================================================================
# 1. Claude-BugHunter (baseline)
# =============================================================================
install_claude_bughunter() {
    local repo="$SRC_DIR/Claude-BugHunter"
    clone_or_update "https://github.com/elementalsouls/Claude-BugHunter.git" "$repo"
    if [ -x "$repo/scripts/hunt.sh" ] || [ -d "$repo/skills" ]; then
        log_info "Installing Claude-BugHunter skills/commands (baseline, plain names)..."
        for d in "$repo"/skills/*/; do
            name=$(basename "$d")
            rm -rf "$CLAUDE_DIR/skills/$name"
            cp -R "$d" "$CLAUDE_DIR/skills/$name"
        done
        for f in "$repo"/commands/*.md; do
            [ -f "$f" ] || continue
            cp "$f" "$CLAUDE_DIR/commands/$(basename "$f")"
        done
        log_ok "Claude-BugHunter installed (baseline)"
    else
        log_warn "Claude-BugHunter repo layout looks unexpected — skipping"
    fi
}

# =============================================================================
# 2. claude-bug-bounty (layered on top, auto-prefixed on collision)
# =============================================================================
install_claude_bug_bounty() {
    local repo="$SRC_DIR/claude-bug-bounty"
    clone_or_update "https://github.com/shuvonsec/claude-bug-bounty.git" "$repo"

    local skill_manifest="$MANIFEST_DIR/cbb-skills.manifest"
    local cmd_manifest="$MANIFEST_DIR/cbb-commands.manifest"
    local agent_manifest="$MANIFEST_DIR/cbb-agents.manifest"

    log_info "Installing claude-bug-bounty skills..."
    for d in "$repo"/skills/*/; do
        [ -d "$d" ] || continue
        name=$(basename "$d")
        installed=$(install_item "$skill_manifest" "$name" "$d" "$CLAUDE_DIR/skills" true)
        find "$CLAUDE_DIR/skills/$installed" -type f -name "*.md" -print0 | while IFS= read -r -d '' f; do
            rewrite_tool_paths "$f" "$repo"
        done
        [ "$installed" != "$name" ] && sed -i "0,/^name: $name\$/s//name: $installed/" "$CLAUDE_DIR/skills/$installed/SKILL.md" 2>/dev/null
        echo "    $name -> skills/$installed"
    done

    log_info "Installing claude-bug-bounty commands..."
    for f in "$repo"/commands/*.md; do
        [ -f "$f" ] || continue
        name=$(basename "$f")
        [ "$name" = "README.md" ] && continue
        installed=$(install_item "$cmd_manifest" "$name" "$f" "$CLAUDE_DIR/commands" false)
        rewrite_tool_paths "$CLAUDE_DIR/commands/$installed" "$repo"
        echo "    $name -> commands/$installed"
    done

    log_info "Installing claude-bug-bounty agents..."
    for f in "$repo"/agents/*.md; do
        [ -f "$f" ] || continue
        name=$(basename "$f")
        [ "$name" = "README.md" ] && continue
        installed=$(install_item "$agent_manifest" "$name" "$f" "$CLAUDE_DIR/agents" false)
        rewrite_tool_paths "$CLAUDE_DIR/agents/$installed" "$repo"
        echo "    $name -> agents/$installed"
    done

    log_ok "claude-bug-bounty installed (tools/ resolved to $repo/tools)"
}

# =============================================================================
# 3. nuclei-ai-prompts (wrapped as a skill; SKILL.md is ours, catalog is upstream)
# =============================================================================
install_nuclei_ai_prompts() {
    local repo="$SRC_DIR/Nuclei-AI-Prompts"
    clone_or_update "https://github.com/reewardius/Nuclei-AI-Prompts.git" "$repo"

    local dest="$CLAUDE_DIR/skills/nuclei-ai-prompts"
    mkdir -p "$dest"
    cp "$REPO_ROOT/skill-templates/nuclei-ai-prompts/SKILL.md" "$dest/SKILL.md"
    cp "$repo/README.md" "$dest/PROMPT_CATALOG.md"
    log_ok "nuclei-ai-prompts skill installed"
}

# =============================================================================
# 4. ponytail (optional — unrelated to bug bounty, general dev skill)
# =============================================================================
install_ponytail() {
    local repo="$SRC_DIR/ponytail"
    clone_or_update "https://github.com/DietrichGebert/ponytail.git" "$repo"
    [ -d "$repo/skills" ] || { log_warn "ponytail repo layout looks unexpected — skipping"; return; }

    local manifest="$MANIFEST_DIR/ponytail-skills.manifest"
    for d in "$repo"/skills/*/; do
        [ -d "$d" ] || continue
        name=$(basename "$d")
        installed=$(install_item "$manifest" "$name" "$d" "$CLAUDE_DIR/skills" true)
        echo "    $name -> skills/$installed"
    done
    log_ok "ponytail installed"
}

# =============================================================================
# 5. Recon/hunt CLI binaries
# =============================================================================
install_tools() {
    log_info "Checking recon/hunt CLI tools..."

    if ! command -v go &>/dev/null; then
        log_warn "Go not found. Install it first, then re-run with (or without) --tools-only:"
        echo "    sudo apt install -y golang-go     # Debian/Kali/Ubuntu"
        echo "    brew install go                   # macOS"
    else
        export PATH="$PATH:$(go env GOPATH)/bin"
        declare -A GO_TOOLS=(
            [subfinder]="github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest"
            [naabu]="github.com/projectdiscovery/naabu/v2/cmd/naabu@latest"
            [katana]="github.com/projectdiscovery/katana/cmd/katana@latest"
            [gau]="github.com/lc/gau/v2/cmd/gau@latest"
            [dalfox]="github.com/hahwul/dalfox/v2@latest"
        )
        for bin in "${!GO_TOOLS[@]}"; do
            if command -v "$bin" &>/dev/null; then
                log_ok "$bin already installed"
            else
                log_info "Installing $bin..."
                go install "${GO_TOOLS[$bin]}" 2>&1 | tail -3
                command -v "$bin" &>/dev/null && log_ok "$bin installed" || log_err "$bin install failed"
            fi
        done
    fi

    if command -v arjun &>/dev/null; then
        log_ok "arjun already installed"
    elif command -v pipx &>/dev/null; then
        log_info "Installing arjun via pipx..."
        pipx install arjun 2>&1 | tail -5
    elif command -v pip3 &>/dev/null; then
        log_info "Installing arjun via pip3 --user..."
        pip3 install --user arjun 2>&1 | tail -5
    else
        log_warn "Neither pipx nor pip3 found — install arjun manually"
    fi

    for bin in amass httpx nuclei ffuf nmap; do
        command -v "$bin" &>/dev/null && log_ok "$bin already installed" || log_warn "$bin missing — install via apt/brew"
    done

    # Persist ~/go/bin on PATH
    local gobin="$HOME/go/bin"
    local rcfile="$HOME/.zshrc"
    [ "$(basename "${SHELL:-}")" = "bash" ] && rcfile="$HOME/.bashrc"
    if [ -f "$rcfile" ] && ! grep -qF "$gobin" "$rcfile"; then
        {
            echo ''
            echo '# added by bugbounty-toolkit for Go-installed security tools'
            echo "export PATH=\"\$PATH:$gobin\""
        } >> "$rcfile"
        log_ok "Added $gobin to PATH in $rcfile (run: source $rcfile)"
    fi
}

# =============================================================================
# Run
# =============================================================================
if [ "$TOOLS_ONLY" = true ]; then
    install_tools
    exit 0
fi

install_claude_bughunter
install_claude_bug_bounty
install_nuclei_ai_prompts
[ "$SKIP_PONYTAIL" = false ] && install_ponytail || log_info "Skipping ponytail (--skip-ponytail)"
[ "$SKIP_TOOLS" = false ] && install_tools || log_info "Skipping tool binaries (--skip-tools)"

echo ""
log_ok "Done. Skills: $CLAUDE_DIR/skills  Commands: $CLAUDE_DIR/commands  Agents: $CLAUDE_DIR/agents"
echo ""
echo "Start hunting:"
echo "  claude"
echo "  /cbb-recon target.com"
echo "  /cbb-hunt target.com"
echo "  /cbb-triage"
echo "  /cbb-report"
