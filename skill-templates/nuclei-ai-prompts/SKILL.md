---
name: nuclei-ai-prompts
description: >
  Catalog of natural-language prompts for nuclei's `-ai` flag (ProjectDiscovery's
  AI-generated-template scanning mode), organized by pipeline stage and vuln
  class: recon, fast info gathering, low-hanging fruit, SQLi, XSS, SSRF,
  LFI/RFI, command injection, XXE, host header injection, cloud misconfig,
  web cache poisoning, and JS-file secret hunting. Use this when the task is
  "scan this target/list with nuclei AI", "generate a nuclei AI template for
  X", "find [vuln class] across a large target list without writing YAML
  templates by hand", or when running a bug bounty recon pipeline that ends
  in a nuclei sweep. Pulls exact, copy-pasteable `nuclei -list ... -ai "..."`
  commands from PROMPT_CATALOG.md instead of inventing prompts from scratch.
license: MIT
---

# Nuclei AI Prompts

`nuclei -ai "<natural language prompt>"` asks nuclei to synthesize and run a
one-off template from a plain-English description instead of requiring a
hand-written YAML template. This skill is a curated catalog of prompts that
already work well, grouped by stage/class, so recon doesn't stall on prompt
engineering.

## Prerequisite

`-ai` requires a ProjectDiscovery Cloud (PDCP) account linked via:

```bash
nuclei -auth
```

Without this, `-ai` fails silently or errors out — check that first if a
scan produces no output.

## Pipeline shape

The catalog assumes a specific artifact chain (see `PROMPT_CATALOG.md` for
the exact recon commands that produce these):

1. `domains` -> subfinder -> `subdomains`
2. `subdomains` -> dnsx -> `dnsx`
3. `dnsx` -> naabu -> `alive_ports`
4. `alive_ports` -> httpx -> `targets.txt` (live hosts, use for most `-ai` prompts)
5. `targets.txt` -> katana -> `katana.jsonl` (crawled URLs+params, use for injection-class prompts that need parameters: SQLi, XSS, SSRF, LFI/RFI, RCE, XXE)
6. `targets.txt` -> getjs/katana -> `js_links` (use for the JS-secrets prompts)

If `claude-bug-bounty`'s `/cbb-recon` or Claude-BugHunter's `hunt-subdomain`
skill already produced a live-host list for the current target, reuse that
file in place of `targets.txt` rather than re-running the recon chain.

## How to use this catalog

1. Identify what stage the hunt is at (fresh recon vs. targeted vuln class).
2. Open `PROMPT_CATALOG.md` and pick the matching section:
   - Recon / Fast Info Gathering / Low Hanging Fruits — run first, cheap, broad
   - SQL Injection, XSS, SSRF, LFI/RFI, Command Injection, XXE — run against `katana.jsonl` (need parameters)
   - Host Header Injection, Cloud Security, Web Cache Poisoning — run against `targets.txt`
   - Sensitive Data Exposure (Javascript Files) — run against `js_links`
3. Copy the exact `nuclei -list ... -ai "..."` command — don't paraphrase the
   prompt text, the catalog entries are already tuned for good signal/noise.
4. For a single unusual finding not covered by the catalog, write a new
   prompt following the same phrasing style (imperative, specific parameter
   names, explicit false-positive filters) rather than a generic one.

## Note on scope and rate

These prompts hit every URL in the list with an AI-driven request; on large
target lists this is slow and API-cost-bearing. Always confirm the target
list is scope-checked (see `bb-methodology` / `scope.md`) before firing a
batch, and prefer `--quick`/small candidate lists for prompts marked with
docker examples that imply heavier JS analysis.
