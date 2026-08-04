#!/bin/bash
# stop_gate.sh — FCode Stop-hook gate.
#
# When source code changed this turn, runs .audit/verify-cmd (pass/fail gate) then
# /audit-rescan over the diff, and BLOCKS the turn from ending while any unresolved
# CRITICAL/HIGH/MEDIUM finding remains — so new code must actually comply with
# RULES-CODE-QUALITY.md before the turn can finish, not merely be scanned.
#
# Only source-code changes count (code extensions, hidden paths excluded except
# .env* and .github/). Files under .audit/ this reads or writes:
#   verify-cmd          project's own pass/fail check (opt-in); non-zero → block
#   lint-cmd            project's linters (run diff-scoped by the rescan skill)
#   .changed-files      authoritative diff list handed to the rescan; removed after
#   scan-issues.json    findings the rescan writes; read for the block verdict
#   .rescan-sig         checksum of a diff that scanned CLEAN → allow
#   .rescan-blocked     checksum of the diff we last blocked on → escape if unchanged
#   .rescan-blockcount  consecutive blocks → hard cap (≥5) to avoid pathological loops
#   .rescan-samediff    consecutive blocks on the SAME diff → escape at ≥3
#   .shadow             private git repo used as the diff baseline when the project
#                       itself is NOT under git (never touches the user's history)
#
# The Stop hook already short-circuits when FCODE_RESCAN_RUNNING is set, so the
# headless rescan sub-instance never re-enters this script.
set -u

PROJ="${CLAUDE_PROJECT_DIR:-$PWD}"
A="$PROJ/.audit"
[ -d "$A" ] || exit 0

FILT='[ /]\.([^eg]|e[^n]|en[^v]|g[^i]|gi[^t]|git[^h]|gith[^u]|githu[^b])'
EXT='\.(py|php|js|jsx|ts|tsx|mjs|cjs|vue|svelte|astro|dart|go|rb|java|kt|swift|rs|c|cc|cpp|cxx|h|hpp|cs|sql|sh|bash|zsh)"?$'

# ── Git context: the project's own repo, or a private shadow repo under .audit/
# so the gate works even when the project itself is NOT under git. The shadow
# never creates a .git in the project and never touches the user's history.
SHADOW="$A/.shadow"
IS_SHADOW=0
if git -C "$PROJ" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  SG() { git -C "$PROJ" "$@"; }
elif command -v git >/dev/null 2>&1; then
  IS_SHADOW=1
  if [ ! -d "$SHADOW" ]; then
    git --git-dir="$SHADOW" --work-tree="$PROJ" init -q 2>/dev/null || exit 0
    printf '%s\n' '.audit/' '.git/' '.claude/' 'node_modules/' 'vendor/' \
      '.venv/' 'venv/' '__pycache__/' '.mypy_cache/' '.pytest_cache/' \
      'dist/' 'build/' '.next/' '.gradle/' 'target/' '*.pyc' \
      > "$SHADOW/info/exclude" 2>/dev/null
    git --git-dir="$SHADOW" --work-tree="$PROJ" add -A 2>/dev/null
    git --git-dir="$SHADOW" --work-tree="$PROJ" \
      -c user.email=fcode@local -c user.name=fcode commit -qm baseline --allow-empty 2>/dev/null
  fi
  SG() { git --git-dir="$SHADOW" --work-tree="$PROJ" "$@"; }
else
  exit 0   # no git CLI at all → cannot compute a diff → fail safe, do nothing
fi

# advance_baseline: only meaningful for the shadow — snapshot current state as the
# new baseline so a passed diff isn't re-reported and the scope stays tight.
advance_baseline() {
  [ "$IS_SHADOW" = "1" ] || return 0
  SG add -A >/dev/null 2>&1
  SG -c user.email=fcode@local -c user.name=fcode commit -qm pass --allow-empty >/dev/null 2>&1
}

# Names of changed code files (hidden excluded except .env*/.github, code extensions only).
list_changed() {
  SG status --porcelain 2>/dev/null \
    | grep -vE "$FILT" | grep -iE "$EXT" \
    | sed -e 's/^...//' -e 's/.* -> //' -e 's/^"//' -e 's/"$//'
}

CH=$(list_changed)
# No source-code change this turn → nothing to gate on.
[ -z "$CH" ] && { rm -f "$A/.rescan-blocked" "$A/.rescan-blockcount" "$A/.rescan-samediff"; exit 0; }

