# ui.sh — console colors + UI helpers. Sourced by fcode-agent.sh (not executed).
# Depends on: BRAND, VERSION (set by the entry script before banner() is called).

# Colors (auto-disable when not a TTY or NO_COLOR set)
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  RED=$'\033[0;31m'; GREEN=$'\033[0;32m'; YELLOW=$'\033[0;33m'
  BLUE=$'\033[0;34m'; CYAN=$'\033[0;36m'; MAGENTA=$'\033[0;35m'
  BOLD=$'\033[1m'; DIM=$'\033[2m'; NC=$'\033[0m'
else
  RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; MAGENTA=''; BOLD=''; DIM=''; NC=''
fi

# Visual width: pad/lengths assume printable ASCII; box-drawing chars are 1 col each.
W=62  # banner inner-width

banner() {
  local subtitle="$1"  # "install" / "dry-run" / "uninstall"
  local title="${BRAND} · v${VERSION}"
  local left="╭─ ${title} "
  local right=" ${subtitle} ─╮"
  # how many ─ chars between left and right
  local fill_n=$(( W - ${#title} - ${#subtitle} - 8 ))
  (( fill_n < 4 )) && fill_n=4
  local fill; fill=$(printf '─%.0s' $(seq 1 $fill_n))
  echo
  printf "${CYAN}%s${NC}${DIM}%s${NC}${CYAN}%s${NC}\n" "$left" "$fill" "$right"
  printf "${CYAN}╰%s╯${NC}\n" "$(printf '─%.0s' $(seq 1 $((W - 2))))"
  echo
}

step() {  # step "<label>"  "<path-or-target>"
  printf "  ${BLUE}▸${NC} ${BOLD}%-10s${NC} ${DIM}%s${NC}\n" "$1" "$2"
}
ok()     { printf "    ${GREEN}·${NC} %s\n" "$1"; }
hint()   { printf "    ${DIM}· %s${NC}\n" "$1"; }
warn()   { printf "    ${YELLOW}⚠${NC} %s\n" "$1"; }
fail_l() { printf "    ${RED}✗${NC} %s\n" "$1"; }
rule()   { printf "  ${DIM}%s${NC}\n" "$(printf '─%.0s' $(seq 1 $((W - 2))))"; }
