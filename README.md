# Code Quality Skill for Claude

A code-quality audit suite for Claude Code. Skills + rules install **once globally**; each project keeps its own findings in `.audit/`. Hooks **only fire in projects that have `.audit/`**, so projects you don't audit pay zero token cost.

> **Audit only audits.** It reports BUGS in code that EXISTS — it never proposes features the project lacks. No "install Sentry", no "create `/health`", no "set up CI". See [Bug rule — NEVER suggest new features](#bug-rule--never-suggest-new-features) below.

## Install

```bash
./fcode-agent.sh                 # install / refresh skills in ~/.claude/
./fcode-agent.sh --dry-run       # preview without writing
./fcode-agent.sh --force         # overwrite existing RULES-CODE-QUALITY.md (loses your edits)
./fcode-agent.sh --uninstall     # remove skills + FCode hook blocks
```

That's it. Per-project setup is automatic — when you run `/audit` (or any FCode skill) in a project that has no `.audit/` yet, the skill bootstraps it on first call.

If you prefer to bootstrap manually (e.g. in a CI script):

```bash
cd /path/to/project
python3 ~/.claude/skills/audit/scripts/render.py bootstrap
```

> **After install/update**: open a **new** Claude Code session in the target project. The Claude Code harness loads hooks and skills once at session start; mid-session installs do not retroactively activate.

## First-run workflow in a project

```bash
cd /path/to/project
claude

/audit all          # scan every category, write .audit/findings/<category>.md
/audit fix          # fix the next priority [!] item
/audit-fix-all      # autonomous loop until everything is [x]/[~]/[?]
/audit-score        # overall quality score (0–10) with grade S/A/B/C/D/F
/audit-rescan       # delta scan over recent changes only (git diff)
/audit status       # progress snapshot
```

Without `/audit all` first, `findings/` is empty so `/audit fix` and `/audit-fix-all` have nothing to act on.

## What the skills do

| Skill | Purpose |
|---|---|
| `/audit <category>` | Scan one category and write `.audit/findings/<category>.md` — REPORT ONLY, never edits source |
| `/audit all` | Sweep all 11 categories in priority order |
| `/audit fix` | Fix the next `[!]` item (minimum-viable change, ≤50 lines / ≤2 files) |
| `/audit-fix-all` | Autonomous loop — fixes every `[!]` item across all categories |
| `/audit-rescan` | Scan only files changed since last commit; flag *new* issues |
| `/audit-score` | Overall score 0–10 across 12 weighted categories (N/A redistributes) — readability now counted via the same audit category |

Categories scanned: **security · logic · performance · error-handling · testing · staging · monitoring · duplicate · dead-code · consistency · readability** (+ 1 more in `/audit-score`: architecture).

## Bug rule — NEVER suggest new features

The audit reports BUGS in code that EXISTS. It never recommends installing/building something the project lacks. A check fires only when there is a real file/line/config to point at.

| ❌ Do NOT report (feature absent) | ✅ DO report (bug in existing code) |
|---|---|
| No Sentry → suggest installing Sentry | Sentry IS configured but PII is not filtered |
| No `/health` endpoint → suggest creating one | `/health` EXISTS but doesn't check DB connection |
| No tests → suggest writing tests | Test file EXISTS but uses `.only` / `.skip` |
| No CI pipeline → suggest adding one | CI EXISTS but skips test stage on `main` |
| No `AppException` class → suggest adding one | `AppException` EXISTS yet raw `throw new Error()` is mixed in |
| No backups configured → suggest setting up backups | Backup script EXISTS but restore was never tested |
| No rate limiter → suggest adding one | Rate limiter EXISTS but auth endpoints aren't covered |

Quick test before any finding: **"Does the codebase already contain the thing this check targets?"** YES → check it. NO → drop it silently.

### The four guard layers

1. **`audit/SKILL.md` → "⛔ Bug rule"** — declarative ban + 10-row example table; loaded into every `/audit` invocation.
2. **`scan-flow.md` → verification step + "Extend vs Fix" table** — applied before writing any finding. 12 example situations covering test/CI/migration/health/AppException/rate-limiter partial-presence cases.
3. **Per-category guards in 11 reference files** (`security.md`, `logic.md`, ..., `consistency.md`, `readability.md`) — each has 3-9 category-specific ❌/✅ examples (e.g. `security.md` lists "no helmet → don't report missing helmet"; `monitoring.md` lists Sentry/health/APM/status-page/uptime-monitor).
4. **`audit-score/SKILL.md` → "Hard constraint" on TOP ACTIONS** — every action must reference an EXISTING file/line/class that needs to CHANGE. Forbidden phrasings ("install X", "create X", "set up X") are explicitly banned with a 7-row table.

### Backstops

- **`audit-fix-all/SKILL.md` → STEP 3.1 "Feature suggestion check"** — if a legacy finding asks the autonomous loop to implement a new feature, mark `[~]` instead of building it.

## Scope discipline — audit only audits

Beyond the Bug rule above, three more layers prevent scope creep:

1. **`/audit <category>` is REPORT ONLY** — scans cannot modify source files; only `.audit/` JSON state and findings.
2. **`/audit fix` minimum viable change** — one issue per iteration, ≤50 lines / ≤2 files, no refactor of surrounding code.
3. **`PostToolUse` fast gate** — every Write/Edit runs a deterministic shell check that blocks on high-confidence mechanical violations (hardcoded secrets, debug/dump statements, weak md5/sha1). The full RULES-CODE-QUALITY.md + 5-angle review (Dev/Security/Ops/Scale/Maintainer) runs at end of turn via the `Stop` hook (auto `/audit-rescan`).

When in doubt, the fix-all loop marks an item `⚠️ [?] NEEDS YOUR DECISION` instead of guessing.

## What goes where

| What | Location | Scope |
|---|---|---|
| Skills (4 SKILL.md + scripts + references) | `~/.claude/skills/` | global, shared |
| `RULES-CODE-QUALITY.md` (universal principles) | `~/.claude/RULES-CODE-QUALITY.md` | global, loaded only when project has `.audit/` or its own `RULES-CODE-QUALITY.md` |
| `RULES-examples.md` (stack-specific code samples) | `~/.claude/RULES-examples.md` | global, **NOT** auto-loaded — read on demand |
| Hooks + permissions | `~/.claude/settings.json` | global, gated on `.audit/` existence |
| `.audit/findings/<category>.md` | `<project>/.audit/findings/` | per-project mutable state |
| `.audit/*.json`, `report.md` | `<project>/.audit/` | per-project runtime state |

> The installer **never modifies your shell rc files** (`.zshrc`, `.bashrc`). All agent behaviour lives in `~/.claude/` files and per-project `.audit/`.

## Hooks — when they fire

All hooks installed by FCode are **gated by `<project>/.audit/` existence**. In any project without `.audit/`, none of these run:

| Hook | Fires when | Purpose |
|---|---|---|
| `SessionStart` | project has `RULES-CODE-QUALITY.md` OR `.audit/` | injects a compact brief (startup / `-c` / `--resume` / `/clear` / compact): an order to Read `RULES-CODE-QUALITY.md` in full before writing code plus its TOP 11 mistakes table, the project's own agent rules Claude Code doesn't load itself (`GEMINI.md`, `.cursorrules`, `.cursor/rules/`, `.windsurfrules`, `.clinerules`, `.github/copilot-instructions.md`, `.github/instructions/`; 4 KB budget, `FCODE_PROJECT_RULE_BYTES` — larger files are named with a Read pointer), and open findings per category in fix-priority order. Kept under 9 KB (`FCODE_SESSION_BYTES`): Claude Code only keeps hook output in context below ~10 KB — above that it saves it to a file and shows a 2 KB preview |
| `PostToolUse` (fast gate) | project has `.audit/` | deterministic shell check; **blocks** on hardcoded secrets / debug statements / weak md5·sha1 on the edited file |
| `Stop` (rescan gate) | project has `.audit/` AND source code changed this turn | first runs `.audit/verify-code` if the project declares one (its own typecheck/tests — deterministic, catches 2+ hop breakage; failure blocks before any LLM call), then `/audit-rescan` (11 categories + 5 angles) over the diff **plus directly related files** (imports / importers, 1-hop), and **blocks the turn from ending while any CRITICAL/HIGH finding is unresolved** (MEDIUM too with `FCODE_BLOCK_MEDIUM=1`; otherwise MEDIUM is banked to `escaped-issues.json`) — new code must PASS clean, not just get scanned; recursion-guarded, escapes after repeated no-progress blocks |

### Optional per-project deterministic verify — `.audit/verify-code`

The 1-hop AI scan can miss breakage that propagates 2+ hops (A changes → B forwards → C breaks). That is exactly what the project's own compiler/type-checker/tests catch — deterministically, at any depth. Opt in per project:

`<project>/.audit/verify-code` holds any shell command(s); non-zero exit blocks the turn.

**Pre-existing failures don't block.** `/audit fix` and `/audit-fix-all` run `verify-code` before editing and save its output to `.audit/verify-baseline.log`. If the suite was already red, the gate blocks only when the output shows a failure line that is not in that baseline (timings ignored, counts compared); a timeout always blocks. The baseline is deleted as soon as `verify-code` passes. Projects bootstrapped before the rename keep working — an old `.audit/verify-cmd` is moved to `verify-code` automatically.

**Auto-generated on bootstrap**: the first `/audit` call detects tools the project ALREADY has (tsconfig → `tsc`, real `npm test`, pytest/mypy config, `vendor/bin/phpstan` + phpunit.xml/artisan, go.mod, Cargo.toml, gradlew/pom.xml, Gemfile+spec/, .sln, pubspec.yaml → `dart`/`flutter analyze`, svelte/astro deps → their checkers) and writes `verify-code` accordingly — parity rule, nothing is ever installed. Python tools must also be importable by `python3` in the project (pytest/mypy configured but not installed would make `verify-code` fail forever); without pytest, stdlib `unittest` tests run via `python3 -m unittest discover`. Edit or delete freely; a file you wrote yourself is never overwritten. No tooling detected → falls back to a parse/compile check (see below). Per stack:

```bash
# TypeScript / Node (Next.js, NestJS, React Native, Electron, Svelte, Astro)
npx tsc --noEmit && npm test --silent

# Python (Django / FastAPI / Flask)
python -m pytest -q                          # + mypy if the project uses it:  mypy . && python -m pytest -q

# PHP (Laravel / Symfony) — no compile step: static analysis + tests are the nets
vendor/bin/phpstan analyse --no-progress -q && vendor/bin/phpunit --no-progress
# Laravel:  vendor/bin/phpstan analyse --no-progress -q && php artisan test --compact

# Go — the compiler already catches N-hop signature breakage
go build ./... && go vet ./... && go test ./...

# Rust
cargo check --quiet && cargo test --quiet

# Java / Kotlin
./gradlew build -q          # or:  mvn -q verify

# Ruby (Rails) — dynamic like PHP: tests are the net
bundle exec rspec           # + sorbet if typed:  bundle exec srb tc && bundle exec rspec

# C# / .NET
dotnet build --nologo -v q && dotnet test --nologo -v q

# Flutter / Dart — the analyzer is the type/error gate
flutter analyze && flutter test        # pure Dart:  dart analyze && dart test

# Svelte / Astro — each ships its own type-checker
npx svelte-check                        # Astro:  npx astro check
```

> Dynamic languages (PHP, Ruby, Python) have no compile step — a changed signature breaking a caller elsewhere only explodes at runtime, so the real nets are the static analyzer (**PHPStan**/Psalm, **mypy**, Sorbet) plus tests. Compiled/analyzed languages (Go, Rust, Java, C#, TS via `tsc`, **Dart via `dart analyze`**) get N-hop contract checking from the compiler/analyzer itself. Declare only tools the project ALREADY has — verify-code runs commands, it never installs anything.

> **Test-less projects still get a floor.** When bootstrap finds no test/type-check tooling at all, `verify-code` falls back to a parse/compile check using only the language runtime — `ast.parse` for Python, `php -l`, `node --check` — which catches broken/unparseable code (not logic or N-hop breakage). Adding real tests/types upgrades the gate automatically on the next bootstrap.

### Linters as findings — `.audit/lint-cmd`

Separate from the pass/fail `verify-code`, bootstrap also detects the project's **static-analysis / lint tools** and writes them to `.audit/lint-cmd` (ESLint, PHPStan, Psalm, ruff, flake8, RuboCop, golangci-lint). `/audit all` and each category scan run these on the whole tree and **fold every reported issue into findings** in the matching category (ESLint `no-unused-vars` → dead-code, PHPStan type error → logic, RuboCop security cop → security, …) — deterministic, high-confidence findings alongside the LLM scan, deduped. Parity rule again: only tools the project already has; nothing is ever installed.

The end-of-turn Stop gate also runs these linters, but **scoped to just the changed files** (fast), and folds their issues into the block verdict — so new code must pass the project's own linters, not only the LLM review, before the turn can end.

Runs BEFORE the LLM rescan (cheap gate first), timeout `FCODE_VERIFY_TIMEOUT` (default 300s, timeout = fail). No file → no behavior change.

### Gate latency — how long the Stop gate makes you wait

The gate spawns a **headless Claude sub-instance** (`claude -p "/audit-rescan"`) and the main
session sits blocked until it returns, so its duration is felt directly. Measured on a
10-line Python diff with 5 planted issues (one sample each — treat as orders of magnitude,
not benchmarks):

| Setup | Wall clock | Result |
|---|---|---|
| v3.1.1 and earlier | 140s | 5 issues |
| **v3.1.2 gate-mode fast path** (default) | **91s** | same 3 CRITICALs; missed one MEDIUM |
| fast path + `FCODE_RESCAN_MODEL=sonnet` | 50s | **missed the SQL injection** |

The fast path is free: in gate mode the rescan now writes **only** `scan-issues.json` — the
one file the gate reads — and skips `open-issues.json`, `perspective.json`, both `render.py`
calls and the `report.md` paste. Those exist for a human reading the output; in gate mode
nobody reads it. The category sweep, blast-radius pass, linters and 5-Angle review are
unchanged, so nothing is judged less carefully — there are simply fewer round-trips.

**Knobs** (all optional; unset = current behavior):

| Env var | Default | Effect |
|---|---|---|
| `FCODE_RESCAN_MODEL` | unset → session model | `sonnet` / `haiku` for a faster, shallower scan |
| `FCODE_RESCAN_TIMEOUT` | 480 | ⚠️ a **ceiling, not a speed dial** — the gate fails CLOSED, so lowering it turns a slow scan into a *blocked turn*, not a fast one |
| `FCODE_VERIFY_TIMEOUT` | 300 | same caveat |
| `FCODE_BLOCK_MEDIUM` | unset | `1` → MEDIUM also blocks. Default: only CRITICAL/HIGH block; MEDIUM is saved to `.audit/escaped-issues.json` and picked up by `/audit fix` |
| `FCODE_HOOK_TIMEOUT` | 900 | must equal the Stop hook timeout in `settings.json`. A failed rescan (crash / timeout / unreadable verdict) is retried **once**, clamped to what is left of this budget (skipped under 120s) — never past it, which would fail open |

**Block counter and follow-up rescans.** Every block message ends with `block N/5 …` (and the unchanged-diff counter `n/3`) so the model knows how close the gate is to releasing. From the second block on, the rescan runs in *follow-up mode*: it re-checks the previous findings and sweeps only the files edited since (`.audit/.prev-issues.json`, `.followup-files`), instead of re-reviewing code it already cleared.

**Measure before tuning.** Every gate outcome appends `epoch|outcome|files|secs` to `.audit/gate.log` (`clean`, `cached-clean`, `block-findings`, `block-verify`, `block-rescan-crash`, `block-no-cli`, `escape-hardcap`, `escape-samediff`; last 500 lines). Count the blocks and the seconds there to see whether the stalls come from slow scans, repeated findings or crashes.

**Migrations.** When a diff touches a schema source, seed data or a data shape, the rescan reads `references/migrations.md` (schema / data / deploy-safety checks, each with a fixed severity). It applies to the rescan and `/audit fix` only — `/audit all` does not use it. It only applies the parity rule — a project with no migrations is never told to add them — and the skill never runs a migration or touches a database; unattended `/audit-fix-all` only writes plain additive migration files and marks everything else `⚠️ [?]`.

⛔ `FCODE_VERIFY_TIMEOUT` + `FCODE_RESCAN_TIMEOUT` must stay under the Stop hook's own
timeout in `settings.json` (900s). Raise them past it and the hook is SIGKILLed mid-run
before it can emit a block — the gate then fails **open**.

The cheapest speedup is not a flag: the gate fires **once per turn**, not per edit, and only
when source files changed. Batching related edits into one turn costs one scan; splitting
them across five turns costs five.

### Projects without git

The gate needs a baseline to diff "what changed this turn". If the project **is** a git repo it diffs against `HEAD`. If it is **not** under git, bootstrap creates a **private shadow repo** at `.audit/.shadow` (via the installed `git` CLI) — it never puts a `.git` in your project, never touches any history, and excludes `node_modules/`, `.venv/`, etc. The gate diffs against that shadow. Only if the `git` CLI itself is missing does the Stop gate fall back to doing nothing (fail-safe); `/audit all` and the per-edit `PostToolUse` grep still work regardless.

**Keeping the shadow from rotting.** A real repo shrinks its own diff because you commit; nobody commits for the shadow, so a baseline that stops advancing makes every file it ever saw stay "changed" — the scan set grows each turn, gets slower, times out, and never converges. Three things prevent that:

- The baseline advances on **every** turn the gate releases — a clean pass, and also the escape hatches (5 consecutive blocks while the model keeps editing, or 3 blocks on an unchanged diff). Releasing means accepting the state, so the findings are saved first: an escape writes them to `.audit/escaped-issues.json`, which `/audit fix` folds back into `findings/`. Without that they would be lost outright — a gate-mode rescan only writes `scan-issues.json`, and the next scan wipes it.
- One turn scans at most `FCODE_MAX_DIFF_FILES` files (default **40**), most-recently-modified first. Shadow projects only — a real repo has no advanceable baseline, so a cap there would starve the rest of the diff instead of deferring it. The remainder is parked in `.audit/.changed-files-deferred` — deferred, never silently accepted: the baseline only advances over what was actually scanned, so a large backlog drains a slice per turn until the diff is tight again.
- The shadow prunes itself (`git gc` every 25th advance), and is deleted outright once the project gains real git.

Deleting `.audit/.shadow` is always safe — the next turn re-baselines from the current tree.

Open a Go/Rust/Java/anything project that has no `.audit/` — every audit hook stays silent.

> **Important caveats**:
> - Hooks are scoped to the **session's project root** (`$CLAUDE_PROJECT_DIR`), not to the path of the file being edited. To enforce in project X, open a Claude Code session **rooted at X**.
> - Hooks inject **instructions** for the agent to self-check; they are not AST-level lints. Clear rules (no float for money, no SQL string concat, no MD5) get followed reliably; subjective rules (function ≤ 30 lines, naming) depend on agent judgment.

## Per-project override

A project's own `RULES-CODE-QUALITY.md` (if present at the project root) **takes priority** over `~/.claude/RULES-CODE-QUALITY.md` — useful for stack-specific rules.

Every audit flow also loads the project's own agent rules and skills — `CLAUDE.md` (root and nested), `.claude/skills/`, `AGENTS.md`, `GEMINI.md`, `.cursorrules`, `.cursor/rules/`, `.github/copilot-instructions.md`, … — and **the project wins** where they disagree: what the project allows is not a finding, what it requires is. Two things stay fixed regardless: the audit mechanics (report-only, Bug rule, output format, Stop gate) and the security floor (no hardcoded secrets, parameterized SQL, password hashing, input validation, SSRF guards). Details: `bundle/skills/audit/references/project-context.md`. When two project files disagree and neither is more specific, the audit does not guess — it raises a `[?]` decision quoting both.

> ⚠️ **Name clash:** if a project has its own skill named `audit`, `audit-rescan`, `audit-fix-all` or `audit-score` in `.claude/skills/`, `/audit…` may run that one instead of this bundle's (Claude Code decides which wins). Rename the project skill to avoid it.

## No hardcoded values

RULE 6 → *No hardcoded values* gives each kind a fixed severity: secret 🔴 CRITICAL (security) · env-specific URL/host/port/path/ID 🟡 HIGH · literal duplicating an existing constant/config/theme/i18n key 🟡 HIGH · unnamed magic number 🔵 MEDIUM. Parity applies — no i18n or theme in the project → inline text/colors are not findings. `/audit-rescan` checks new hardcoded values on every diff.

## Layout of this repo

```
Fcode-Quality-Agent-Claude/
├── fcode-agent.sh                  ← installer entry (orchestrator)
├── lib/                            ← installer modules (ui, fs, install, uninstall)
├── scripts/merge_hooks.py          ← settings.json hook merge/remove/count
├── README.md
└── bundle/                         ← copied to ~/.claude/
    ├── RULES-CODE-QUALITY.md                    ← universal principles (auto-loaded)
    ├── RULES-examples.md           ← stack-specific code samples (read on demand)
    ├── settings.json               ← hooks tagged with FCODE_QUALITY_MARKER (atomic replace)
    └── skills/
        ├── audit/{SKILL.md, scripts/render.py, references/*}
        ├── audit-fix-all/SKILL.md
        ├── audit-rescan/SKILL.md
        └── audit-score/{SKILL.md, references/{weights.md, schemas.md}}
```

Per-project `.audit/` skeleton (created on first `/audit` call):

```
<project>/
├── .audit/
│   ├── README.md
│   ├── audit-score-history.md
│   └── findings/.gitkeep
├── .gitignore         ← .audit/ + .claude/ appended
└── .claudeignore      ← .audit/ + .claude/ appended
```

## Reinstall / update

Re-run `./fcode-agent.sh`. Idempotent:

- Unchanged files → skipped
- Modified bundled files (skills, references) → updated
- User-modified `RULES-CODE-QUALITY.md` → preserved with a warning (never overwritten by default)
- Hooks → **atomically replaced** by marker (no accumulation between versions)
- `permissions.allow` → unioned (no duplicates); invalid legacy grants installed by ≤ v3.1.0 (`Write(...)` / `MultiEdit(...)` path rules) are dropped

To force-update `RULES-CODE-QUALITY.md` (e.g. when upgrading to a bundled version that adds rules):

```bash
./fcode-agent.sh --force            # overwrite ~/.claude/RULES-CODE-QUALITY.md
./fcode-agent.sh --dry-run --force  # preview
```

`--force` only affects `RULES-CODE-QUALITY.md` — custom hook entries, plugins, and other settings are still preserved.

## Uninstall

```bash
./fcode-agent.sh --uninstall
./fcode-agent.sh --dry-run --uninstall   # preview
```

Removes:
- The 4 skill folders from `~/.claude/skills/`
- All `FCODE_QUALITY_MARKER` hook blocks from `~/.claude/settings.json`

Leaves untouched:
- `~/.claude/RULES-CODE-QUALITY.md` (your edits may be valuable)
- `~/.claude/settings.json` non-FCode content (other plugins, permissions, etc.)
- Any project's `.audit/` (your findings)

Clean those manually if you want a fully blank slate.

## Requirements

| Tool | Why |
|---|---|
| `bash` ≥ 4 | runs `fcode-agent.sh` |
| `python3` ≥ 3.6 | runs `render.py` and the JSON merger inside the installer |
| `git` | only for `/audit-rescan` to detect changed files |

## Version

**v3.1.2** — Stop-gate latency. The headless rescan now takes a **gate-mode fast path**: it writes only `scan-issues.json` and skips the human-facing rendering (`open-issues.json`, `perspective.json`, both `render.py` calls, the `report.md` paste) that nothing reads when the gate spawned it — measured 140s → 91s on a small diff, with the review itself unchanged. New `FCODE_RESCAN_MODEL` env var to trade scan depth for speed. The gate's block message now falls back through `summary`/`short` when a scan writes a synonym instead of `description`, so a finding can never arrive with no explanation.

**v3.1.1** — Fixed the startup warnings Claude Code prints for path-scoped `Write(...)` / `MultiEdit(...)` permission rules. Only `Edit(path)` is matched by file permission checks, and it already covers every file-editing tool, so the bundle now grants `Read(.claude/**)`, `Edit(.claude/**)`, `Read(.audit/**)`, `Edit(.audit/**)` only. Installing (or uninstalling) also purges the four legacy grants from an existing `~/.claude/settings.json`.

**Unreleased (hardening)** — Two full adversarial reviews with per-finding verification. Closed Stop-gate fail-open paths (fails CLOSED on rescan crash/timeout; symmetric uninstall that keeps the user's own permissions; escape-counter fixes). Added a **parse-check `verify-code` fallback** for test-less projects and stack support for **Flutter/Dart, Electron security, Svelte/Astro**.

**v3.1.0** — Bug rule guard system added. The audit suite now provably refuses to propose features the project lacks (4 guard layers + 2 backstops). RULES-CODE-QUALITY.md STEP 3 scope clarified: "New Feature workflow" applies only when user explicitly requests a feature, never to `/audit fix` or `/audit-fix-all`.

**v3.0.0** — FCode Quality rebrand. Removed per-project installer path (auto-bootstrap on first call instead). Marker is `FCODE_QUALITY_MARKER`. No legacy migration code — clean slate.
