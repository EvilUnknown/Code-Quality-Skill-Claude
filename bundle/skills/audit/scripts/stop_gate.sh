#!/bin/bash
# stop_gate.sh — FCode Stop-hook gate.
#
# When source code changed this turn, runs .audit/verify-code (pass/fail gate) then
# /audit-rescan over the diff, and BLOCKS the turn from ending while any unresolved
# CRITICAL/HIGH finding remains (MEDIUM too with FCODE_BLOCK_MEDIUM=1) — so new code must actually comply with
# RULES-CODE-QUALITY.md before the turn can finish, not merely be scanned.
#
# Only source-code changes count (code extensions, hidden paths excluded except
# .env* and .github/). Files under .audit/ this reads or writes:
#   verify-code         project's own pass/fail check (opt-in); non-zero → block
#                       unless every failure is already in verify-baseline.log
#   verify-baseline.log verify-code output captured by /audit fix before editing;
#                       its failures are pre-existing. Removed once verify-code passes
#   lint-cmd            project's linters (run diff-scoped by the rescan skill)
#   .changed-files      authoritative diff list handed to the rescan; removed after
#   scan-issues.json    findings the rescan writes; read for the block verdict
#   .rescan-sig         checksum of a diff that scanned CLEAN → allow
#   .rescan-blocked     checksum of the diff we last blocked on → escape if unchanged
#   .rescan-blockcount  consecutive blocks → hard cap (≥5) to avoid pathological loops
#   .rescan-samediff    consecutive blocks on the SAME diff → escape at ≥3
#   escaped-issues.json findings an escape hatch released unresolved — kept here
#                       because the next scan wipes scan-issues.json
#   .changed-files-deferred  files a runaway diff pushed out of THIS turn's scan
#                       (they stay unverified and get picked up on later turns)
#   .prev-issues.json   the findings of the last BLOCK, handed to the next rescan as a
#   .rescan-filesums    follow-up (re-check those + sweep only files edited since)
#   .followup-files     files changed since the last block (written per rescan, then removed)
#   gate.log            one line per gate outcome (epoch|outcome|files|secs) — measure
#                       how often and how long the gate blocks before tuning it
#   .shadow             private git repo used as the diff baseline when the project
#                       itself is NOT under git (never touches the user's history)
#
# Env: FCODE_MAX_DIFF_FILES (default 40) — max files handed to one rescan.
#      FCODE_BLOCK_MEDIUM=1 — also block on MEDIUM (default: only CRITICAL/HIGH block;
#        MEDIUM is banked into escaped-issues.json for /audit fix).
#      FCODE_HOOK_TIMEOUT (default 900) — must equal the Stop hook timeout in
#        settings.json; a failed rescan is retried once only if this budget has room.
#
# The Stop hook already short-circuits when FCODE_RESCAN_RUNNING is set, so the
# headless rescan sub-instance never re-enters this script.
set -u
GATE_T0=$(date +%s)   # hook start — the retry budget below is measured from here

PROJ="${CLAUDE_PROJECT_DIR:-$PWD}"
A="$PROJ/.audit"
[ -d "$A" ] || exit 0
# verify-cmd was renamed to verify-code — carry an existing project's file over
# instead of silently dropping its deterministic check.
[ -e "$A/verify-code" ] || { [ -e "$A/verify-cmd" ] && mv "$A/verify-cmd" "$A/verify-code"; }

FILT='[ /]\.([^eg]|e[^n]|en[^v]|g[^i]|gi[^t]|git[^h]|gith[^u]|githu[^b])'
EXT='\.(py|php|js|jsx|ts|tsx|mjs|cjs|vue|svelte|astro|dart|go|rb|java|kt|swift|rs|c|cc|cpp|cxx|h|hpp|cs|sql|sh|bash|zsh)"?$'

# ── Git context: the project's own repo, or a private shadow repo under .audit/
# so the gate works even when the project itself is NOT under git. The shadow
# never creates a .git in the project and never touches the user's history.
SHADOW="$A/.shadow"
IS_SHADOW=0
if git -C "$PROJ" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  SG() { git -C "$PROJ" "$@"; }
  # The project gained real git after a shadow was created. The gate ignores the
  # shadow from here on, but posttool_guard.sh still falls back to it — and a
  # baseline frozen months ago reports every line of every file as "new", so each
  # edit re-blocks on pre-existing code. Dead weight with teeth: drop it.
  [ -d "$SHADOW" ] && rm -rf "$SHADOW" 2>/dev/null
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

