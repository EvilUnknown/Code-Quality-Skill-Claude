#!/bin/bash
# fcode-agent.sh — install audit skills globally to ~/.claude/
#
# Usage:
#   ./fcode-agent.sh             → install/refresh skills in ~/.claude/
#   ./fcode-agent.sh --dry-run   → preview without writing
#   ./fcode-agent.sh --force     → overwrite existing RULES-CODE-QUALITY.md (loses user edits)
#   ./fcode-agent.sh --uninstall → remove skills + audit-installed hook blocks + permission grants
#
# Per-project setup is automatic: when you run /audit (or any audit skill)
# in a project that has no .audit/ yet, the skill bootstraps it on first call.
#
# Hook blocks installed by this script are tagged with a marker so re-install
# atomically replaces old blocks (no accumulation) and --uninstall can clean them up.
#
# Structure — this entry script only orchestrates; implementation is split out:
#   lib/ui.sh              console colors + banner / step / ok / warn helpers
#   lib/fs.sh              write_file / copy_tree + outcome counters
#   lib/install.sh         do_install   — install / refresh flow
#   lib/uninstall.sh       do_uninstall — removal flow
#   scripts/merge_hooks.py settings.json hook merge / remove / count (JSON surgery)

set -euo pipefail

VERSION="3.1.2"
HOOK_MARKER="FCODE_QUALITY_MARKER"
BRAND="FCode Quality"

# ── Paths ───────────────────────────────────────────────────────────
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
SOURCE_HOME="$SCRIPT_DIR/bundle"
TARGET_HOME="${HOME}/.claude"

# ── Load helpers ────────────────────────────────────────────────────
. "$SCRIPT_DIR/lib/ui.sh"
. "$SCRIPT_DIR/lib/fs.sh"

# ── Parse args ──────────────────────────────────────────────────────
DRY_RUN=0
UNINSTALL=0
FORCE=0

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --uninstall) UNINSTALL=1 ;;
    --force) FORCE=1 ;;
    --help|-h)
      sed -n '2,11p' "$0" | sed -E 's|^# ?||'
      exit 0
      ;;
    -*)
      echo "Unknown flag: $arg"
      exit 1
      ;;
    *)
      echo -e "${YELLOW:-}⚠ This installer no longer accepts a project path.${NC:-}"
      echo "  Per-project .audit/ bootstrap now runs automatically on first /audit call,"
      echo "  or manually via:  python3 ~/.claude/skills/audit/scripts/render.py bootstrap"
      exit 1
      ;;
  esac
done

# ── Banner ──────────────────────────────────────────────────────────
_mode="install"
[ "$DRY_RUN" = "1" ] && _mode="dry-run"
[ "$UNINSTALL" = "1" ] && _mode="uninstall"
banner "$_mode"
unset _mode

# ── Pre-flight: python3 required ────────────────────────────────────
if ! command -v python3 >/dev/null 2>&1; then
  printf "  ${RED}✗ python3 not found${NC}\n"
  hint "Install Python 3 first (render.py + JSON merger require it)"
  hint "macOS:  brew install python3"
  hint "Debian: sudo apt install python3"
  echo
  exit 1
fi

# ── Validate sources ────────────────────────────────────────────────
if [ ! -d "$SOURCE_HOME/skills" ] && [ "$UNINSTALL" = "0" ]; then
  printf "  ${RED}✗ Source not found:${NC} %s\n" "$SOURCE_HOME/skills"
  hint "Run fcode-agent.sh from inside the repo root (next to bundle/)."
  echo
  exit 1
fi

# ── Hook block manager: delegate JSON surgery to merge_hooks.py ──────
# manage_hooks <install|remove> — replace by marker, never accumulate. Idempotent.
manage_hooks() {
  python3 "$SCRIPT_DIR/scripts/merge_hooks.py" \
    "$SOURCE_HOME/settings.json" "$TARGET_HOME/settings.json" "$1" "$HOOK_MARKER"
}

# ── Dispatch ────────────────────────────────────────────────────────
. "$SCRIPT_DIR/lib/install.sh"
. "$SCRIPT_DIR/lib/uninstall.sh"

if [ "$UNINSTALL" = "1" ]; then
  do_uninstall
else
  do_install
fi