# Fingerprint the CONTENT of those files (not just their names) so re-editing the
# same file after a clean pass still re-triggers the gate.
CUR=$(cd "$PROJ" 2>/dev/null && list_changed | while IFS= read -r f; do
        if [ -f "$f" ]; then cksum "$f" 2>/dev/null; else echo "DEL $f"; fi
      done | cksum | awk '{print $1}')

# This exact diff already scanned CLEAN → allow. Clear any stale block state as
# well: reverting back to a known-clean diff must not leave a block counter that
# later trips the hard cap early on an unrelated diff.
if [ "$CUR" = "$(cat "$A/.rescan-sig" 2>/dev/null)" ]; then
  rm -f "$A/.rescan-blocked" "$A/.rescan-blockcount" "$A/.rescan-samediff"
  exit 0
fi

# Hard cap: too many consecutive blocks → give up so we never trap the session.
BC=$(cat "$A/.rescan-blockcount" 2>/dev/null); BC=${BC:-0}
case "$BC" in ''|*[!0-9]*) BC=0 ;; esac
if [ "$BC" -ge 5 ]; then
  rm -f "$A/.rescan-blocked" "$A/.rescan-blockcount" "$A/.rescan-samediff"
  exit 0
fi

# Escape: only after the SAME diff has been blocked 3 consecutive times with no
# change at all — one warning is too easy to shrug off; three unchanged retries
# means either an unfixable false-positive or a deliberate stall, so release
# rather than trap the session. Any edit resets this (content fingerprint changes).
SAME=$(cat "$A/.rescan-samediff" 2>/dev/null); SAME=${SAME:-0}
case "$SAME" in ''|*[!0-9]*) SAME=0 ;; esac
if [ "$CUR" = "$(cat "$A/.rescan-blocked" 2>/dev/null)" ] && [ "$SAME" -ge 3 ]; then
  rm -f "$A/.rescan-blocked" "$A/.rescan-blockcount" "$A/.rescan-samediff"
  exit 0
fi

# record_block: remember this diff was blocked; count consecutive same-diff blocks.
record_block() {
  if [ "$CUR" = "$(cat "$A/.rescan-blocked" 2>/dev/null)" ]; then
    echo $((SAME + 1)) > "$A/.rescan-samediff"
  else
    echo 1 > "$A/.rescan-samediff"
  fi
  echo "$CUR" > "$A/.rescan-blocked"
  echo $((BC + 1)) > "$A/.rescan-blockcount"
}

# timed <seconds> <cmd...> — run with a wall-clock timeout when perl is available
# so a hung child can't outlast the Stop hook's own timeout (which would fail
# OPEN — the hook killed with no block emitted). Falls back to no timeout if perl
# is absent (better to run untimed than to spuriously fail on a perl-less host).
#
# BUDGET INVARIANT: FCODE_VERIFY_TIMEOUT (default 300) + FCODE_RESCAN_TIMEOUT
# (default 480) run sequentially and MUST stay under the Stop hook's own timeout
# in settings.json (900s). Defaults sum to 780 — safe. If you raise these env
# vars, raise the hook timeout too, or the hook is SIGKILLed mid-run before it
# can emit a block → fail-open.
timed() {
  local t=$1; shift
  if command -v perl >/dev/null 2>&1; then
    perl -e 'alarm shift; exec @ARGV' "$t" "$@"
  else
    "$@"
  fi
}

# ── Deterministic verify (opt-in) ────────────────────────────────────────────
# If the project declares its own check command in .audit/verify-cmd (e.g.
# "npx tsc --noEmit && npm test --silent" or "python -m pytest -q"), run it
# FIRST: it is deterministic and catches transitive (2+ hop) breakage the
# 1-hop AI scan cannot see — and a failure blocks before spending an LLM call.
# Timeout: FCODE_VERIFY_TIMEOUT seconds (default 300); timeout counts as fail.
if [ -s "$A/verify-cmd" ]; then
  VOUT=$( (cd "$PROJ" && timed "${FCODE_VERIFY_TIMEOUT:-300}" bash "$A/verify-cmd") 2>&1 )
  VRC=$?
  if [ "$VRC" -ne 0 ]; then
    record_block
    printf '%s' "$VOUT" | tail -c 1200 | VRC="$VRC" python3 -c 'import json,os,sys; tail=sys.stdin.buffer.read().decode("utf-8","replace"); print(json.dumps({"decision":"block","reason":"[fcode] .audit/verify-cmd failed (exit "+os.environ["VRC"]+") - the project typecheck/tests reject this change (this catches breakage beyond the diff, at any depth). FIX the failures, then finish. Output tail:\n"+tail}))'
    exit 0
  fi
