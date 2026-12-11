# `/audit fix` — fix one issue

Find the highest-priority `[!]` item across all `.audit/findings/<category>.md` files (per-project state) and fix exactly that one.

## First: reclaim escaped findings

If `.audit/escaped-issues.json` exists, the Stop gate released a turn with those findings unresolved (its escape hatch fired so the session would not be trapped). They are real and unfixed, and nothing else will fold them in. Append each to the matching `findings/<category>.md` as `[!]` — deduping against what is already tracked — then **delete `escaped-issues.json`**. Only after that, pick the highest-priority item below.

## Priority order

```
1–3:   🔴/🟡/🔵 Security
4–6:   🔴/🟡/🔵 Logic
7–9:   🔴/🟡/🔵 Performance
10–12: 🔴/🟡/🔵 Error Handling
13–15: 🔴/🟡/🔵 Testing
16–18: 🔴/🟡/🔵 Staging
19–21: 🔴/🟡/🔵 Monitoring
22–24: 🔴/🟡/🔵 Duplicate
25–27: 🔴/🟡/🔵 Dead Code
28–30: 🔴/🟡/🔵 Consistency
31–33: 🔴/🟡/🔵 Readability
```

## Pre-fix snapshot

Before touching code, note for the affected file(s):

- Imports in use
- Function signatures (must not change)
- API response format (must not change)
- Async chains and `await` positions
- Existing error handling

## Before/after check — baseline + reproduce

A fix is only proven when the bug is shown **before** and gone **after**. Do both steps before editing the code.

**1. Baseline.** If `.audit/verify-code` exists, run it now — before any edit — and record the result:

```bash
[ -s .audit/verify-code ] && { bash .audit/verify-code > .audit/verify-baseline.log 2>&1; echo "verify-exit=$?"; }
```

Write `.audit/verify-baseline.json`: `{"date": "YYYY-MM-DD", "exit": 0, "failing": ["<test/check id>", …]}`. If the baseline is already red, those failures are **pre-existing** — they are not caused by the fix and are not a regression.

**2. Reproduce.** Show the bug happening, picking the first that applies:

- **Project has a test suite** → write a test that exercises the reported bug and run it: it must **FAIL** now. It ships with the fix and does not count toward the 2-file / 50-line cap.
- **No test suite** → write a throwaway repro (script, CLI call, `curl`, …) under `.audit/repro/` and run it: it must show the wrong behaviour now. Do NOT add it to the project — writing a project's first tests is *extend*, not *fix*.
- **Not reproducible by execution** → `repro: "na — <reason>"`. Expected for static findings (Readability, Dead Code, Duplicate, Consistency, hardcoded values/secrets), where the rescan no longer flagging it is the after-check. Also allowed for runtime bugs that genuinely cannot be triggered locally (race, prod-only data) — say why.

If a runtime bug (Security, Logic, Performance, Error Handling) was expected to reproduce but the repro **passes** before the fix → the finding may be wrong. Do NOT fix; mark it `⚠️ [?]` with `"could not reproduce: <what was tried>"`.

**3. After the fix**, re-run both:

- The repro must now **PASS** (bad behaviour gone). Still failing → the fix is wrong; do not mark `[x]`.
- `verify-code` must show **no failure that is not in `verify-baseline.json`**. A new failure → `regression: "fail"`, fix it before finishing.

Delete `.audit/repro/` once the after-check passes.

## Fix rule — minimum viable change

- Fix ONLY the reported issue
- Do NOT refactor, rename, or improve surrounding code
- If you spot another problem → add to the relevant `.audit/findings/<category>.md` and address in the next run
- Max 50 lines changed across max 2 files
- **No AI attribution** in anything you write for the fix — no `Co-Authored-By`, "Generated with …", or model/AI name in commits, PRs, comments or reports (see RULES-CODE-QUALITY.md → NO AI ATTRIBUTION)
- **Migration exception** — when the fix changes schema or data shape, the new migration/seed *file* does not count toward the 2-file / 50-line cap (it must ship with the code change). Read `references/migrations.md` first. Create the file only; **never run it** against a real DB. Here (a human is present) any migration the fix needs may be written; unattended `/audit-fix-all` is limited to plain additive ones. If the fix cannot be done safely without live schema state, mark it `[?]` and stop.

## Hooks (automatic)

- **Per-edit gate** — the `PostToolUse` hook greps each Write/Edit for high-confidence mechanical violations (hardcoded secrets, debug/dump statements, weak md5/sha1) and blocks on a hit.
- **End-of-turn gate** — the `Stop` hook runs `.audit/verify-code` (if declared) + `/audit-rescan` over the diff and blocks the turn while any CRITICAL/HIGH finding is unresolved (MEDIUM too with `FCODE_BLOCK_MEDIUM=1`).

If a hook blocks → fix immediately, then continue.

## Update findings tracker (silently)

Mark item fixed in `.audit/findings/<category>.md` (per-project state, NOT the global rule reference):

```
- [x] `file:line` — description — FIXED YYYY-MM-DD
```

## Report

Write `.audit/fix-summary.json`:

```json
{
  "what": "🟡 Logic — missing is_array() before $team[group]",
  "location": "national-standings-tables.php:59",
  "how": "Added is_array() guard before foreach loop",
  "repro": "pass — tests/StandingsTest.php::testNonArrayGroup red → green",
  "regression": "pass|fail|na",
  "quality": "pass|fail|na",
  "remaining": "🔴 0   🟡 4   🔵 8   ⚠️ 2",
  "next": "🟡 Performance — count_chunks() glob per chunk"
}
```

⚠️ `what`, `location`, `how` are 3 separate fields — do NOT merge.

- `repro` — `"<pass|fail|na> — <evidence>"`: `pass` = failed before the fix and passes after; `fail` = still failing after; `na` = not reproducible by execution, with the reason (see **Before/after check**).
- `regression` — `pass` = `verify-code` has no failure beyond `verify-baseline.json`; `na` = no `verify-code`.

For an item marked `[~]` intentional (not actually fixed), still write all 8 fields with `repro: "na"`, `regression: "na"`, `quality: "na"`, and `how` explaining why it's intentional.

Render: `python3 .claude/skills/audit/scripts/render.py fix-summary` → paste `report.md`.

⛔ Do NOT end the command until `report.md` is displayed.
