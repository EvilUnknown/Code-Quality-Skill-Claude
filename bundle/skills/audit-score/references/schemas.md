# JSON schemas for `audit-score`

Schemas for state files written by the `audit-score` skill, then consumed by `render.py`.

## `.audit/score.json` — main score snapshot

```json
{
  "date": "YYYY-MM-DD",
  "project": "project-name",
  "overall": 7.2,
  "grade": "C",
  "applied": "10/12 (testing, staging N/A)",
  "categories": [
    {"name": "security",  "score": 3.5},
    {"name": "logic",     "score": 8.0},
    {"name": "testing",   "status": "na"},
    {"name": "dead-code", "score": 9.5}
  ]
}
```

Field rules:
- Each category entry has either `"score": <0..10>` OR `"status": "na"` (mutually exclusive)
- `applied` is a free-text count like `"10/12 (testing, monitoring N/A)"`
- `overall` is the weighted average of applicable categories (N/A excluded, weights redistributed)
- `grade` is the letter from `references/weights.md` thresholds (S/A/B/C/D/F)

Render: `python3 "$HOME/.claude/skills/audit/scripts/render.py" score`

## `.audit/open-issues.json` — CRITICAL + HIGH only (for score view)

```json
{"issues": [
  {"severity": "CRITICAL", "category": "Security",
   "description": "SQL injection via raw query", "file": "user.py:24"}
]}
```

Render: `python3 "$HOME/.claude/skills/audit/scripts/render.py" open-issues`

## `.audit/needs-decision.json` — items marked `[?]`

```json
{"items": [
  {"category": "Security", "issue": "Stat forms lack nonce verification",
   "decide": "Intentional [~] (GET-only read form)  |  Fix [!]"}
]}
```

Render: `python3 "$HOME/.claude/skills/audit/scripts/render.py" needs-decision`

## `.audit/score-history.json` — append-only history

```json
{"entries": [
  {"date": "2026-03-20", "score": 5.8, "delta": null, "note": "Initial scan"},
  {"date": "2026-03-21", "score": 6.3, "delta": 0.5,  "note": "Fixed SQL injection"},
  {"date": "2026-03-22", "score": 6.8, "delta": 0.5,  "note": "Fixed error handling"}
]}
```

Field rules:
- `delta` is `null` on the first entry, positive/negative float thereafter
- `note` is a one-line summary of what changed since the last entry
- **MUST** read existing file first, append a NEW entry, then rewrite the whole file — never overwrite blindly

Render: `python3 "$HOME/.claude/skills/audit/scripts/render.py" score-history`
