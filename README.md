# BugBounty-Toolkit

One-command setup for a full bug-bounty recon/hunt workflow in [Claude
Code](https://claude.com/claude-code). Wires together several open-source
projects into a non-conflicting set of skills, slash commands, and agents,
plus the CLI tools they call out to.

This repo does not vendor the upstream projects' code — `install.sh` clones
them fresh (or updates them if already cloned) and layers Claude Code
integration on top. Re-running is safe at any time; it updates everything in
place.

## What gets installed

| Source | License | What it contributes |
|---|---|---|
| [Claude-BugHunter](https://github.com/elementalsouls/Claude-BugHunter) | MIT | Baseline ~70 `hunt-*` / methodology skills (IDOR, SSRF, XSS, GraphQL, cloud misconfig, OSINT, report writing, ...) |
| [claude-bug-bounty](https://github.com/shuvonsec/claude-bug-bounty) | MIT | Full framework layered on top: skills, 27 slash commands, 9 agents, an autopilot engine, and `tools/` — real executable recon/scan scripts (subdomain enum, secrets hunting, CVE scanning, subdomain takeover, credential spraying with a human-approval gate, etc.) |
| [Nuclei-AI-Prompts](https://github.com/reewardius/Nuclei-AI-Prompts) | none declared upstream | Curated catalog of `nuclei -ai "..."` prompts by vuln class, wrapped here as a proper skill (`SKILL.md` is original to this repo; the prompt catalog itself is fetched live from upstream, not vendored) |
| [ponytail](https://github.com/DietrichGebert/ponytail) *(optional, `--skip-ponytail`)* | MIT | Unrelated general-purpose "write minimal code" skill — has nothing to do with bug bounty, included only because it was requested alongside this setup |

Plus these CLI binaries, installed via `go install` / `pipx` if missing:
`subfinder`, `naabu`, `katana`, `gau`, `dalfox`, `arjun` (and it checks for
`amass`, `httpx`, `nuclei`, `ffuf`, `nmap`, which most bug-bounty distros —
e.g. Kali — already ship).

## Handling name collisions

Claude-BugHunter and claude-bug-bounty both ship skills/commands with the
same names (`bug-bounty`, `web3-audit`, `security-arsenal`, `recon`, `hunt`,
etc.) but different content. Rather than one silently overwriting the other,
`install.sh`:

1. Installs Claude-BugHunter first, under its plain names.
2. Installs claude-bug-bounty second — any name that would collide gets a
   `cbb-` prefix instead (`cbb-bug-bounty`, `cbb-recon`, `cbb-hunt`, ...).
   Non-colliding items keep their plain names.
3. Records every decision in `~/.claude/.bugbounty-toolkit/*.manifest` so
   re-running the installer updates the *same* target instead of
   re-deciding (and potentially re-prefixing) it.

All `tools/xxx.sh` / `tools/xxx.py` references inside the installed
commands/skills/agents are rewritten to the absolute path of the cloned
`claude-bug-bounty` repo, so `/cbb-recon`, `/cbb-hunt`, etc. work correctly
no matter what directory you run Claude Code from. Output still lands
relative to your *current* directory (e.g. `recon/<target>/`), so run them
from your engagement working directory.

## Install

```bash
git clone <this-repo-url> bugbounty-toolkit
cd bugbounty-toolkit
./install.sh
source ~/.zshrc   # or ~/.bashrc — picks up newly go-installed tools on PATH
```

### Options

```
--claude-dir DIR   Claude Code config dir (default: ~/.claude)
--src-dir DIR      Where upstream repos get cloned (default: ~)
--skip-tools       Don't install recon/hunt CLI binaries
--skip-ponytail    Don't install the unrelated ponytail skill
--tools-only       Only install/update CLI binaries, skip skills/commands
```

`go` is a prerequisite for the CLI binaries step (`sudo apt install -y
golang-go` on Debian/Kali/Ubuntu, `brew install go` on macOS) — the script
checks for it and prints the install command rather than running `sudo`
itself.

## Usage

From inside a target engagement directory:

```
/cbb-recon target.com     # subfinder+amass+crt.sh, httpx, nmap, gau, ffuf, param discovery
/cbb-hunt target.com      # dalfox XSS, SQLi, SSTI, race conditions, RCE PoC against the recon output
/cbb-triage                # validate findings before writing anything up
/cbb-report                 # generate a submission-ready report
```

The Claude-BugHunter `hunt-idor`, `hunt-ssrf`, `hunt-graphql`, etc. skills
trigger automatically by keyword while you're manually digging into a
specific vulnerability class. The `nuclei-ai-prompts` skill triggers when
you ask for an AI-driven nuclei sweep (requires `nuclei -auth` / a
ProjectDiscovery Cloud login first).

**Safety note:** `agents/credential-hunter.md` (from claude-bug-bounty)
hardcodes a rule that credential spraying must never run without explicit
human approval via `AskUserQuestion`, even in autopilot mode. That guard is
preserved as-is by this installer.

## Uninstall

```bash
./uninstall.sh
```

Removes claude-bug-bounty's skills/commands/agents, the ponytail skills, and
the `nuclei-ai-prompts` skill — using the manifests, so it won't touch
anything unrelated. Claude-BugHunter's baseline skills are left in place
deliberately, since they may have existed independently before this
installer ran; remove `~/.claude/skills/hunt-*` etc. by hand if you want
those gone too. Cloned source repos (under `--src-dir`, default `~`) are
also left in place.