# glog <outcome> — append one line to .audit/gate.log (kept to the last 500).
glog() {
  echo "$(date +%s)|$1|${TOTAL:-0}|$(( $(date +%s) - GATE_T0 ))" >> "$A/gate.log" 2>/dev/null
  if [ "$(wc -l < "$A/gate.log" 2>/dev/null | tr -d ' ')" -gt 500 ] 2>/dev/null; then
    tail -n 500 "$A/gate.log" > "$A/gate.log.tmp" 2>/dev/null && mv "$A/gate.log.tmp" "$A/gate.log"
  fi
}

# clear_block_state: forget everything about previous blocks (clean / escape / no diff).
clear_block_state() {
  rm -f "$A/.rescan-blocked" "$A/.rescan-blockcount" "$A/.rescan-samediff" \
        "$A/.prev-issues.json" "$A/.rescan-filesums" "$A/.followup-files"
}

# emit_block: read a block-decision JSON on stdin, append "block N/5" so the model can
# see how close the gate is to releasing, print it. Falls back to the raw JSON.
emit_block() {
  local raw n sd
  raw=$(cat)
  n=$(cat "$A/.rescan-blockcount" 2>/dev/null); n=${n:-0}
  sd=$(cat "$A/.rescan-samediff" 2>/dev/null); sd=${sd:-0}
  printf '%s' "$raw" | NOTE=" [fcode gate: block ${n}/5 this session — it releases after 5 blocks, or after 3 blocks on an unchanged diff (now ${sd}/3). Fix the issues; do not stop early.]" \
    python3 -c 'import json,os,sys; d=json.load(sys.stdin); d["reason"]=d.get("reason","")+os.environ.get("NOTE",""); print(json.dumps(d))' 2>/dev/null \
    || printf '%s' "$raw"
}

# advance_baseline: only meaningful for the shadow — snapshot the state we just
# accepted as the new baseline so it isn't re-reported next turn.
#
# A STALE BASELINE IS THE SHADOW'S FAILURE MODE. A real git repo shrinks its own
# diff because the user commits; nobody commits for the shadow. So every turn the
# gate releases WITHOUT advancing leaves those files "changed" forever, the next
# edit adds to them, and the scan set grows without bound until each turn is a
# full-project rescan that times out. Hence: advance on every release path, not
# just the clean one.
#
# When the scan set was truncated, fold in ONLY the files actually scanned — the
# deferred ones must stay pending, never be silently accepted unverified.
advance_baseline() {
  [ "$IS_SHADOW" = "1" ] || return 0
  if [ "$TRUNCATED" = "1" ]; then
    printf '%s\n' "$CH" | while IFS= read -r f; do
      [ -n "$f" ] && SG add -A -- "$f" >/dev/null 2>&1
    done
  else
    SG add -A >/dev/null 2>&1
  fi
  SG -c user.email=fcode@local -c user.name=fcode commit -qm pass --allow-empty >/dev/null 2>&1
  # Each advance writes a whole-tree snapshot. Unpruned, the object store and the
  # reflog grow forever and every later `git status` pays for it — the same slow
  # rot, just one layer down. GC every 25th commit (cheap, amortised).
  N=$(SG rev-list --count HEAD 2>/dev/null); case "$N" in ''|*[!0-9]*) N=0 ;; esac
  if [ "$N" -gt 0 ] && [ $((N % 25)) -eq 0 ]; then
    SG -c gc.reflogExpire=now -c gc.reflogExpireUnreachable=now \
       gc --prune=now --quiet >/dev/null 2>&1
  fi
}

# Names of changed code files (hidden excluded except .env*/.github, code extensions only).
list_changed() {
  SG status --porcelain 2>/dev/null \
    | grep -vE "$FILT" | grep -iE "$EXT" \
    | sed -e 's/^...//' -e 's/.* -> //' -e 's/^"//' -e 's/"$//'
}

FULL=$(list_changed)
# No source-code change this turn → nothing to gate on.
[ -z "$FULL" ] && { clear_block_state; rm -f "$A/.changed-files-deferred"; exit 0; }

