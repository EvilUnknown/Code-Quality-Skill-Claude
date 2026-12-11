#!/usr/bin/env python3
"""
render.py — Render audit tables, write to .audit/report.md
Usage: python3 .claude/skills/audit/scripts/render.py <command>
Commands: bootstrap, write-json <file>, status, open-issues, needs-decision,
          all-summary, fix-summary, score, complete-summary, score-history,
          issues, gate, perspective
Output: .audit/report.md  (Claude reads and displays this)
"""
import sys, json, os, shutil, unicodedata
from pathlib import Path

# Resolve `.audit/` against the project root. Hooks that invoke this script
# set CLAUDE_PROJECT_DIR; honoring it keeps render.py consistent with the
# hook layer instead of silently following CWD when invoked from elsewhere.
# Falls back to CWD so manual `python3 render.py …` from a project root
# (the documented usage) still works unchanged.
PROJECT_ROOT = Path(os.environ.get('CLAUDE_PROJECT_DIR') or '.').resolve()
AUDIT_DIR = PROJECT_ROOT / '.audit'
_lines = []

# ── Terminal-adaptive width helpers ──────────────────────────────────────────
def term_width(default=160):
    """Detect terminal columns, fallback to default. Clamp to a reasonable range
    so very narrow terminals (<80) wrap predictably and very wide terminals
    (>220) do not waste space producing absurd cells.

    Resolution order:
      1) AUDIT_TABLE_WIDTH env var (override for tests / CI)
      2) shutil.get_terminal_size — honors $COLUMNS, then ioctl(stdout)
      3) ioctl(stdin / stderr) as fallback when stdout is not a TTY
      4) The function-level default (160 — readable for full descriptions
         on most modern terminals; subprocess context without TTY also benefits)"""
    cols = None
    env = os.environ.get("AUDIT_TABLE_WIDTH")
    if env and env.isdigit():
        return max(80, min(int(env), 220))

    try:
        cols = shutil.get_terminal_size((default, 24)).columns
    except Exception:
        cols = None

    # If stdout is not a TTY, shutil falls back to default. Try probing other FDs.
    if not cols or cols == default:
        for fd in (sys.stderr, sys.stdin):
            try:
                if hasattr(fd, "fileno"):
                    size = os.get_terminal_size(fd.fileno())
                    if size.columns and size.columns > 40:
                        cols = size.columns
                        break
            except Exception:
                continue

    if not cols:
        cols = default
    return max(80, min(cols, 220))

def wrap_text(text, width):
    """Word-wrap text to width visual columns. Returns list of lines.
    Long single words longer than width are hard-broken (no hyphenation).
    Empty/None input returns ['—']."""
    text = str(text or '').strip()
    if not text:
        return ['—']
    width = max(20, width)  # never wrap below 20 chars; nonsensical otherwise
    words = text.split()
    lines = []
    cur = ""
    for w in words:
        # Hard-break overlong tokens (URLs, identifiers, paths)
        while dw(w) > width:
            if cur:
                lines.append(cur)
                cur = ""
            chunk_chars = 0
            cut = ""
            for ch in w:
                if chunk_chars + dw(ch) > width:
                    break
                cut += ch
                chunk_chars += dw(ch)
            lines.append(cut)
            w = w[len(cut):]
        candidate = (cur + ' ' + w).strip() if cur else w
        if dw(candidate) > width:
            lines.append(cur)
            cur = w
        else:
            cur = candidate
    if cur:
        lines.append(cur)
    return lines or ['—']

def out(text=''):
    _lines.append(str(text))

def flush():
    report = AUDIT_DIR / 'report.md'
    # Single trailing newline; collapse multiple blank lines in body to at most one.
    body = '\n'.join(_lines)
    import re as _re
    body = _re.sub(r'\n{3,}', '\n\n', body).strip('\n')
    report.write_text(body + '\n', encoding='utf-8')

# ── Display width ────────────────────────────────────────────────────────────
def dw(text):
    """Terminal display width: emoji/CJK = 2 cols, everything else = 1.
    Handles ZWJ sequences and variation selectors correctly."""
    def w(c):
        cp = ord(c)
        # Zero-width: ZWJ, variation selectors, combining/format chars
        if cp == 0x200D: return 0                               # ZWJ
        if 0xFE00 <= cp <= 0xFE0F: return 0                    # variation selectors
        if 0xE0100 <= cp <= 0xE01EF: return 0                  # variation selectors supplement
        if unicodedata.category(c) in ('Mn', 'Me', 'Cf'): return 0
        if cp >= 0x1F000: return 2                             # emoji
        if 0x4E00 <= cp <= 0x9FFF: return 2                   # CJK
        try:
            eaw = unicodedata.east_asian_width(c)
            return 2 if eaw in ('W', 'F') else 1
        except:
            return 1
    return sum(w(c) for c in str(text))

def safe_float(val, default=0.0):
    """Convert to float safely — returns default if empty, None, invalid, or non-finite.
    Non-finite (NaN, +inf, -inf) is treated as invalid because downstream code does
    `round()` and slicing which both blow up on infinity."""
    import math
    try:
        if val in (None, '', 'None'):
            return default
        f = float(val)
        return f if math.isfinite(f) else default
    except (ValueError, TypeError):
        return default

# ── Helpers ──────────────────────────────────────────────────────────────────
SEV_ORDER = ['CRITICAL', 'HIGH', 'MEDIUM']
SEV_EMOJI = {'CRITICAL': '🔴', 'HIGH': '🟡', 'MEDIUM': '🔵'}
# The 11 categories `/audit all` must cover. A category legitimately skipped as
# N/A still appears in all-summary.json (status "na"); one truly skipped is
# ABSENT — render_all_summary flags that so an LLM shortcut can't hide it.
ALL_CATEGORIES = ['security', 'logic', 'performance', 'error-handling', 'testing',
                  'staging', 'monitoring', 'duplicate', 'dead-code', 'consistency',
                  'readability']
# /audit-score adds architecture on top of the 11 → 12 weighted categories.
ALL_SCORE_CATEGORIES = ALL_CATEGORIES + ['architecture']

# ── Standard banner / divider ────────────────────────────────────────────────
def header(icon, title, subtitle="", char="─"):
    """Consistent banner across every render: `── <icon> <TITLE> — <subtitle> ──...──`.
    Width adapts to term_width(), padded with `char` on the right."""
    width = max(60, term_width() - 2)
    line = f"── {icon} {title.upper()}"
    if subtitle:
        line += f" — {subtitle}"
    line += " "
    fill_n = max(4, width - dw(line))
    return line + char * fill_n

