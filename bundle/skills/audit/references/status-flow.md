# `/audit status` — progress + safety check

Produce a status snapshot from the per-project **`.audit/findings/<category>.md`** files and prior scan outputs under `.audit/` — NOT from the read-only rule library. A category with no recorded findings is `clean`/`na`; never fabricate counts. If `/audit all` has never run, say so instead of inventing numbers.

## 1. Status table

⛔ **Count OPEN issues only** — an open issue is a line marked `[!]` in `findings/<category>.md`. `[x]` (fixed), `[~]` (intentional) and `[?]` (needs decision) are NOT open and must NOT be added to the critical/high/medium counts. Count deterministically, do not eyeball; e.g. per category:
```bash
grep -c '^- \[!\]' .audit/findings/<category>.md 2>/dev/null   # 0 → status "clean"
```
A category whose findings file has only `[x]`/`[~]` items is **`clean`** (all counts 0), even though `/audit all` once reported issues there. Never carry over an old scan's count after the items were fixed.

Write `.audit/status.json` via Bash heredoc:

```json
{
  "date": "YYYY-MM-DD",
  "categories": [
    {"name": "security",  "status": "issues", "critical": 3, "high": 2, "medium": 1},
    {"name": "testing",   "status": "na"},
    {"name": "dead-code", "status": "clean",  "critical": 0, "high": 0, "medium": 0}
  ]
}
```

`status`: `issues` | `clean` | `na`.

Render: `python3 .claude/skills/audit/scripts/render.py status` → paste `report.md`.

## 2. Open issues

Write `.audit/open-issues.json`:

```json
{"issues": [
  {"severity": "CRITICAL|HIGH|MEDIUM", "category": "Security",
   "description": "SQL injection via raw query", "file": "uninstall.php:24"}
]}
```

`file`: only the FIRST file if multiple files affected.

Render: `python3 .claude/skills/audit/scripts/render.py open-issues` → paste.

## 3. Needs decision

Skip if no `[?]` items.

Write `.audit/needs-decision.json`:

```json
{"items": [
  {"category": "Security", "issue": "REST API open to subscribers",
   "decide": "Intentional [~] or restrict [!]"}
]}
```

Render: `python3 .claude/skills/audit/scripts/render.py needs-decision` → paste.

## 4. Summary line

After all renders, output one line:

```
▶ Next: <severity> <category> — <description>
✅ Safe to add feature   — or —   ❌ NO — fix 🔴/🟡 first
```