# ── Runaway-diff cap ─────────────────────────────────────────────────────────
# One turn's scan must have a bounded cost. Without this the shadow's scan set is
# open-ended: a project that has drifted far from its baseline hands the LLM
# rescan hundreds of files, which is slower than the 480s budget, so it times out,
# blocks, and comes back even bigger next turn — a gate that never terminates.
# Keep the most recently touched files (that is this turn's actual work) and defer
# the rest. Deferred files are NOT dropped: advance_baseline only folds in what was
# scanned, so the backlog drains one slice per turn until the diff is tight again.
#
# SHADOW ONLY — and that is not a shortcut. Draining depends on a baseline that can
# advance, and advance_baseline is a no-op for a real repo (the gate must never
# commit for the user). Capping there would not defer files, it would STARVE them:
# the same newest slice wins every turn while the rest is never scanned at all. In
# a real repo the diff is bounded by the user committing, and an oversized one is
# already handled by the rescan timeout → fail-closed block → escape hatch.
MAXF="${FCODE_MAX_DIFF_FILES:-40}"
case "$MAXF" in ''|*[!0-9]*) MAXF=40 ;; esac
# Probe GNU first: `stat -c` does not exist on BSD/macOS (clean failure), whereas
# `stat -f` means "filesystem status" on GNU and would succeed with useless output.
if stat -c %Y . >/dev/null 2>&1; then _mtime() { stat -c %Y "$1" 2>/dev/null; }
else                                  _mtime() { stat -f %m "$1" 2>/dev/null; }; fi

CH="$FULL"
TRUNCATED=0
rm -f "$A/.changed-files-deferred"
TOTAL=$(printf '%s\n' "$FULL" | wc -l | tr -d ' ')
if [ "$IS_SHADOW" = "1" ] && [ "$MAXF" -gt 0 ] && [ "$TOTAL" -gt "$MAXF" ]; then
  TRUNCATED=1
  CH=$(cd "$PROJ" 2>/dev/null && printf '%s\n' "$FULL" | while IFS= read -r f; do
         printf '%s\t%s\n' "$(_mtime "$f" || echo 0)" "$f"
       done | sort -rn | cut -f2- | head -n "$MAXF")
  # Never truncate silently — a bounded scan that looks like a full one would read
  # as "all clear" when most of the diff was never opened.
  printf '%s\n' "$FULL" | grep -vxF "$CH" > "$A/.changed-files-deferred" 2>/dev/null
fi

# Fingerprint the CONTENT of every changed file (not just their names, and not just
# the scanned slice) so ANY edit re-triggers the gate even while a backlog drains.
CUR=$(cd "$PROJ" 2>/dev/null && printf '%s\n' "$FULL" | while IFS= read -r f; do
        if [ -f "$f" ]; then cksum "$f" 2>/dev/null; else echo "DEL $f"; fi
      done | cksum | awk '{print $1}')

# This exact diff already scanned CLEAN → allow. Clear any stale block state as
# well: reverting back to a known-clean diff must not leave a block counter that
# later trips the hard cap early on an unrelated diff.
if [ "$CUR" = "$(cat "$A/.rescan-sig" 2>/dev/null)" ]; then
  clear_block_state
  glog cached-clean
  advance_baseline   # verified clean → bank it, or these files trail the diff forever
  exit 0
fi

# bank_escaped: an escape hatch releases the turn with findings still unresolved.
# Those findings live ONLY in scan-issues.json — a gate-mode rescan never writes
# .audit/findings/ — and the next scan wipes that file. Releasing without saving
# them first silently destroys the very issues the gate blocked 3-5 turns over.
# Merge them into escaped-issues.json (deduped) so /audit fix can still see them.
bank_escaped() {
  [ -s "$A/scan-issues.json" ] || return 0
  python3 - "$A/scan-issues.json" "$A/escaped-issues.json" "${BANK_SEV:-}" <<'BANK' 2>/dev/null
import json, sys


def issues(path):
    try:
        d = json.load(open(path))
    except Exception:
        return []
    return d.get("issues", []) if isinstance(d, dict) else []


def key(i):
    return (str(i.get("file", "")), str(i.get("severity", "")).upper(),
            str(i.get("description") or i.get("summary") or ""))


new = issues(sys.argv[1])
if len(sys.argv) > 3 and sys.argv[3]:
    want = set(sys.argv[3].split(","))
    new = [i for i in new if str(i.get("severity", "")).upper() in want]
if not new:
    sys.exit(0)
kept = issues(sys.argv[2])
seen = {key(i) for i in kept}
for i in new:
    if key(i) not in seen:
        seen.add(key(i))
        kept.append(i)
json.dump({"issues": kept}, open(sys.argv[2], "w"), indent=2)
BANK
}

