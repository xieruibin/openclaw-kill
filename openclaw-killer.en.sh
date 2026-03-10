#!/bin/bash
# openclaw-clean - Remove every trace of OpenClaw
# Usage: openclaw-killer.en.sh [-n|--dry-run] [-y|--yes] [-v|--verbose]
#   -n / --dry-run   Scan only, do not delete anything
#   -y / --yes       Skip confirmation prompt
#   -v / --verbose   Print each deleted file path

set -euo pipefail

# ── Colors ────────────────────────────────────────
C_RESET='\033[0m'
C_BOLD='\033[1m'
C_GREEN='\033[0;32m'
C_YELLOW='\033[0;33m'
C_CYAN='\033[0;36m'
C_DIM='\033[2m'

# ── Logging (with timestamp) ──────────────────────
ts()       { date '+%H:%M:%S'; }
log_ok()   { echo -e "$(ts) ${C_GREEN}OK${C_RESET}  $*"; }
log_skip() { echo -e "$(ts) ${C_DIM}-   $*${C_RESET}"; }
log_warn() { echo -e "$(ts) ${C_YELLOW}WN${C_RESET}  $*"; }
log_err()  { echo -e "$(ts) ER  $*" >&2; }
log_info() { echo -e "$(ts) ${C_CYAN}>  ${C_RESET} $*"; }

# ── Parse arguments ───────────────────────────────
DRY_RUN=false
AUTO_YES=false
VERBOSE=false

for arg in "$@"; do
  case $arg in
    -n|--dry-run) DRY_RUN=true ;;
    -y|--yes)     AUTO_YES=true ;;
    -v|--verbose) VERBOSE=true ;;
    -h|--help)
      grep '^#' "$0" | head -6 | sed 's/^# \?//'
      exit 0 ;;
    *) log_err "Unknown argument: $arg"; exit 1 ;;
  esac
done

# ── Helpers ───────────────────────────────────────
dir_size() {
  local path="$1"
  if [[ -d "$path" || -f "$path" ]]; then
    command -v du &>/dev/null && du -sh "$path" 2>/dev/null | cut -f1 || echo "?"
  else
    echo "0"
  fi
}

safe_rm() {
  local target="$1" label="${2:-$1}"
  if [[ ! -e "$target" ]]; then
    log_skip "Not found, skip: $label"
    return
  fi
  local size; size=$(dir_size "$target")
  if $DRY_RUN; then
    echo -e "$(ts) ${C_YELLOW}[dry-run]${C_RESET} Would delete: ${C_BOLD}$label${C_RESET}  ${C_DIM}($size)${C_RESET}"
  else
    $VERBOSE && log_info "Deleting $target  ($size)"
    rm -rf "$target"
    log_ok "Removed: $label  ${C_DIM}(-$size)${C_RESET}"
    FREED_TOTAL="${FREED_TOTAL}${size} "
  fi
}

# ── Banner ────────────────────────────────────────
echo ""
echo -e "${C_BOLD}+-------------------------------------+${C_RESET}"
echo -e "${C_BOLD}|  openclaw-clean                     |${C_RESET}"
echo -e "${C_BOLD}|  Remove every trace of OpenClaw     |${C_RESET}"
echo -e "${C_BOLD}+-------------------------------------+${C_RESET}"
$DRY_RUN && echo -e "\n${C_YELLOW}  [DRY-RUN] Scan only - nothing will be deleted${C_RESET}"
echo ""

# ── Detect OS ─────────────────────────────────────
OS_TYPE=""
if   [[ "$OSTYPE" == "darwin"*    ]]; then OS_TYPE="macos"
elif [[ "$OSTYPE" == "linux-gnu"* ]]; then OS_TYPE="linux"
else log_err "Unsupported OS: $OSTYPE"; exit 1; fi
log_info "OS: $OS_TYPE"

# ── Detect CLI ────────────────────────────────────
HAS_CLI=false
command -v openclaw &>/dev/null && HAS_CLI=true
$HAS_CLI && log_info "OpenClaw CLI found" || log_warn "OpenClaw CLI not found, will skip gateway commands"

# ── Scan phase ────────────────────────────────────
echo ""
log_info "Scanning..."

SCAN_ITEMS=()
SCAN_SIZES=()
TOTAL_FOUND=0

scan_add() {
  local path="$1" label="${2:-$1}"
  if [[ -e "$path" ]]; then
    SCAN_ITEMS+=("$path|$label")
    SCAN_SIZES+=("$(dir_size "$path")")
    TOTAL_FOUND=$((TOTAL_FOUND + 1))
  fi
}

