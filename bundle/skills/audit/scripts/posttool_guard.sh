#!/bin/bash
# posttool_guard.sh — deterministic per-edit gate for the FCode PostToolUse hook.
#
# Reads the PostToolUse JSON on stdin, greps the just-edited source file for
# HIGH-CONFIDENCE mechanical violations, and blocks (decision:block) if any are
# found — enforced by command, not an echo advisory. The nuanced 11-category +
# 5-angle judgement is intentionally left to /audit-rescan at end of turn; this
# only catches the clear, greppable stuff, instantly, per edit.
#
# Exit 0 always; emits a JSON block decision on stdout only when a violation is hit.
set -u

INPUT=$(cat 2>/dev/null || true)

FILE=$(printf '%s' "$INPUT" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    d = {}
ti = d.get("tool_input") or {}
print(ti.get("file_path") or ti.get("path") or "")
' 2>/dev/null)

# Only real, existing source files. Skip hidden files/folders (any path component
# starting with a dot) EXCEPT .env* and .github/ — those stay auditable.
# (.git/, .claude/, .audit/, .vscode/, .venv/, .idea/, … are skipped.)
[ -n "$FILE" ] && [ -f "$FILE" ] || exit 0
case "$FILE" in
  */.env*|.env*|*/.github/*|.github/*|*/.github|.github) ;;   # auditable exceptions — fall through
  .*|*/.*) exit 0 ;;                                            # any other hidden path — skip
esac
echo "$FILE" | grep -qiE '\.(py|php|js|jsx|ts|tsx|mjs|cjs|vue|svelte|astro|dart|go|rb|java|kt|swift|rs|c|cc|cpp|cxx|h|hpp|cs|sql|sh|bash|zsh)$' || exit 0

viol=""
add() { viol="${viol}${viol:+; }$1"; }

# ── Diff-scoped: judge only the lines this change added/modified, not the whole
# file — an edit elsewhere must never re-block on a pre-existing issue. Prefers
# the project's real git; for a NON-git project it uses the private shadow repo
# bootstrap creates under .audit/.shadow (same baseline the Stop gate uses), so
# per-edit blocking stays diff-scoped even without git. No baseline → all new.
FDIR=$(dirname "$FILE")
PROJ="${CLAUDE_PROJECT_DIR:-$PWD}"
SHADOW="$PROJ/.audit/.shadow"
CHANGED=$(mktemp); trap 'rm -f "$CHANGED"' EXIT
changed_lines() {
  local root
  root=$(git -C "$FDIR" rev-parse --show-toplevel 2>/dev/null)
  if [ -n "$root" ] && git -C "$root" rev-parse HEAD >/dev/null 2>&1; then
    _sg() { git -C "$root" "$@"; }
  elif [ -d "$SHADOW" ] && git --git-dir="$SHADOW" rev-parse HEAD >/dev/null 2>&1; then
    _sg() { git --git-dir="$SHADOW" --work-tree="$PROJ" "$@"; }
  else
    awk 'END{for(i=1;i<=NR;i++) print i}' "$FILE"; return          # no repo/commit → all new
  fi
  if _sg ls-files --error-unmatch -- "$FILE" >/dev/null 2>&1; then
    _sg diff -U0 --no-color HEAD -- "$FILE" 2>/dev/null | awk '
      /^@@/ { if (match($0,/\+[0-9]+(,[0-9]+)?/)) {
                s=substr($0,RSTART+1,RLENGTH-1); n=1; start=s;
                if (index(s,",")){split(s,p,","); start=p[1]; n=p[2]}
                for(i=0;i<n;i++) print start+i } }'
  else
    awk 'END{for(i=1;i<=NR;i++) print i}' "$FILE"                  # untracked → all new
  fi
}
changed_lines | sort -un > "$CHANGED"
[ -s "$CHANGED" ] || exit 0     # deletion-only edit → nothing new to judge

# keep only matched line numbers that fall inside the changed set → comma list
only_changed() { awk 'NR==FNR{k[$1]=1;next} ($1 in k)' "$CHANGED" - | paste -sd, - ; }
linesof() { grep -nEi "$1" "$FILE" 2>/dev/null | cut -d: -f1 | only_changed ; }

# Test files get a pass on rules 2 and 3: dummy credentials in fixtures and
# debug output in tests are legitimate (RULES bans debug in PRODUCTION paths).
# Rules 1 and 4 still apply everywhere — a real sk_live_/AKIA key or md5 is
# wrong even in a test.
IS_TEST=0
case "$FILE" in
  */test/*|*/tests/*|*/spec/*|*/specs/*|*/__tests__/*|*/fixtures/*|\
  *test_*|*_test.*|*.test.*|*.spec.*|*conftest.py) IS_TEST=1 ;;
esac

# 1. Hardcoded provider secrets / private keys (very high confidence)
L=$(linesof '(sk_live_[A-Za-z0-9]|sk_test_[A-Za-z0-9]|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----)')
[ -n "$L" ] && add "hardcoded secret / API key / private key (line $L)"

# 2. Secret-looking var assigned to a string literal, excluding env / config refs
if [ "$IS_TEST" = "0" ]; then
  L=$(grep -nEi '(password|passwd|secret|api[_-]?key|apikey|access[_-]?key|auth[_-]?token|client[_-]?secret)[[:space:]]*[:=]' "$FILE" 2>/dev/null \
      | grep -E '["'"'"'][^"'"'"']{6,}["'"'"']' \
      | grep -Eiv '(env|getenv|process\.env|os\.environ|import\.meta\.env|deno\.env|config\(|settings\.|example|placeholder|changeme|xxx|<|\$\{)' \
      | cut -d: -f1 | only_changed)
  [ -n "$L" ] && add "secret assigned to a string literal (line $L) — load from env instead"
fi

# 3. Debug / dump statements left in code
if [ "$IS_TEST" = "0" ]; then
  L=$(linesof '(console\.(log|debug|trace)\(|(^|[^A-Za-z])(dd|var_dump)\(|(^|[^A-Za-z])debugger([^A-Za-z]|$))')
  [ -n "$L" ] && add "debug/dump statement (line $L)"
fi

# 4. Weak hashing used for security
L=$(linesof '(hashlib\.(md5|sha1)|createHash\([^)]*(md5|sha1)|(^|[^A-Za-z])MD5\()')
[ -n "$L" ] && add "weak hash md5/sha1 (line $L)"

[ -z "$viol" ] && exit 0

REASON="[fcode] PostToolUse gate blocked ${FILE##*/}: ${viol}. Fix now — move secrets to env vars, delete debug/dump statements, use bcrypt/argon2 for hashing. (Fast mechanical gate; the full 11-category + 5-angle review still runs via /audit-rescan at end of turn.)"
python3 -c 'import json, sys; print(json.dumps({"decision": "block", "reason": sys.argv[1]}))' "$REASON"
exit 0