# Hard cap: too many consecutive blocks → give up so we never trap the session.
BC=$(cat "$A/.rescan-blockcount" 2>/dev/null); BC=${BC:-0}
case "$BC" in ''|*[!0-9]*) BC=0 ;; esac
if [ "$BC" -ge 5 ]; then
  clear_block_state
  # Releasing means accepting this state — so bank it as the baseline too. Leaving
  # it unbanked is what makes an escaped diff haunt every later turn: it is still
  # "changed", it still gets rescanned, and it still blocks. BC>=5 is specifically
  # the case where the model kept EDITING and kept failing, so an unbanked diff
  # would also keep growing. Save the findings first — banking must not lose them.
  bank_escaped
  glog escape-hardcap
  advance_baseline
  exit 0
fi

# Escape: only after the SAME diff has been blocked 3 consecutive times with no
# change at all — one warning is too easy to shrug off; three unchanged retries
# means either an unfixable false-positive or a deliberate stall, so release
# rather than trap the session. Any edit resets this (content fingerprint changes).
SAME=$(cat "$A/.rescan-samediff" 2>/dev/null); SAME=${SAME:-0}
case "$SAME" in ''|*[!0-9]*) SAME=0 ;; esac
if [ "$CUR" = "$(cat "$A/.rescan-blocked" 2>/dev/null)" ] && [ "$SAME" -ge 3 ]; then
  clear_block_state
  bank_escaped
  glog escape-samediff
  advance_baseline   # same reasoning as the hard cap above
  exit 0
fi

# scan_ok <file> — 0 only if it parses as {"issues":[...]}.
scan_ok() {
  python3 - "$1" <<'OK' 2>/dev/null
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(1)
if not (isinstance(d, dict) and isinstance(d.get("issues"), list)):
    sys.exit(1)
# An EMPTY verdict only counts once the rescan stamped "complete": true. The file is
# pre-cleared with complete:false, so an untouched file (model forgot to write, or its
# write was lost) is "not verified", never "clean". Non-empty issues stand on their own.
sys.exit(0 if d["issues"] or d.get("complete") is True else 1)
OK
}

