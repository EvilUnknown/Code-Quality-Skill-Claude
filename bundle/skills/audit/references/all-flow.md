# `/audit all` — full sweep

Run every applicable category scan, then a summary table.

## Order

```
security → logic → performance → error-handling → testing
        → staging → monitoring → duplicate → dead-code → consistency
        → readability
```

Skip categories marked N/A by the auto-detect rules in `scan-flow.md`.

## Step 0 — deterministic tools (once, before the category sweep)

The project's own tools are the deterministic backbone of an otherwise LLM-driven sweep. Run them first and fold their output into findings.

**(a) verify-code — pass/fail gate.** If `.audit/verify-code` exists:

```bash
[ -s .audit/verify-code ] && { bash .audit/verify-code; echo "verify-exit=$?"; }
```
- **Exit non-zero** → the project's build/tests are RED. That is a **bug in an existing artifact** (Bug rule: a red suite is reportable; a *missing* suite is not). Add ONE finding to the **testing** category — `severity` HIGH, `file` = the first failing test/file if identifiable (else `verify-code`), `description` = "project verify-code fails: <first error line>".
- **Exit 0 / no file** → nothing to add.

**(b) lint-cmd — the project's linters/analyzers (ESLint, PHPStan, Psalm, ruff, flake8, RuboCop, golangci-lint, …).** If `.audit/lint-cmd` exists:

```bash
[ -s .audit/lint-cmd ] && { ISS=$(bash .audit/lint-cmd 2>&1 | grep -E ':[0-9]+:'); T=$(printf '%s\n' "$ISS" | grep -c .); printf '%s\n' "$ISS" | head -800; [ "$T" -gt 800 ] && echo "[lint: $T issue lines total — $((T-800)) beyond the first 800 shown]"; }
```
- Turn **each** reported issue (`file:line: message`) into a finding in the **matching category**, e.g. ESLint `no-unused-vars` → `dead-code`; `complexity`/unreachable → `readability`; PHPStan/Psalm type or arg errors → `logic` / `error-handling`; RuboCop security cops → `security`. Severity from the tool's level (error → HIGH, warning → MEDIUM).
- **Never drop silently** (RULES: no silent caps). If the output was truncated, add ONE finding to `consistency` noting "N more linter issues not itemized — run `.audit/lint-cmd` for the full list", and still itemize what is shown.
- These are deterministic, high-confidence findings — record them **alongside** the LLM scan, deduping against what the LLM finds and against `.audit/findings/`.
- **Parity rule**: only tools the project already has appear in `lint-cmd`; never propose installing a linter. No file → skip.

Do NOT fix anything here — audit is report-only. Together these catch what per-file LLM scanning misses (transitive breakage + established-tool rules).

## Per-category procedure

For each category in order, follow `scan-flow.md` exactly — **but SKIP its step 1b (per-category lint-cmd run)**: Step 0(b) above already ran `lint-cmd` whole-tree once, so re-running it per category just repeats the same slow analysis 11×. Fold the Step-0(b) lint output into the matching categories instead.

1. Read `references/<category>.md`
2. Scan codebase
3. Per file → 5-angle review (`perspective.md`)
4. Write `scan-issues.json`, **persist every open issue to `.audit/findings/<category>.md` with `[!]` markers**, render → paste

⛔ Do NOT shorten the procedure even if context is long.

⛔ Gate before next category:

- [ ] Wrote `scan-issues.json` via Bash heredoc
- [ ] **Persisted findings to `.audit/findings/<category>.md`** (durable state `/audit fix` + `/audit status` read — a finding only shown, not written here, is LOST)
- [ ] Ran `render.py issues` and pasted `report.md`
- [ ] Did NOT modify any source file

## Final summary

After every category is done, write `.audit/all-summary.json`:

```json
{
  "date": "YYYY-MM-DD",
  "needs_decision": 0,
  "categories": [
    {"name": "security",  "status": "issues", "critical": 3, "high": 2, "medium": 1, "top_finding": "SQL injection via raw query"},
    {"name": "dead-code", "status": "clean",  "critical": 0, "high": 0, "medium": 0, "top_finding": ""},
    {"name": "testing",   "status": "na",     "top_finding": ""}
  ]
}
```

Every one of the 11 categories must have an entry in `categories` — even a skipped one, as `{"name": "<cat>", "status": "na"}`. A category with NO entry counts as unscanned.

Render: `python3 .claude/skills/audit/scripts/render.py all-summary` → paste `report.md`.

⛔ Do NOT hand-render the summary table — must use the script.

⛔ **Coverage guard**: if the rendered summary prints `⛔ NOT SCANNED — … categories missing`, the sweep is INCOMPLETE. Go back and scan the listed categories (or legitimately mark them `"na"`), re-render, and only then present the summary. Never present a summary that still shows NOT SCANNED.