STATE_DIR="${OPENCLAW_STATE_DIR:-$HOME/.openclaw}"
scan_add "$STATE_DIR"                                            "Config/state dir (~/.openclaw)"
scan_add "$HOME/Library/LaunchAgents/ai.openclaw.gateway.plist" "macOS LaunchAgent (ai.openclaw)"
scan_add "$HOME/Library/LaunchAgents/com.openclaw.gateway.plist" "macOS LaunchAgent (com.openclaw, legacy)"
scan_add "$HOME/.config/systemd/user/openclaw-gateway.service"  "Linux systemd service"
scan_add "/Applications/OpenClaw.app"                           "macOS desktop app"
for d in "$HOME"/.openclaw-*; do
  [[ -d "$d" ]] && scan_add "$d" "Extra profile: $(basename "$d")"
done

# ── Show scan results ─────────────────────────────
echo ""
if [[ $TOTAL_FOUND -eq 0 ]]; then
  echo -e "${C_GREEN}  No OpenClaw remnants found. System is clean!${C_RESET}"
  exit 0
fi

echo -e "${C_BOLD}  Found $TOTAL_FOUND item(s) to remove:${C_RESET}"
for i in "${!SCAN_ITEMS[@]}"; do
  IFS='|' read -r path label <<< "${SCAN_ITEMS[$i]}"
  echo -e "  ${C_DIM}[$((i+1))]${C_RESET} $label  ${C_DIM}(${SCAN_SIZES[$i]})${C_RESET}"
done
echo ""

$DRY_RUN && { echo -e "${C_YELLOW}  Dry-run complete. Re-run without -n to actually remove.${C_RESET}\n"; exit 0; }

# ── Confirmation ──────────────────────────────────
if ! $AUTO_YES; then
  echo -ne "${C_BOLD}  Delete all of the above? [y/N] ${C_RESET}"
  read -r answer
  [[ "$answer" =~ ^[Yy]$ ]] || { echo "  Cancelled."; exit 0; }
fi
echo ""

# ── Execute cleanup ───────────────────────────────
FREED_TOTAL=""

log_info "Stopping OpenClaw gateway service..."
if $HAS_CLI; then
  openclaw gateway stop      2>/dev/null && log_ok "gateway stop"      || log_warn "gateway stop failed (may already be stopped)"
  openclaw gateway uninstall 2>/dev/null && log_ok "gateway uninstall" || log_warn "gateway uninstall failed"
elif [[ "$OS_TYPE" == "macos" ]]; then
  launchctl bootout "gui/$UID/ai.openclaw.gateway"  2>/dev/null && log_ok "Stopped launchd service" || true
  launchctl bootout "gui/$UID/com.openclaw.gateway" 2>/dev/null || true
elif [[ "$OS_TYPE" == "linux" ]]; then
  systemctl --user disable --now openclaw-gateway.service 2>/dev/null && log_ok "Stopped systemd service" || true
  systemctl --user daemon-reload 2>/dev/null || true
fi
echo ""

log_info "Removing files..."
for item in "${SCAN_ITEMS[@]}"; do
  IFS='|' read -r path label <<< "$item"
  safe_rm "$path" "$label"
done
echo ""

log_info "Uninstalling CLI package..."
CLI_DONE=false
for pm in npm pnpm bun; do
  if command -v "$pm" &>/dev/null; then
    case $pm in
      npm)  npm list -g openclaw &>/dev/null  && npm rm -g openclaw   && CLI_DONE=true ;;
      pnpm) pnpm list -g openclaw &>/dev/null && pnpm remove -g openclaw && CLI_DONE=true ;;
      bun)  bun remove -g openclaw 2>/dev/null && CLI_DONE=true ;;
    esac
    $CLI_DONE && { log_ok "CLI uninstalled via $pm"; break; }
  fi
done
$CLI_DONE || log_warn "CLI auto-uninstall skipped (may have been removed manually)"
echo ""

# ── Summary ───────────────────────────────────────
echo -e "${C_BOLD}+-------------------------------------+${C_RESET}"
echo -e "${C_GREEN}${C_BOLD}|  Cleanup complete!                  |${C_RESET}"
echo -e "${C_BOLD}+-------------------------------------+${C_RESET}"
echo ""
echo -e "  Items removed:  ${C_GREEN}$TOTAL_FOUND${C_RESET}"
[[ -n "$FREED_TOTAL" ]] && echo -e "  Space freed:    ${C_GREEN}$FREED_TOTAL${C_RESET}"
echo ""
echo "  OpenClaw has been fully removed from this system."
echo ""

# ── Self-cleanup ──────────────────────────────────
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
[[ -f "$SELF" ]] && rm -f "$SELF" && echo -e "  ${C_DIM}(This script has deleted itself)${C_RESET}"
echo ""