# record_block: remember this diff was blocked; count consecutive same-diff blocks.
record_block() {
  glog "block-${1:-findings}"
  if [ "$CUR" = "$(cat "$A/.rescan-blocked" 2>/dev/null)" ]; then
    echo $((SAME + 1)) > "$A/.rescan-samediff"
  else
    echo 1 > "$A/.rescan-samediff"
  fi
  echo "$CUR" > "$A/.rescan-blocked"
  echo $((BC + 1)) > "$A/.rescan-blockcount"
  # Findings block: remember the verdict and a checksum per file, so the NEXT rescan
  # can re-check these issues and sweep only what the model edited in response.
  if [ "${1:-findings}" = "findings" ] && scan_ok "$A/scan-issues.json"; then
    cp "$A/scan-issues.json" "$A/.prev-issues.json" 2>/dev/null
    ( cd "$PROJ" 2>/dev/null && printf '%s\n' "$FULL" | while IFS= read -r f; do
        [ -f "$f" ] && printf '%s\t%s\n' "$(cksum < "$f" | awk '{print $1}')" "$f"
      done ) > "$A/.rescan-filesums" 2>/dev/null
  fi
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

# verify_preexisting — reads verify-code output on stdin; succeeds only when every
# failure line in it was already in verify-baseline.log, i.e. this change added no
# new failure. Timing figures are stripped so "in 0.31s" vs "in 0.29s" still match;
# counts are kept, so "2 failed" vs "1 failed" is new. Fails closed: no baseline or
# no recognisable failure line → treated as new.
verify_preexisting() {
  [ -s "$A/verify-baseline.log" ] || return 1
  python3 -c '
import re, sys
fail = re.compile(r"fail|error|✗|✖", re.I)
timing = re.compile(r"\(?\b\d+(\.\d+)?\s*(ms|s|sec|seconds)\b\)?")
def failures(text):
    return {timing.sub("", l).strip() for l in text.splitlines() if fail.search(l)}
base = failures(open(sys.argv[1], encoding="utf-8", errors="replace").read())
cur = failures(sys.stdin.read())
sys.exit(0 if cur and cur <= base else 1)' "$A/verify-baseline.log"
}

# ── Deterministic verify (opt-in) ────────────────────────────────────────────
# If the project declares its own check command in .audit/verify-code (e.g.
# "npx tsc --noEmit && npm test --silent" or "python -m pytest -q"), run it
# FIRST: it is deterministic and catches transitive (2+ hop) breakage the
# 1-hop AI scan cannot see — and a failure blocks before spending an LLM call.
# Timeout: FCODE_VERIFY_TIMEOUT seconds (default 300); timeout counts as fail.
# A red suite that was already red before the fix (verify-baseline.log) does not
# block — the fix did not cause it — but a timeout (SIGALRM → 142) always does.
if [ -s "$A/verify-code" ]; then
  VOUT=$( (cd "$PROJ" && timed "${FCODE_VERIFY_TIMEOUT:-300}" bash "$A/verify-code") 2>&1 )
  VRC=$?
  if [ "$VRC" -eq 0 ]; then
    rm -f "$A/verify-baseline.log" "$A/verify-baseline.json"   # old failures gone
  elif [ "$VRC" -ne 142 ] && printf '%s' "$VOUT" | verify_preexisting; then
    glog verify-preexisting
  else
    record_block verify
    printf '%s' "$VOUT" | tail -c 1200 | VRC="$VRC" python3 -c 'import json,os,sys; tail=sys.stdin.buffer.read().decode("utf-8","replace"); print(json.dumps({"decision":"block","reason":"[fcode] .audit/verify-code failed (exit "+os.environ["VRC"]+") - the project typecheck/tests reject this change (this catches breakage beyond the diff, at any depth). FIX the failures, then finish. Output tail:\n"+tail}))' | emit_block
    exit 0
  fi
fi

# (Re)scan this diff. Needs the claude CLI to run the LLM rescan.
if ! command -v claude >/dev/null 2>&1; then
  # record_block first — otherwise the escape counters never advance and a host
  # with no claude on PATH would trap the turn forever with no way to release.
  record_block no-cli
  printf '{"decision":"block","reason":"[fcode] You changed code but /audit-rescan has not run and the claude CLI is unavailable. Run /audit-rescan manually, fix any CRITICAL/HIGH issues, then finish."}' | emit_block
  exit 0
fi

# Follow-up mode: the previous turn of THIS gate blocked on findings and the model has
# edited since. Hand the rescan (a) those findings to re-check and (b) only the files
# changed since, so it does not re-sweep code it already cleared. No usable previous
# verdict → plain full rescan of the diff.
rm -f "$A/.followup-files"
if [ -s "$A/.prev-issues.json" ] && [ -s "$A/.rescan-filesums" ]; then
  : > "$A/.followup-files"
  (cd "$PROJ" 2>/dev/null && printf '%s\n' "$CH" | while IFS= read -r f; do
     [ -f "$f" ] || continue
     now=$(cksum < "$f" | awk '{print $1}')
     old=$(awk -F'\t' -v f="$f" '$2==f{print $1; exit}' "$A/.rescan-filesums")
     [ "$now" = "$old" ] || printf '%s\n' "$f"
   done) >> "$A/.followup-files" 2>/dev/null
fi

# FCODE_RESCAN_MODEL — the scan model is the single biggest lever on how long the
# main session sits blocked. Unset → inherit the session default (most thorough).
# Set to a faster alias (e.g. "sonnet", "haiku") to trade some depth for latency.
# Deliberately unquoted below so the flag splits into two argv entries; a model
# alias never contains whitespace. Empty → expands to nothing (bash 3.2 safe).
MODEL_OPT=""
[ -n "${FCODE_RESCAN_MODEL:-}" ] && MODEL_OPT="--model ${FCODE_RESCAN_MODEL}"

# run_rescan <timeout> — one headless rescan; returns its exit code.
run_rescan() {
  printf '{"issues":[],"complete":false}' > "$A/scan-issues.json"   # clear stale verdict; the rescan must stamp complete:true
  printf '%s\n' "$CH" > "$A/.changed-files" 2>/dev/null   # authoritative diff list (git-free)
  local rc=0
  # shellcheck disable=SC2086
  ( cd "$PROJ" && FCODE_RESCAN_RUNNING=1 timed "$1" claude -p "/audit-rescan" $MODEL_OPT --dangerously-skip-permissions >/dev/null 2>&1 ) || rc=$?
  rm -f "$A/.changed-files"      # consumed — never leave it to go stale for a manual run
  return $rc
}

RESCAN_T="${FCODE_RESCAN_TIMEOUT:-480}"
RRC=0
run_rescan "$RESCAN_T" || RRC=$?

# One retry for a crash / timeout / unreadable verdict — but only if the Stop hook's own
# budget still has room. A retry that would run past FCODE_HOOK_TIMEOUT gets the hook
# SIGKILLed before it can emit a block, i.e. fail-OPEN, so the retry is clamped to
# what is left (minus a 30s margin) and skipped under 120s.
if [ "$RRC" -ne 0 ] || ! scan_ok "$A/scan-issues.json"; then
  LEFT=$(( ${FCODE_HOOK_TIMEOUT:-900} - ( $(date +%s) - GATE_T0 ) - 30 ))
  if [ "$LEFT" -ge 120 ]; then
    RT=$RESCAN_T; [ "$LEFT" -lt "$RT" ] && RT=$LEFT
    glog rescan-retry
    RRC=0
    run_rescan "$RT" || RRC=$?
  fi
fi
rm -f "$A/.followup-files"

# Fail CLOSED: a crash / timeout (non-zero exit) is NOT "clean". scan-issues.json
# is still the pre-cleared empty file, so reading it would wrongly PASS. Block
# instead — the diff was never actually verified.
if [ "$RRC" -ne 0 ]; then
  record_block rescan-crash
  printf '{"decision":"block","reason":"[fcode] audit-rescan did not complete (exit '"$RRC"' — crash or timeout), so this change has NOT been verified. Run /audit-rescan manually, fix any issues, then finish."}' | emit_block
  exit 0
fi

# Gate on CRITICAL and HIGH (plus MEDIUM when FCODE_BLOCK_MEDIUM=1) — read the full scan, not just open-issues.
VERDICT=$(python3 - "$A/scan-issues.json" <<'PY'
import json, os, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    d = None
# An unreadable or unstamped-empty verdict is NOT a clean verdict. The file is
# pre-cleared to {"issues":[],"complete":false} before the scan, so garbage — or an
# empty list still missing "complete": true — means the rescan exited 0 without
# leaving anything we can trust (it never wrote, or the write was lost): the diff was
# never verified. Same reasoning as the crash/timeout path above: fail CLOSED.
if (not isinstance(d, dict) or not isinstance(d.get("issues"), list)
        or (not d["issues"] and d.get("complete") is not True)):
    print(json.dumps({"decision": "block", "reason":
          "[fcode] audit-rescan finished but .audit/scan-issues.json is unreadable or "
          "was never marked complete, "
          "so this change has NOT been verified. Run /audit-rescan manually, fix any "
          "issues, then finish."}))
    sys.exit(0)
# MEDIUM blocks only with FCODE_BLOCK_MEDIUM=1; otherwise it is banked after a clean pass.
BLOCK = ("CRITICAL", "HIGH", "MEDIUM") if os.environ.get("FCODE_BLOCK_MEDIUM") == "1" else ("CRITICAL", "HIGH")
iss = [i for i in d["issues"] if str(i.get("severity", "")).upper() in BLOCK]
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
reason = ("[fcode] audit-rescan found %d unresolved issue(s) — %s — in your new code. "
          "FIX all of them before finishing (full report in .audit/report.md):\n%s%s"
          % (len(iss), "/".join(BLOCK), "\n".join(rows), extra))
print(json.dumps({"decision": "block", "reason": reason}))
PY
)

if [ -n "$VERDICT" ]; then
  record_block
  printf '%s' "$VERDICT" | emit_block
  exit 0
fi

# Not blocking on MEDIUM → keep them where /audit fix will find them (it reclaims
# escaped-issues.json), instead of dropping them with the next scan's wipe.
[ "${FCODE_BLOCK_MEDIUM:-0}" = "1" ] || BANK_SEV=MEDIUM bank_escaped

# Clean → record the pass, advance the shadow baseline, clear block state, allow.
# The sig short-circuits a future turn on this exact fingerprint — only honest when
# the WHOLE diff was scanned. With a deferred backlog, drop it so the next turn
# really does come back and scan the next slice.
if [ "$TRUNCATED" = "1" ]; then rm -f "$A/.rescan-sig"; else echo "$CUR" > "$A/.rescan-sig"; fi
glog clean
advance_baseline
clear_block_state
exit 0