fi

# (Re)scan this diff. Needs the claude CLI to run the LLM rescan.
if ! command -v claude >/dev/null 2>&1; then
  # record_block first — otherwise the escape counters never advance and a host
  # with no claude on PATH would trap the turn forever with no way to release.
  record_block
  printf '{"decision":"block","reason":"[fcode] You changed code but /audit-rescan has not run and the claude CLI is unavailable. Run /audit-rescan manually, fix any CRITICAL/HIGH issues, then finish."}'
  exit 0
fi

printf '{"issues":[]}' > "$A/scan-issues.json"   # clear stale verdict before scanning
list_changed > "$A/.changed-files" 2>/dev/null   # authoritative diff list for the rescan (git-free)

# FCODE_RESCAN_MODEL — the scan model is the single biggest lever on how long the
# main session sits blocked. Unset → inherit the session default (most thorough).
# Set to a faster alias (e.g. "sonnet", "haiku") to trade some depth for latency.
# Deliberately unquoted below so the flag splits into two argv entries; a model
# alias never contains whitespace. Empty → expands to nothing (bash 3.2 safe).
MODEL_OPT=""
[ -n "${FCODE_RESCAN_MODEL:-}" ] && MODEL_OPT="--model ${FCODE_RESCAN_MODEL}"

RRC=0
# shellcheck disable=SC2086
( cd "$PROJ" && FCODE_RESCAN_RUNNING=1 timed "${FCODE_RESCAN_TIMEOUT:-480}" claude -p "/audit-rescan" $MODEL_OPT --dangerously-skip-permissions >/dev/null 2>&1 ) || RRC=$?
rm -f "$A/.changed-files"                          # consumed — never leave it to go stale for a manual run

# Fail CLOSED: a crash / timeout (non-zero exit) is NOT "clean". scan-issues.json
# is still the pre-cleared empty file, so reading it would wrongly PASS. Block
# instead — the diff was never actually verified.
if [ "$RRC" -ne 0 ]; then
  record_block
  printf '{"decision":"block","reason":"[fcode] audit-rescan did not complete (exit '"$RRC"' — crash or timeout), so this change has NOT been verified. Run /audit-rescan manually, fix any issues, then finish."}'
  exit 0
fi

# Gate on ANY unresolved severity — CRITICAL, HIGH, and MEDIUM (read the full scan, not just open-issues).
VERDICT=$(python3 - "$A/scan-issues.json" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    d = {}
iss = d.get("issues", []) if isinstance(d, dict) else []
iss = [i for i in iss if str(i.get("severity", "")).upper() in ("CRITICAL", "HIGH", "MEDIUM")]
if not iss:
    sys.exit(0)          # clean → no output → allow
order = {"CRITICAL": 0, "HIGH": 1, "MEDIUM": 2}
iss.sort(key=lambda i: order.get(str(i.get("severity", "")).upper(), 9))
rows = []
# The schema says "description", but a weaker model can drift to a synonym. Falling
# back keeps the block message actionable instead of naming a file with no reason.
def text(i):
    for k in ("description", "summary", "short", "issue", "message"):
        v = i.get(k)
        if v:
            return str(v)
    return "(no description — see .audit/scan-issues.json)"
for i in iss[:10]:
    rows.append("- %s %s %s: %s" % (
        str(i.get("severity", "?")).upper(), i.get("category", ""),
        i.get("file", ""), text(i)))
extra = "" if len(iss) <= 10 else "\n… and %d more" % (len(iss) - 10)
reason = ("[fcode] audit-rescan found %d unresolved issue(s) — CRITICAL/HIGH/MEDIUM — in your new code. "
          "FIX all of them before finishing (full report in .audit/report.md):\n%s%s"
          % (len(iss), "\n".join(rows), extra))
print(json.dumps({"decision": "block", "reason": reason}))
PY
)

if [ -n "$VERDICT" ]; then
  record_block
  printf '%s' "$VERDICT"
  exit 0
fi

# Clean → record the pass, advance the shadow baseline, clear block state, allow.
echo "$CUR" > "$A/.rescan-sig"
advance_baseline
rm -f "$A/.rescan-blocked" "$A/.rescan-blockcount" "$A/.rescan-samediff"
exit 0
