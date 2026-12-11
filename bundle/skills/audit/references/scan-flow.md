# Per-category scan flow

Shared procedure for any single category scan: `security`, `logic`, `duplicate`, `dead-code`, `consistency`, `testing`, `staging`, `monitoring`, `performance`, `error-handling`, `readability`.

## Step 0 — Bootstrap if needed

**Before any scan**, ensure the project's `.audit/` skeleton exists:

```bash
[ -d .audit ] || python3 "$HOME/.claude/skills/audit/scripts/render.py" bootstrap
```

This creates the full structure (`.audit/README.md`, `.audit/audit-score-history.md`, `.audit/findings/.gitkeep`, and appends `.audit/`/`.claude/` to `.gitignore`/`.claudeignore`) — same as `install.sh /path/to/project` would. Idempotent, safe to call every time.

## Steps

1. **Read the rule reference** — `references/<category>.md` (relative to SKILL.md, lives in `~/.claude/skills/audit/references/`)
1a. **Load project context** — the project's `CLAUDE.md`, `AGENTS.md`, `.claude/skills/`, other agents' rule files, per `references/project-context.md`. Project rules override the category reference wherever they disagree.
1b. **Run the project's linters** — if `.audit/lint-cmd` exists, run it (`bash .audit/lint-cmd 2>&1`) and fold any reported issue that maps to **this category** into findings (ESLint `no-unused-vars`→dead-code, `complexity`→readability; PHPStan/Psalm→logic/error-handling; RuboCop security cops→security; …). Deterministic, high-confidence — dedup against the LLM scan. If the output is very long, itemize this category's issues and note the untruncated total (no silent caps). Parity rule: only tools already in the project; never propose installing one.
2. **Scan the codebase** for that category's checks. **Skip hidden files/folders** (any path component starting with a dot) **EXCEPT `.env*` and `.github/`**, which stay auditable. So `.audit/`, `.claude/`, `.git/`, `.vscode/`, `.venv/`, `.idea/`, … are skipped; `.env*` (committed secrets) and `.github/` (CI security) are still scanned.
3. **Per file** — apply the 5-Angle review (see `perspective.md`):
   - Write `.audit/perspective.json` via Bash heredoc
   - Run `python3 .claude/skills/audit/scripts/render.py perspective`
   - Read `.audit/report.md` and paste into response code block
4. **After scanning all files** — write findings to `.audit/scan-issues.json`:
   ```json
   {
     "category": "<category>",
     "date": "YYYY-MM-DD",
     "issues": [
       {
         "severity": "CRITICAL|HIGH|MEDIUM",
         "category": "<Category>",
         "file": "file.ext:line",
         "description": "One-line description",
         "why": "Why this is a problem",
         "fix": "How to fix it"
       }
     ],
     "decisions": [
       {
         "file": "file.ext:line",
         "question": "Intentional or bug?",
         "options": "Intentional [~]  |  Fix [!]"
       }
     ]
   }
   ```
5. **Persist to `.audit/findings/<category>.md`** — this is the DURABLE per-project state that `/audit fix`, `/audit-fix-all`, and `/audit status` read. `scan-issues.json` is only a transient render buffer (it gets overwritten by the next category); the findings file is what survives. Append one line per open issue, using the `[!]` marker:
   ```
   - [!] `file.ext:line` — <one-line description>
   ```
   ⛔ Do NOT skip this. A finding shown on screen but not written here is LOST — the next `/audit fix` will see nothing to fix.
6. **Render** — `python3 .claude/skills/audit/scripts/render.py issues`
7. **Display** — read `.audit/report.md` and paste content into response code block

If nothing found → output one line: `✅ <CATEGORY> — clean` (skip rendering), and leave `findings/<category>.md` empty.

## Verification before adding any issue

- **Does the target feature/file/class already exist in the codebase?** If NO → drop the check silently; do NOT add a finding. The audit only reports BUGS in existing code; it never proposes features the project lacks. See "Bug rule — NEVER suggest new features" in `SKILL.md` for the rule and examples.
- **Extend vs Fix** (the partial-presence trap): even when a feature partially exists, only report bugs in artifacts that ALREADY exist; never report "this feature has fewer instances than I expected".

  | Situation | Verdict |
  |---|---|
  | 1 test file exists, but `getUser()` has no test | ❌ drop — adding a missing test is **extend**, not **fix** |
  | 1 test file exists and has `.only` left in | ✅ report — bug in an existing artifact |
  | CI exists with build step but no test step | ❌ drop — adding a step is **extend** |
  | CI exists and skips test step on `main` only | ✅ report — existing step is misconfigured |
  | 3 endpoints exist, only 1 has rate limiter applied | ✅ report — inconsistent application of an EXISTING tool (the rate limiter is installed) |
  | 0 endpoints have rate limiter and no rate limiter package installed | ❌ drop — installing the package is **extend** |
  | `AppException` defined; some files still throw `new Error()` | ✅ report — inconsistent use of EXISTING class |
  | `AppException` not defined anywhere | ❌ drop — creating the class is **extend** |
  | DB migration file exists but `down()` method is empty | ✅ report — existing artifact is incomplete/broken |
  | No DB migration files at all | ❌ drop — creating migrations is **extend** |
  | `/health` exists but doesn't check DB connection | ✅ report — existing endpoint is incomplete |
  | No `/health` endpoint anywhere | ❌ drop — creating one is **extend** |

  Quick test: "Is there a concrete file/line/config I can point at that is wrong?" YES → report. NO (the wrongness is just absence) → drop.

  > **Diff / rescan exception — companion-artifact parity.** The "drop missing test" rows above are about **pre-existing** code in a full audit. When reviewing a **diff** (`/audit-rescan`), code the diff *introduces or changes* must keep parity with conventions the project **already has**: if the project has a test suite, newly **added** code needs a test, **modified** code needs its test updated, **deleted** code needs its test removed — those ARE findings. Still gated on existence: if the project has no test suite at all, adding code without a test is NOT a finding. Same shape for `AppException`, structured logging, validation, migrations, `.env.example`. See `audit-rescan/SKILL.md` → "Companion-artifact parity".

- Is this definitely wrong, or could it be intentional?
- Is there context elsewhere in the codebase that makes this correct?
- Confidence: HIGH → `[!]`, MEDIUM/LOW → `[?]` with explanation

## Skip rules per category

| Category | Skip when |
|---|---|
| testing | no test files AND no test framework in deps |
| monitoring | no monitoring SDK in deps (sentry/bugsnag/datadog) |
| staging | no CI/CD config files |
| performance | no DB/ORM AND no list endpoints AND no frontend |

## Item-level skips (within any scan)

Mobile / Frontend / Backend / DB / File upload / Queue / Multi-tenant — skip checks for features that don't exist in the project.

## ⛔ Gate — do NOT move to next category until

- [ ] Wrote `scan-issues.json` via Bash heredoc
- [ ] **Persisted every open issue to `.audit/findings/<category>.md` with `[!]` markers** (durable state; not just scan-issues.json)
- [ ] Ran `render.py issues`
- [ ] Read `report.md` and pasted into response
- [ ] Did NOT modify any source file in this step

## ⚠️ Audit rule — REPORT ONLY

When scanning: find issues → report → STOP. Do NOT fix, refactor, or rename anything. The only files you may write to are inside the project's `.audit/` directory (per-project state). The global `~/.claude/skills/audit/references/<category>.md` are READ-ONLY rule library.

Fixing happens only via `/audit fix` or `/audit-fix-all`.