def divider(char="─", margin=2):
    """Full-width horizontal rule (matches header width)."""
    width = max(60, term_width() - margin)
    return char * width

def sparkline(values, blocks="▁▂▃▄▅▆▇█"):
    """Render a sparkline for a list of numerics. Constant series → mid-block."""
    vals = [safe_float(v) for v in values]
    if not vals:
        return ""
    lo, hi = min(vals), max(vals)
    if hi == lo:
        return blocks[len(blocks) // 2] * len(vals)
    n = len(blocks) - 1
    return ''.join(blocks[round((v - lo) / (hi - lo) * n)] for v in vals)

def sev_emoji(s):
    return SEV_EMOJI.get(str(s).upper(), str(s))

def score_emoji(score):
    s = safe_float(score)
    if s >= 10: return '✨'
    if s >= 8:  return '🟢'
    if s >= 6:  return '🟡'
    if s >= 4:  return '🟠'
    return '🔴'

def grade_emoji(grade):
    return {'S': '✨', 'A': '🟢', 'B': '🟢', 'C': '🟡', 'D': '🟠', 'F': '🔴'}.get(str(grade).upper(), '')

# Single source of truth for the overall→grade mapping (weights.md documents the
# same bands). render_score derives the grade from `overall` rather than trusting
# whatever grade the LLM wrote, so the letter can't disagree with the number.
def derive_grade(overall):
    s = safe_float(overall)
    if s >= 10: return 'S'
    if s >= 9:  return 'A'
    if s >= 8:  return 'B'
    if s >= 7:  return 'C'
    if s >= 6:  return 'D'
    return 'F'

def render_field(label, value, width, label_w):
    """Left-labelled, word-wrapped field row — shared by the fix / complete summaries."""
    wrapped = wrap_text(value or '—', width - label_w - 4)
    out(f"  {label:<{label_w}}{wrapped[0]}")
    for line in wrapped[1:]:
        out(f"  {' ' * label_w}{line}")

def read_json(filename):
    p = AUDIT_DIR / filename
    if not p.exists():
        return {}
    try:
        data = json.loads(p.read_text(encoding='utf-8'))
    except (json.JSONDecodeError, OSError, UnicodeDecodeError) as ex:
        msg = f'could not read/parse {filename}: {ex}'
        # Write to report.md so the skill displays the error to the user…
        out(f'\n❌ {msg}')
        out(f'   Fix: check for unescaped quotes or special chars in the JSON')
        flush()
        # …and ALSO surface it on stderr so CI / shell pipelines see why we exited 1.
        print(f'render.py: {msg}', file=sys.stderr)
        sys.exit(1)
    # Coerce non-dict (null, list, string, number) to {} — every render expects
    # dict-shaped data with .get(), so a wrong-shape JSON would AttributeError.
    return data if isinstance(data, dict) else {}

# ── LIST 1: AUDIT STATUS — per-category status as compact list ─────────────
def render_status():
    data = read_json('status.json')
    cats = data.get('categories', [])
    out('\n' + header('📊', 'AUDIT STATUS', data.get('date', '')) + '\n')
    if not cats:
        out('  (no categories defined)\n')
        return
    totals = [0, 0, 0]  # critical, high, medium
    for c in cats:
        name = c.get('name', '')
        if c.get('status') == 'na':
            out(f"  ⚫ {name:<18}  N/A")
            continue
        cr, yy, bl = c.get('critical', 0) or 0, c.get('high', 0) or 0, c.get('medium', 0) or 0
        tt = cr + yy + bl
        for i, v in enumerate([cr, yy, bl]):
            totals[i] += v
        if tt == 0:
            out(f"  ✅ {name:<18}  clean")
        else:
            done = sev_emoji('CRITICAL' if cr else 'HIGH' if yy else 'MEDIUM')
            parts = []
            if cr: parts.append(f"🔴 {cr}")
            if yy: parts.append(f"🟡 {yy}")
            if bl: parts.append(f"🔵 {bl}")
            out(f"  {done} {name:<18}  {'  '.join(parts)}  ({tt} total)")
    out(f"\n  TOTAL              " + (f"🔴 {totals[0]}  🟡 {totals[1]}  🔵 {totals[2]}  ({sum(totals)} issues)" if sum(totals) else "✅ all clean"))
    out()

# ── CARDS 2: OPEN ISSUES — one card per issue, no truncation ───────────────
def render_open_issues():
    data = read_json('open-issues.json')
    issues = data.get('issues', [])
    if not issues:
        out('\n✅ No open issues')
        return
    width = max(60, term_width() - 2)
    out('\n' + header('🔴', 'OPEN ISSUES', f'{len(issues)} {"issue" if len(issues)==1 else "issues"}') + '\n')
    sorted_issues = sorted(
        issues,
        key=lambda x: SEV_ORDER.index(str(x.get('severity') or 'MEDIUM').upper())
            if str(x.get('severity') or '').upper() in SEV_ORDER else 99
    )
    for issue in sorted_issues:
        sev = str(issue.get('severity') or '').upper()
        emoji = sev_emoji(sev)
        cat = issue.get('category', '')
        file_ = str(issue.get('file', '')).split('+')[0].split(',')[0].strip()
        # Header line: emoji · severity · category · file
        parts = [f"{emoji}  {sev or 'ISSUE'}"]
        if cat: parts.append(cat)
        if file_: parts.append(file_)
        out("  " + "  ·  ".join(parts))
        # Description, wrapped, indented
        for line in wrap_text(issue.get('description', ''), width - 6):
            out(f"      {line}")
        out()

# ── CARDS 3: NEEDS DECISION — one card per item ────────────────────────────
def render_needs_decision():
    data = read_json('needs-decision.json')
    items = data.get('items', [])
    if not items:
        out('\n✅ No decisions needed')
        return
    width = max(60, term_width() - 2)
    out('\n' + header('⚠️ ', 'NEEDS YOUR DECISION', f'{len(items)} {"item" if len(items)==1 else "items"}') + '\n')
    for i, item in enumerate(items, 1):
        cat = item.get('category', '')
        issue = item.get('issue', '') or item.get('question', '')
        decide = item.get('decide', '') or item.get('options', '')
        out(f"  ⚠️  #{i}" + (f"  ·  {cat}" if cat else ''))
        for line in wrap_text(issue, width - 6):
            out(f"      {line}")
        if decide:
            wrapped = wrap_text(decide, width - 13)
            out(f"      Decide: {wrapped[0]}")
            for line in wrapped[1:]:
                out(f"              {line}")
        out()

# ── LIST 4: ALL SUMMARY — per-category summary, no box ─────────────────────
def render_all_summary():
    data = read_json('all-summary.json')
    cats = data.get('categories', [])
    width = max(60, term_width() - 2)
    out('\n' + header('📋', 'SCAN COMPLETE', data.get('date', '')) + '\n')
    total_r = total_y = total_b = 0
    for c in cats:
        name = c.get('name', '')
        # Resolve category status. If the JSON has an explicit "status" field
        # ("na" / "clean" / anything else), trust it. Otherwise derive from
        # the count fields — categories with critical/high/medium > 0 are 'open'.
        status = c.get('status')
        if status is None:
            counts = (c.get('critical') or 0) + (c.get('high') or 0) + (c.get('medium') or 0)
            status = 'open' if counts > 0 else 'clean'
        if status == 'na':
            out(f"  ⚫ {name:<18}  N/A")
            continue
        if status == 'clean':
            out(f"  ✅ {name:<18}  clean")
            continue
        cr = c.get('critical', 0) or 0
        yy = c.get('high', 0) or 0
        bl = c.get('medium', 0) or 0
        total_r += cr; total_y += yy; total_b += bl
        parts = []
        if cr: parts.append(f"🔴 {cr}")
        if yy: parts.append(f"🟡 {yy}")
        if bl: parts.append(f"🔵 {bl}")
        result = '  '.join(parts) if parts else '⚠️'
        done = sev_emoji('CRITICAL' if cr else 'HIGH' if yy else 'MEDIUM')
        # Header: emoji + name + counts
        out(f"  {done} {name:<18}  {result}")
        # Top finding wrapped on next line if present
        top = c.get('top_finding', '') or ''
        if top:
            for line in wrap_text(top, width - 6):
                out(f"      {line}")
    total_n = total_r + total_y + total_b
    ndec = data.get('needs_decision', 0)
    summary = ' '.join(filter(None, [
        f"🔴 {total_r}" if total_r else '',
        f"🟡 {total_y}" if total_y else '',
        f"🔵 {total_b}" if total_b else ''
    ])) or '✅'
    out(f"\n  TOTAL              {summary}  ({total_n} issues" + (f", {ndec} ⚠️ need decision" if ndec else "") + ")")

    # Coverage guard — deterministic: every category must appear in the summary
    # (with any status, including "na"). Absence means the sweep skipped it.
    present = {str(c.get('name', '')).lower() for c in cats}
    missing = [c for c in ALL_CATEGORIES if c not in present]
    if missing:
        out(f"\n  ⛔ NOT SCANNED — {len(missing)} categor{'y' if len(missing) == 1 else 'ies'} missing from this /audit all sweep:")
        out(f"      {', '.join(missing)}")
        out(f"      Every applicable category must be scanned. Go scan the missing one(s)")
        out(f"      (or mark them \"na\" in all-summary.json) — do NOT trust this summary yet.")

    out(f"\n  🔧 /audit fix\n  🤖 /audit-fix-all\n  📊 /audit-score\n")

# ── LIST 5: FIX SUMMARY ─────────────────────────────────────────────────────
def render_fix_summary():
    data = read_json('fix-summary.json')
    width = max(60, term_width() - 2)
    out('\n' + header('✅', 'FIXED') + '\n')
    label_w = 12
    def field(label, value):
        render_field(label, value, width, label_w)
    for key in ['What', 'Location', 'How', 'Repro', 'Regression', 'Quality']:
        field(f"{key}:", data.get(key.lower(), ''))
    out(f"  {'─' * 56}")
    field('Remaining:', data.get('remaining', ''))
    field('Next:',      data.get('next', ''))
    out()

# ── TABLE 6: SCORE ───────────────────────────────────────────────────────────
def render_score():
    data = read_json('score.json')
    cats = data.get('categories', [])
    overall = safe_float(data.get('overall', 0))
    # Derive the letter from the number — don't trust the LLM-written grade, which
    # can disagree with `overall` (e.g. overall 6.5 tagged 'C' when it is a 'D').
    grade = derive_grade(overall)
    has_any_score = any(c.get('status') != 'na' for c in cats)
    out('\n' + header('📊', 'QUALITY SCORE', f'{data.get("project","")}  {data.get("date","")}'.strip()) + '\n')
    if not has_any_score:
        out('  🏆 OVERALL  ⚫ N/A  Grade: ⚫ N/A — no applicable categories\n')
    else:
        out(f'  🏆 OVERALL  {grade_emoji(grade)} {overall} / 10   Grade: {grade_emoji(grade)} {grade}\n')

    # List per category — boxless, "name        score   bar"
    bar_w = 24
    name_w = 18
    for c in cats:
        name = c.get('name', '')
        if c.get('status') == 'na':
            out(f"  ⚫ {name:<{name_w}}  N/A")
        else:
            s = safe_float(c.get('score', 0))
            bar_filled = max(0, min(bar_w, round(s / 10 * bar_w)))   # clamp: out-of-range score can't draw a negative/over-wide bar
            bar = '█' * bar_filled + '░' * (bar_w - bar_filled)
            out(f"  {score_emoji(s)} {name:<{name_w}}  {s:>4}/10   {bar}")

    if has_any_score:
        bar_filled = max(0, min(bar_w, round(overall / 10 * bar_w)))
        bar = '█' * bar_filled + '░' * (bar_w - bar_filled)
        out(f"\n  {'─' * 60}")
        out(f"  {grade_emoji(grade)} {'OVERALL':<{name_w}}  {overall:>4}/10   {bar}")

    if data.get('applied'):
        out(f'\n  ⚫ Applied: {data["applied"]}')
    out('\n  Grades: ✨ S≥10  🟢 A≥9  🟢 B≥8  🟡 C≥7  🟠 D≥6  🔴 F<6')

    # Coverage guard — every one of the 12 weighted categories must appear (a
    # legitimately-skipped one as status "na"); an ABSENT category means the
    # overall was computed on an incomplete set and cannot be trusted.
    present = {str(c.get('name', '')).lower() for c in cats}
    missing = [c for c in ALL_SCORE_CATEGORIES if c not in present]
    if missing:
        out(f"\n  ⛔ INCOMPLETE SCORE — {len(missing)} categor{'y' if len(missing) == 1 else 'ies'} missing from the 12:")
        out(f"      {', '.join(missing)}")
        out(f"      Score every applicable category (mark absent ones \"na\") and")
        out(f"      re-render before trusting this grade.")

# ── LIST 7: COMPLETE SUMMARY ────────────────────────────────────────────────
def render_complete_summary():
    data = read_json('complete-summary.json')
    width = max(60, term_width() - 2)
    label_w = 14
    out('\n' + header('✅', 'FIX-ALL COMPLETE', data.get('date', '')) + '\n')
    def field(label, value):
        render_field(label, value, width, label_w)
    field('Fixed:',        f"{data.get('fixed',0)} issues across {data.get('files_modified',0)} files")
    field('Intentional:',  f"{data.get('intentional',0)} items marked [~] (reviewed, not bugs)")
    lint = data.get('lint_pass', True)
    field('Syntax check:', f"{'✅' if lint else '❌'} All modified files pass lint")
    out(f"  {'─' * 56}")
    cr  = data.get('remaining_critical', 0)
    yy  = data.get('remaining_high',     0)
    bl  = data.get('remaining_medium',   0)
    nd  = data.get('needs_decision',     0)
    rem_parts = [f"🔴 {cr}", f"🟡 {yy}", f"🔵 {bl}"]
    if nd: rem_parts.append(f"⚠️ {nd} need your decision")
    rem = '   '.join(rem_parts) if (cr or yy or bl or nd) else '✅ all resolved'
    field('Remaining:', rem)
    out()

# ── TABLE 8: SCORE HISTORY — sparkline + per-entry trend ────────────────────
def render_score_history():
    data = read_json('score-history.json')
    entries = data.get('entries', [])
    if not entries:
        out('\n' + header('📈', 'SCORE HISTORY') + '\n\n  (no entries yet)\n')
        return

    sub = f'{len(entries)} {"entry" if len(entries)==1 else "entries"}'
    out('\n' + header('📈', 'SCORE HISTORY', sub) + '\n')

    # Trend summary at top — sparkline + first→last + total change
    scores = [safe_float(e.get('score', 0)) for e in entries]
    if len(scores) >= 2:
        first, last = scores[0], scores[-1]
        change = last - first
        if   change > 0: trend = f"↗ +{change:.1f}"
        elif change < 0: trend = f"↘ {change:.1f}"
        else:            trend = "→  0.0"
        spark = sparkline(scores)
        out(f"  Trend     {spark}   {first:.1f} → {last:.1f}   {trend}")
        out(f"  Range     min {min(scores):.1f}   max {max(scores):.1f}   avg {sum(scores)/len(scores):.1f}")
        out()

    # Per-entry list
    width = max(60, term_width() - 2)
    for entry in entries:
        date = entry.get('date', '')
        score = safe_float(entry.get('score', 0))
        note = entry.get('note', '') or ''
        delta_str = ''
        d_val = entry.get('delta')
        if isinstance(d_val, (int, float)):
            d = safe_float(d_val)
            if   d > 0: delta_str = f"↗ +{d:.1f}"
            elif d < 0: delta_str = f"↘ {d:.1f}"
            else:       delta_str = "→  0.0"
        # Header: date  score  delta
        head = f"  {date}   {grade_emoji(derive_grade(score))} {score:>4.1f}/10"
        if delta_str:
            head += f"   {delta_str}"
        out(head)
        if note:
            for line in wrap_text(note, width - 6):
                out(f"      {line}")
        out()

def render_issues():
    """Render scan issues as a table from .audit/scan-issues.json."""
    data = read_json('scan-issues.json')
    category = data.get('category', '')
    date     = data.get('date', '')
    issues   = data.get('issues', [])
    decisions= data.get('decisions', [])

    out('\n' + header('🔍', f'{category} SCAN', date))

    if not issues and not decisions:
        out(f'\n✅  {category} — clean, no issues found\n')
        return

    # Card layout — 1 issue = 1 card, full text word-wrapped, no truncation.
    # This replaces the previous 5-column table which truncated description/why/fix.
    width = max(60, term_width() - 2)
    sorted_issues = sorted(
        issues,
        key=lambda x: SEV_ORDER.index(str(x.get('severity') or 'MEDIUM').upper())
            if str(x.get('severity') or '').upper() in SEV_ORDER else 99
    )

    for n, issue in enumerate(sorted_issues, 1):
        sev   = str(issue.get('severity') or '').upper()
        file_ = str(issue.get('file', '')).split('+')[0].split(',')[0].strip()
        cat   = issue.get('category', '')
        emoji = sev_emoji(sev)
        sev_label = sev or 'ISSUE'

        out()
        # Issue header: emoji · severity · file · category
        line = f"{emoji}  {sev_label}  ·  {file_}"
        if cat:
            line += f"  ·  {cat}"
        out(line)
        out("─" * 60)

        # Description (no label, top-billing, wrapped)
        for line in wrap_text(issue.get('description', ''), width):
            out(f"  {line}")

        # Why + Fix labels with hanging indent
        for label, val in (('Why', issue.get('why', '—')), ('Fix', issue.get('fix', '—'))):
            wrapped = wrap_text(val, width - 7)
            out(f"  {label}: {wrapped[0]}")
            for line in wrapped[1:]:
                out(f"       {line}")
    out()

    if decisions:
        # Card-style — consistent with render_needs_decision
        width = max(60, term_width() - 2)
        out('\n' + header('⚠️ ', 'NEEDS YOUR DECISION', f'{len(decisions)} {"item" if len(decisions)==1 else "items"}') + '\n')
        for i, d in enumerate(decisions, 1):
            q = d.get('question', '') or d.get('issue', '') or d.get('file', '')
            options = d.get('options', '') or d.get('decide', '')
            out(f"  ⚠️  #{i}")
            for line in wrap_text(q, width - 6):
                out(f"      {line}")
            if options:
                wrapped = wrap_text(options, width - 13)
                out(f"      Decide: {wrapped[0]}")
                for line in wrapped[1:]:
                    out(f"              {line}")
            out()

    # Summary line
    cr = sum(1 for i in issues if str(i.get('severity') or '').upper()=='CRITICAL')
    hi = sum(1 for i in issues if str(i.get('severity') or '').upper()=='HIGH')
    me = sum(1 for i in issues if str(i.get('severity') or '').upper()=='MEDIUM')
    other = len(issues) - cr - hi - me
    nd = len(decisions)
    parts = []
    if cr: parts.append(f'🔴 {cr}')
    if hi: parts.append(f'🟡 {hi}')
    if me: parts.append(f'🔵 {me}')
    if other: parts.append(f'⚪ {other} (unknown severity)')
    if nd: parts.append(f'⚠️  {nd}')
    out('\n' + ('  '.join(parts) if parts else '✅ clean'))
    out()



# ── GATE: CHECKPOINT TABLE ────────────────────────────────────────────────────
def render_gate():
    """Render checkpoint gate as a checklist from .audit/gate.json.
    Shows iteration progress (parsed from title), per-step checklist, and
    auto-verified hidden checks count."""
    import re as _re
    data = read_json('gate.json')
    items = data.get('items', [])
    title = data.get('title', 'CHECKPOINT')
    width = max(60, term_width() - 2)

    # Parse "Iteration N/TOTAL" from title (canonical format) for richer header
    m = _re.search(r'Iteration\s+(\d+)\s*/\s*(\d+)', title)
    iter_n     = int(m.group(1)) if m else None
    iter_total = int(m.group(2)) if m else None
    base_title = _re.sub(r'\s*[—\-]\s*Iteration.*', '', title).strip() if m else title

    visible = [i for i in items if i.get('display', True)] or items
    hidden  = [i for i in items if not i.get('display', True)]
    done_v  = sum(1 for i in visible if i.get('done', False))
    done_h  = sum(1 for i in hidden  if i.get('done', False))
    done_all = sum(1 for i in items if i.get('done', False))
    all_done = done_all == len(items) and len(items) > 0

    # Header — consistent with other renders
    sub = f'Iteration {iter_n}/{iter_total}' if iter_n is not None else ''
    out('\n' + header('🚦' if not all_done else '✅', base_title or 'CHECKPOINT', sub) + '\n')

    # Progress bar across iterations (only if N/TOTAL given)
    if iter_n is not None and iter_total > 0:
        bar_w = 24
        # Clamp so an overshoot (iter_n > iter_total) doesn't blow the bar width.
        filled = min(bar_w, round(iter_n / iter_total * bar_w))
        bar = '█' * filled + '░' * (bar_w - filled)
        pct = round(iter_n / iter_total * 100)
        out(f"  Progress  {bar}  {iter_n}/{iter_total}  ({pct}%)")
        out()

    # Visible checklist
    out(f"  Checks  {done_v}/{len(visible)} done")
    for item in visible:
        mark = '✅' if item.get('done', False) else '⬜'
        label = item.get('label', '') or '—'
        wrapped = wrap_text(label, width - 6)
        out(f"  {mark} {wrapped[0]}")
        for line in wrapped[1:]:
            out(f"     {line}")

    # Auto-verified silent checks (display:false items)
    if hidden:
        auto_icon = '✅' if done_h == len(hidden) else '⚠️ '
        out(f"\n  ⚙️  Auto-verified  {auto_icon} {done_h}/{len(hidden)} silent checks "
            f"({'hook-confirmed' if done_h == len(hidden) else 'check status'})")

    # Verdict
    out('\n  ' + divider())
    if all_done:
        out("  ✅ All checks passed — proceed to next iteration")
    else:
        pending = len(items) - done_all
        out(f"  ⛔ {pending} item(s) pending — complete before continuing")
    out()


# ── PERSPECTIVE: 5 ANGLES ─────────────────────────────────────────────────────
ANGLE_ICONS = {
    'dev':        '🔨',
    'security':   '🔒',
    'ops':        '🔩',
    'scale':      '🚀',
    'maintainer': '🔧',
}

def render_perspective():
    """Render 5-angle perspective as a list. status: clean|issue|na"""
    data = read_json('perspective.json')
    file_ = data.get('file', '')
    items = data.get('items', [])
    label_w = 16

    out('\n' + header('🔍', '5 ANGLES', file_) + '\n')
    for item in items:
        angle  = item.get('angle', '') or '—'
        icon   = ANGLE_ICONS.get(angle.lower().strip(), '·')
        label  = f"{icon} {angle}"
        status = str(item.get('status') or '').lower().strip()
        if status == 'clean':   display = '✅ clean'
        elif status == 'issue': display = '⚠️  ISSUE'
        elif status == 'na':    display = '⚫ N/A'
        else:                   display = status or '—'
        out(f"  {label:<{label_w}}  {display}")

    issues = [i for i in items if str(i.get('status') or '').lower() == 'issue']
    blanks = [i for i in items if not str(i.get('status') or '').strip()]
    if blanks:
        out(f'\n  ERROR: {len(blanks)} angle(s) missing status')
    elif issues:
        out(f'\n  {len(issues)} angle(s): ⚠️  ISSUE — add to findings')
    else:
        out('\n  All angles: clean / N/A')


# ── write-json: validate .audit/tmp.json, write it stripped to dest, drop tmp ──
def write_json(dest_filename):
    """Read .audit/tmp.json, validate JSON, write it stripped (+ one trailing newline) to dest, remove tmp.json.
    Usage: python3 render.py write-json <dest_filename>
    Example: python3 render.py write-json status.json
    Note: dest_filename is just the filename, NOT a path — .audit/ is prepended automatically.
    """
    tmp = AUDIT_DIR / 'tmp.json'
    if not tmp.exists():
        print("✗ .audit/tmp.json not found", file=sys.stderr)
        sys.exit(1)
    raw = tmp.read_text(encoding='utf-8')
    try:
        json.loads(raw)
    except json.JSONDecodeError as ex:
        print(f"✗ JSON parse error in tmp.json: {ex}", file=sys.stderr)
        sys.exit(1)
    # Strip any .audit/ prefix Claude may accidentally pass
    fname = Path(dest_filename).name
    dest = AUDIT_DIR / fname
    dest.write_text(raw.strip() + '\n', encoding='utf-8')
    tmp.unlink()

# ── Main ─────────────────────────────────────────────────────────────────────
# ── BOOTSTRAP: idempotent project init (parity with install.sh /path) ───────
README_TEMPLATE = """# .audit/ — runtime state for the audit skills

This folder holds **runtime state only**: JSON state files written by the audit skills and the rendered report. Static rule references live elsewhere (`~/.claude/skills/audit/references/`).

## State files

| File | Written by | Contains |
|---|---|---|
| `status.json` | `/audit status` | Per-category progress snapshot |
| `scan-issues.json` | any per-category scan | Issues found in the latest scan |
| `open-issues.json` | `/audit status`, `/audit-rescan`, `/audit-score` | Currently open issues |
| `needs-decision.json` | various | Items marked `[?]` awaiting human review |
| `all-summary.json` | `/audit all` | Final summary table |
| `fix-summary.json` | `/audit fix`, `/audit-fix-all` | Result of a single fix |
| `gate.json` | `/audit-fix-all` | Iteration checkpoint state |
| `complete-summary.json` | `/audit-fix-all` | Final summary after all fixes done |
| `score.json` | `/audit-score` | Latest score snapshot |
| `score-history.json` | `/audit-score` | Append-only history of scores |
| `perspective.json` | per file scan | 5-Angle review for a single file |
| `tmp.json` | helper buffer | Heredoc target before `write-json` |
| `report.md` | the renderer | The latest rendered output — Claude reads this and pastes into the response |
| `audit-score-history.md` | `/audit-score` | Human-readable score log |
| `verify-code` | bootstrap (auto) | Project's own pass/fail check the Stop gate runs — edit or delete freely |
| `verify-baseline.json` / `.log` | `/audit fix`, `/audit-fix-all` | `verify-code` result before fixing — failures listed here are pre-existing, not regressions |
| `repro/` | `/audit fix`, `/audit-fix-all` | Throwaway bug repro for projects without a test suite — deleted once the fix passes it |
| `lint-cmd` | bootstrap (auto) | Project's linters folded into findings — edit or delete freely |
| `.shadow/` | Stop gate | Private git baseline used only when the project itself has no git |
| `.changed-files-deferred` | Stop gate | Files a runaway diff pushed out of this turn's scan — still unverified, picked up on later turns |
| `escaped-issues.json` | Stop gate | Findings an escape hatch released unresolved; `/audit fix` folds them back into `findings/` and deletes this |

## Item statuses (used in `findings/<category>.md`)

| Status | Meaning |
|---|---|
| `[!]` | Found — not yet fixed |
| `[x]` | Fixed — confirmed resolved |
| `[~]` | Intentional — reviewed and accepted |
| `[?]` | Uncertain — needs human review |
"""

SCORE_HISTORY_TEMPLATE = """# Score History

Track project quality score over time. Updated after every `/audit-score` run.

## History

| Date | Score | Grade | Key Changes |
|------|-------|-------|-------------|
| YYYY-MM-DD | X.X/10 | ? | Initial baseline |

---

## Score Reference

| Score | Grade | Meaning |
|-------|-------|---------|
| 10.0 | S | Perfect — production-grade, exemplary |
| 9.0–9.9 | A | Excellent — minor improvements only |
| 8.0–8.9 | B | Good — solid, a few things to polish |
| 7.0–7.9 | C | Acceptable — works but needs attention |
| 6.0–6.9 | D | Below standard — significant gaps |
| < 6.0 | F | Not production ready |
"""

def _py_has_module(name):
    """True when `python3 -m <name>` would run here — the same interpreter
    verify-code calls, started in the project root (so an active venv counts).
    A configured-but-missing tool must not become a verify-code that always fails."""
    import subprocess
    try:
        return subprocess.run(['python3', '-c', f'import {name}'], cwd=str(PROJECT_ROOT),
                              capture_output=True, timeout=20).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def _uses_unittest(paths):
    for p in paths:
        try:
            if 'unittest' in p.read_text(encoding='utf-8', errors='ignore'):
                return True
        except OSError:
            continue
    return False


def detect_verify_cmd():
    """Auto-detect the project's OWN deterministic check command (parity rule:
    only tools that already exist here — never suggest installing anything).
    Returns a shell command string, or None when no tooling is present.

    The Stop gate runs this before the LLM rescan; it catches transitive
    (2+ hop) breakage that a diff-scoped AI scan cannot see."""
    root = PROJECT_ROOT
    parts = []

    # Node / TypeScript (incl. Svelte / Astro, which ship their own type-checkers)
    pkg = root / 'package.json'
    if pkg.exists():
        if (root / 'tsconfig.json').exists():
            parts.append('npx tsc --noEmit')
        try:
            pkgdata = json.loads(pkg.read_text(encoding='utf-8'))
            deps = {**pkgdata.get('dependencies', {}), **pkgdata.get('devDependencies', {})}
            if 'svelte' in deps or 'svelte-check' in deps:
                parts.append('npx svelte-check')
            if 'astro' in deps or '@astrojs/check' in deps:
                parts.append('npx astro check')
            test = pkgdata.get('scripts', {}).get('test', '')
            # skip npm's default placeholder ("Error: no test specified")
            if test and 'no test specified' not in test:
                parts.append('npm test --silent')
        except (json.JSONDecodeError, OSError):
            pass

    # Python — read pyproject.toml once, guarded (an OSError here must not abort
    # the whole bootstrap, matching detect_lint_cmd's guarded reads).
    pyproject = ''
    pp = root / 'pyproject.toml'
    if pp.exists():
        try:
            pyproject = pp.read_text(encoding='utf-8', errors='ignore')
        except OSError:
            pyproject = ''
    nested_tests = list(root.glob('tests/test_*.py'))
    test_files = list(root.glob('test_*.py')) + nested_tests
    has_pytest_cfg = (
        (root / 'pytest.ini').exists() or (root / 'conftest.py').exists()
        or '[tool.pytest' in pyproject or bool(test_files)
    )
    has_mypy = (root / 'mypy.ini').exists() or '[tool.mypy' in pyproject
    # mypy is a standalone type-check gate like tsc/go build — detect it whether or
    # not the project also has pytest, so a mypy-only project still gets a verify-code.
    py = []
    if has_mypy and _py_has_module('mypy'):
        py.append('python3 -m mypy .')
    if has_pytest_cfg and _py_has_module('pytest'):
        py.append('python3 -m pytest -q')
    elif _uses_unittest(test_files):
        # No pytest installed, but stdlib unittest tests run without it.
        py.append('python3 -m unittest discover -s ' + ('tests' if nested_tests else '.'))
    if py:
        parts.append(' && '.join(py))

    # PHP — verify-code is the fast test gate only; PHPStan/Psalm are analyzers
    # that live in lint-cmd (findings), so they are not run twice.
    if (root / 'phpunit.xml').exists() or (root / 'phpunit.xml.dist').exists():
        if (root / 'artisan').exists():
            parts.append('php artisan test --compact')
        elif (root / 'vendor/bin/phpunit').exists():
            parts.append('vendor/bin/phpunit --no-progress')

    # Compiled languages — the compiler is the N-hop contract checker
    if (root / 'go.mod').exists():
        parts.append('go build ./... && go vet ./... && go test ./...')
    if (root / 'Cargo.toml').exists():
        parts.append('cargo check --quiet && cargo test --quiet')
    if (root / 'gradlew').exists():
        parts.append('./gradlew build -q')
    elif (root / 'pom.xml').exists():
        parts.append('mvn -q verify')
    if any(root.glob('*.sln')) or any(root.glob('*.csproj')):
        parts.append('dotnet build --nologo -v q && dotnet test --nologo -v q')

    # Ruby
    if (root / 'Gemfile').exists() and (root / 'spec').is_dir():
        parts.append('bundle exec rspec')

    # Dart / Flutter — the analyzer is the type/error gate (like tsc / go vet).
    if (root / 'pubspec.yaml').exists():
        try:
            pub = (root / 'pubspec.yaml').read_text(encoding='utf-8', errors='ignore')
        except OSError:
            pub = ''
        is_flutter = 'sdk: flutter' in pub or 'flutter:' in pub
        d = ['flutter analyze' if is_flutter else 'dart analyze']
        if (root / 'test').is_dir():
            d.append('flutter test' if is_flutter else 'dart test')
        parts.append(' && '.join(d))

    return ' && '.join(parts) if parts else None


def detect_syntax_fallback(root):
    """Last-resort deterministic gate for a project with NO test / type-check
    tooling. Uses ONLY the language runtime's own parse/compile check — installs
    nothing (Bug rule), executes no project code, writes no artifacts. Catches
    broken/unparseable code; does NOT catch logic or 2+ hop breakage (that needs
    real tests/types). Returns a shell command, or None if no source is found.

    The point: a test-less project should still have SOME deterministic floor at
    the Stop gate instead of nothing at all."""
    IGN = "{'.venv','venv','node_modules','.git','.audit','__pycache__','build','dist','vendor'}"
    checks = []
    if any(True for _ in root.rglob('*.py')):
        checks.append(
            'python3 -c "import ast,pathlib; '
            "[ast.parse(p.read_bytes(), str(p)) for p in pathlib.Path('.').rglob('*.py') "
            'if not set(p.parts) & ' + IGN + ']"')
    if any(True for _ in root.rglob('*.php')):
        checks.append(
            "! { find . -path ./vendor -prune -o -name '*.php' -exec php -l {} \\; ; } "
            "2>&1 | grep -qE 'Parse error|Fatal error'")
    if not (root / 'tsconfig.json').exists() and (
            any(True for _ in root.rglob('*.js')) or any(True for _ in root.rglob('*.mjs'))):
        checks.append(
            "! { find . -path ./node_modules -prune -o \\( -name '*.js' -o -name '*.mjs' "
            "-o -name '*.cjs' \\) -exec node --check {} \\; ; } 2>&1 | grep -q .")
    return ' && '.join(checks) if checks else None


SHADOW_EXCLUDE = '\n'.join([
    '.audit/', '.git/', '.claude/', 'node_modules/', 'vendor/', '.venv/', 'venv/',
    '__pycache__/', '.mypy_cache/', '.pytest_cache/', 'dist/', 'build/', '.next/',
    '.gradle/', 'target/', '*.pyc']) + '\n'


def init_shadow_git():
    """When the project is NOT under git, create a private shadow repo under
    .audit/.shadow so the Stop gate can still diff per-turn changes. Never puts a
    .git in the project, never touches the user's history. No-op if git is missing,
    the project already has git, or the shadow already exists. Returns a status note."""
    import subprocess
    from shutil import which
    if not which('git'):
        return 'no git CLI — Stop gate delta detection unavailable'
    shadow = AUDIT_DIR / '.shadow'
    if subprocess.run(['git', '-C', str(PROJECT_ROOT), 'rev-parse', '--is-inside-work-tree'],
                      capture_output=True).returncode == 0:
        # Project has real git now — the gate uses it and ignores any shadow. If a
        # shadow was created back when there was no git, remove the stale clutter.
        if shadow.exists():
            from shutil import rmtree
            rmtree(shadow, ignore_errors=True)
            return 'project under git — removed stale shadow'
        return 'project under git — no shadow needed'
    if shadow.exists():
        return 'shadow already present'
    g = ['git', f'--git-dir={shadow}', f'--work-tree={PROJECT_ROOT}']
    if subprocess.run(g + ['init', '-q'], capture_output=True).returncode != 0:
        return 'shadow init failed'
    (shadow / 'info').mkdir(parents=True, exist_ok=True)
    (shadow / 'info' / 'exclude').write_text(SHADOW_EXCLUDE, encoding='utf-8')
    subprocess.run(g + ['add', '-A'], capture_output=True)
    cm = subprocess.run(g + ['-c', 'user.email=fcode@local', '-c', 'user.name=fcode',
                             'commit', '-qm', 'baseline', '--allow-empty'], capture_output=True)
    if cm.returncode != 0:
        return 'shadow commit failed — baseline not set (gate delta detection may be off)'
    return 'shadow git baseline created (project has no git)'


def detect_lint_cmd():
    """Auto-detect the project's static-analysis / lint tools (parity rule: only
    tools already present here — never suggest installing one). Unlike verify-code
    (a pass/fail gate), these PRODUCE per-issue findings that `/audit` folds into
    categories. Returns a list of shell commands (may be empty)."""
    root = PROJECT_ROOT

    def _read(p):
        try:
            return (root / p).read_text(encoding='utf-8', errors='ignore')
        except OSError:
            return ''

    pkg, pyproj = _read('package.json'), _read('pyproject.toml')
    cmds = []

    # JS / TS — ESLint
    if (any((root / f).exists() for f in (
            '.eslintrc', '.eslintrc.js', '.eslintrc.cjs', '.eslintrc.json',
            '.eslintrc.yml', '.eslintrc.yaml', 'eslint.config.js', 'eslint.config.mjs'))
            or '"eslint"' in pkg):
        cmds.append('npx eslint .')
    # PHP — PHPStan (preferred) or Psalm
    if any((root / f).exists() for f in ('phpstan.neon', 'phpstan.neon.dist')) \
            or (root / 'vendor/bin/phpstan').exists():
        cmds.append('vendor/bin/phpstan analyse --no-progress --error-format=raw')
    elif (root / 'psalm.xml').exists() or (root / 'vendor/bin/psalm').exists():
        cmds.append('vendor/bin/psalm --no-progress --monochrome')
    # Python — ruff (preferred) or flake8
    if (root / 'ruff.toml').exists() or '[tool.ruff' in pyproj:
        cmds.append('ruff check .')
    elif (root / '.flake8').exists() or '[flake8]' in _read('setup.cfg'):
        cmds.append('flake8')
    # Ruby — RuboCop
    if (root / '.rubocop.yml').exists():
        cmds.append('bundle exec rubocop' if (root / 'Gemfile').exists() else 'rubocop')
    # Go — golangci-lint
    if any((root / f).exists() for f in ('.golangci.yml', '.golangci.yaml', '.golangci.toml')):
        cmds.append('golangci-lint run')
    return cmds


def bootstrap():
    """Idempotently create the full `.audit/` skeleton + ignore entries.
    Same shape as `install.sh /path/to/project` — meant to be safe to call
    even when `.audit/` already partially exists.

    Roots `.audit/` at PROJECT_ROOT (CLAUDE_PROJECT_DIR or CWD) so bootstrap
    targets the same place as the rest of the script — avoids creating a
    stray `.audit/` in CWD when invoked from a non-project directory."""
    audit = AUDIT_DIR
    # Guard: if `.audit` exists but is NOT a directory (file/symlink/etc),
    # refuse to clobber it — fail with a clear message instead of crashing.
    if audit.exists() and not audit.is_dir():
        print(f"✗ {audit} exists but is not a directory.", file=sys.stderr)
        print(f"  Remove or rename it, then re-run bootstrap.", file=sys.stderr)
        sys.exit(2)
    findings = audit / 'findings'
    findings.mkdir(parents=True, exist_ok=True)
    gitkeep = findings / '.gitkeep'
    if not gitkeep.exists():
        gitkeep.touch()

    readme = audit / 'README.md'
    if not readme.exists():
        readme.write_text(README_TEMPLATE, encoding='utf-8')
    history = audit / 'audit-score-history.md'
    if not history.exists():
        history.write_text(SCORE_HISTORY_TEMPLATE, encoding='utf-8')

    # Append .audit/ and .claude/ to .gitignore + .claudeignore (idempotent)
    for fname in ('.gitignore', '.claudeignore'):
        p = PROJECT_ROOT / fname
        existing = p.read_text(encoding='utf-8') if p.exists() else ''
        lines_to_add = []
        for line in ('.audit/', '.claude/'):
            if line not in existing.splitlines():
                lines_to_add.append(line)
        if lines_to_add:
            sep = '' if existing == '' or existing.endswith('\n') else '\n'
            p.write_text(existing + sep + '\n'.join(lines_to_add) + '\n', encoding='utf-8')

    # Auto-generate .audit/verify-code from the project's EXISTING tooling.
    # Never overwrites one the user already wrote; delete/edit freely.
    verify = audit / 'verify-code'
    legacy = audit / 'verify-cmd'   # pre-rename name — keep the project's check
    if legacy.exists() and not verify.exists():
        legacy.rename(verify)
    verify_note = 'none detected — write .audit/verify-code yourself to enable'
    if verify.exists():
        verify_note = 'already present — left untouched'
    else:
        cmd = detect_verify_cmd()
        if cmd:
            verify.write_text(
                '# auto-generated by audit bootstrap from tools found in this project.\n'
                '# The Stop gate runs this BEFORE the LLM rescan; non-zero exit blocks the\n'
                '# turn (catches 2+ hop breakage). Edit or delete freely.\n'
                + cmd + '\n', encoding='utf-8')
            verify_note = f'auto-generated: {cmd}'
        else:
            # No real test/type-check tooling — fall back to a parse/compile check so
            # a test-less project still has a deterministic floor at the gate.
            fb = detect_syntax_fallback(PROJECT_ROOT)
            if fb:
                verify.write_text(
                    '# auto-generated FALLBACK — no test/type-check tooling was found here.\n'
                    "# This only checks that code still PARSES/COMPILES (the language runtime's\n"
                    '# own check — installs nothing, runs no code). It does NOT catch logic or\n'
                    '# 2+ hop breakage — add tests/types and re-bootstrap to upgrade this gate.\n'
                    '# Edit or delete freely.\n'
                    + fb + '\n', encoding='utf-8')
                verify_note = 'syntax-check fallback (no installed test/type-check tool found) — add or install one for real coverage'

    # Auto-generate .audit/lint-cmd from the project's EXISTING linters/analyzers.
    lint = audit / 'lint-cmd'
    lint_note = 'none detected'
    if lint.exists():
        lint_note = 'already present — left untouched'
    else:
        lint_cmds = detect_lint_cmd()
        if lint_cmds:
            lint.write_text(
                "# auto-generated: the project's own linters/analyzers. `/audit all`\n"
                "# and category scans run these and fold each reported issue into\n"
                "# findings (they PRODUCE findings; they do not gate). Edit/delete freely.\n"
                + '\n'.join(lint_cmds) + '\n', encoding='utf-8')
            lint_note = 'auto-generated: ' + '; '.join(lint_cmds)

    shadow_note = init_shadow_git()

    print(f"  ✓ .audit/ skeleton ready in {PROJECT_ROOT}")
    print(f"    └── README.md, audit-score-history.md, findings/.gitkeep")
    print(f"    └── .gitignore + .claudeignore updated")
    print(f"    └── verify-code: {verify_note}")
    print(f"    └── lint-cmd:   {lint_note}")
    print(f"    └── shadow git: {shadow_note}")

# ── Main ─────────────────────────────────────────────────────────────────────
def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else 'status'
    # bootstrap is the ONLY command that can run without an existing .audit/ —
    # by design (it creates it).
    if cmd == 'bootstrap':
        bootstrap()
        return

    # Pre-flight: .audit/ must exist (state lives there, render writes report.md there)
    if not AUDIT_DIR.exists():
        print(f"✗ .audit/ not found in {AUDIT_DIR.parent}", file=sys.stderr)
        print(f"  Run from your project root (or set CLAUDE_PROJECT_DIR), then run `python3 {Path(__file__)} bootstrap`.", file=sys.stderr)
        sys.exit(2)
    dispatch = {
        'status':           render_status,
        'open-issues':      render_open_issues,
        'needs-decision':   render_needs_decision,
        'all-summary':      render_all_summary,
        'fix-summary':      render_fix_summary,
        'score':            render_score,
        'complete-summary': render_complete_summary,
        'score-history':     render_score_history,
        'issues':            render_issues,
        'gate':              render_gate,
        'perspective':       render_perspective,
    }
    if cmd == 'write-json':
        if len(sys.argv) < 3:
            print("Usage: render.py write-json <dest_filename>", file=sys.stderr)
            sys.exit(1)
        write_json(sys.argv[2])
    elif cmd in dispatch:
        dispatch[cmd]()
        flush()
    else:
        print(f"Unknown: {cmd}. Available: bootstrap, write-json <file>, {', '.join(dispatch)}", file=sys.stderr)
        sys.exit(1)

if __name__ == '__main__':
    main()