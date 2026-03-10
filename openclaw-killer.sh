#!/bin/bash
# openclaw-clean — 彻底清理 OpenClaw 的所有痕迹
# 用法: openclaw-clean [-n|--dry-run] [-y|--yes] [-v|--verbose]
#   -n / --dry-run   只扫描，不删除任何文件
#   -y / --yes       跳过确认提示，直接执行
#   -v / --verbose   打印每个被删除的文件路径

set -euo pipefail

# ── 颜色 ──────────────────────────────────────────
C_RESET='\033[0m'
C_BOLD='\033[1m'
C_RED='\033[0;31m'
C_GREEN='\033[0;32m'
C_YELLOW='\033[0;33m'
C_CYAN='\033[0;36m'
C_DIM='\033[2m'

# ── 日志函数（带时间戳）──────────────────────────
ts()      { date '+%H:%M:%S'; }
log_ok()  { echo -e "$(ts) ${C_GREEN}✔${C_RESET}  $*"; }
log_skip(){ echo -e "$(ts) ${C_DIM}–  $*${C_RESET}"; }
log_warn(){ echo -e "$(ts) ${C_YELLOW}⚠${C_RESET}  $*"; }
log_err() { echo -e "$(ts) ${C_RED}✖${C_RESET}  $*" >&2; }
log_info(){ echo -e "$(ts) ${C_CYAN}›${C_RESET}  $*"; }

# ── 解析参数 ─────────────────────────────────────
DRY_RUN=false
AUTO_YES=false
VERBOSE=false

for arg in "$@"; do
  case $arg in
    -n|--dry-run) DRY_RUN=true ;;
    -y|--yes)     AUTO_YES=true ;;
    -v|--verbose) VERBOSE=true ;;
    -h|--help)
      grep '^#' "$0" | head -5 | sed 's/^# \?//'
      exit 0 ;;
    *) log_err "未知参数: $arg"; exit 1 ;;
  esac
done

# ── 工具函数 ─────────────────────────────────────

# 计算目录或文件大小（返回人类可读字符串）
dir_size() {
  local path="$1"
  if [[ -d "$path" || -f "$path" ]]; then
    if command -v du &>/dev/null; then
      du -sh "$path" 2>/dev/null | cut -f1
    else
      echo "?"
    fi
  else
    echo "0"
  fi
}

# 安全删除（支持 dry-run / verbose）
safe_rm() {
  local target="$1"
  local label="${2:-$1}"
  if [[ ! -e "$target" ]]; then
    log_skip "不存在，跳过: $label"
    return
  fi
  local size
  size=$(dir_size "$target")
  if $DRY_RUN; then
    echo -e "$(ts) ${C_YELLOW}[dry-run]${C_RESET} 将删除 ${C_BOLD}$label${C_RESET}  ${C_DIM}($size)${C_RESET}"
  else
    $VERBOSE && log_info "删除 $target  ($size)"
    rm -rf "$target"
    log_ok "已删除: $label  ${C_DIM}(-$size)${C_RESET}"
    FREED_TOTAL="${FREED_TOTAL}${size} "
  fi
}

# ── Banner ────────────────────────────────────────
echo ""
echo -e "${C_BOLD}┌─────────────────────────────────────┐${C_RESET}"
echo -e "${C_BOLD}│      OpenClaw Clean  🦞→🗑️           │${C_RESET}"
echo -e "${C_BOLD}│   彻底清理 OpenClaw 的所有残留      │${C_RESET}"
echo -e "${C_BOLD}└─────────────────────────────────────┘${C_RESET}"
$DRY_RUN && echo -e "\n${C_YELLOW}  ★ DRY-RUN 模式：只扫描，不会删除任何文件 ★${C_RESET}"
echo ""

# ── 检测系统 ─────────────────────────────────────
OS_TYPE=""
if   [[ "$OSTYPE" == "darwin"*    ]]; then OS_TYPE="macos"
elif [[ "$OSTYPE" == "linux-gnu"* ]]; then OS_TYPE="linux"
else log_err "不支持的系统: $OSTYPE"; exit 1; fi
log_info "系统: $OS_TYPE"

# ── 检测 CLI ─────────────────────────────────────
HAS_CLI=false
command -v openclaw &>/dev/null && HAS_CLI=true
$HAS_CLI && log_info "找到 OpenClaw CLI" || log_warn "未找到 OpenClaw CLI，将跳过 gateway 命令"

# ── 扫描阶段：收集所有待清理目标 ─────────────────
echo ""
log_info "扫描中，请稍候..."

SCAN_ITEMS=()
SCAN_SIZES=()
TOTAL_FOUND=0

scan_add() {
  local path="$1"
  local label="${2:-$1}"
  if [[ -e "$path" ]]; then
    SCAN_ITEMS+=("$path|$label")
    local sz; sz=$(dir_size "$path")
    SCAN_SIZES+=("$sz")
    TOTAL_FOUND=$((TOTAL_FOUND + 1))
  fi
}

STATE_DIR="${OPENCLAW_STATE_DIR:-$HOME/.openclaw}"
scan_add "$STATE_DIR"                                           "配置/状态目录 (~/.openclaw)"
scan_add "$HOME/Library/LaunchAgents/ai.openclaw.gateway.plist" "macOS 启动项 (ai.openclaw)"
scan_add "$HOME/Library/LaunchAgents/com.openclaw.gateway.plist" "macOS 启动项 (com.openclaw，旧版)"
scan_add "$HOME/.config/systemd/user/openclaw-gateway.service"  "Linux systemd 服务"
scan_add "/Applications/OpenClaw.app"                           "macOS 桌面版 App"
for d in "$HOME"/.openclaw-*; do
  [[ -d "$d" ]] && scan_add "$d" "额外 profile: $(basename "$d")"
done

# 显示扫描结果
echo ""
if [[ $TOTAL_FOUND -eq 0 ]]; then
  echo -e "${C_GREEN}  ✔ 未发现任何 OpenClaw 残留，系统已干净！${C_RESET}"
  exit 0
fi

echo -e "${C_BOLD}  发现 $TOTAL_FOUND 项待清理：${C_RESET}"
for i in "${!SCAN_ITEMS[@]}"; do
  IFS='|' read -r path label <<< "${SCAN_ITEMS[$i]}"
  sz="${SCAN_SIZES[$i]}"
  echo -e "  ${C_DIM}[$((i+1))]${C_RESET} $label  ${C_DIM}($sz)${C_RESET}"
done
echo ""

$DRY_RUN && { echo -e "${C_YELLOW}  Dry-run 结束。如需真正清理，请去掉 -n 参数重新运行。${C_RESET}\n"; exit 0; }

# ── 确认提示 ─────────────────────────────────────
if ! $AUTO_YES; then
  echo -ne "${C_BOLD}  确认删除以上所有内容？[y/N] ${C_RESET}"
  read -r answer
  [[ "$answer" =~ ^[Yy]$ ]] || { echo "  已取消。"; exit 0; }
fi
echo ""

# ── 执行卸载 ─────────────────────────────────────
FREED_TOTAL=""

# 1. 停止并移除系统服务
log_info "停止 OpenClaw 网关服务..."
if $HAS_CLI; then
  openclaw gateway stop    2>/dev/null && log_ok "gateway stop"    || log_warn "gateway stop 失败（可能已停止）"
  openclaw gateway uninstall 2>/dev/null && log_ok "gateway uninstall" || log_warn "gateway uninstall 失败"
elif [[ "$OS_TYPE" == "macos" ]]; then
  launchctl bootout "gui/$UID/ai.openclaw.gateway"  2>/dev/null && log_ok "停止 launchd 服务" || true
  launchctl bootout "gui/$UID/com.openclaw.gateway" 2>/dev/null || true
elif [[ "$OS_TYPE" == "linux" ]]; then
  systemctl --user disable --now openclaw-gateway.service 2>/dev/null && log_ok "停止 systemd 服务" || true
  systemctl --user daemon-reload 2>/dev/null || true
fi
echo ""

# 2. 删除所有扫描到的文件/目录
log_info "清理文件..."
for item in "${SCAN_ITEMS[@]}"; do
  IFS='|' read -r path label <<< "$item"
  safe_rm "$path" "$label"
done
echo ""

# 3. 卸载 CLI
log_info "卸载 CLI 包..."
CLI_DONE=false
for pm in npm pnpm bun; do
  if command -v "$pm" &>/dev/null; then
    case $pm in
      npm)  npm list -g openclaw &>/dev/null && npm rm -g openclaw  && CLI_DONE=true ;;
      pnpm) pnpm list -g openclaw &>/dev/null && pnpm remove -g openclaw && CLI_DONE=true ;;
      bun)  bun remove -g openclaw 2>/dev/null && CLI_DONE=true ;;
    esac
    $CLI_DONE && { log_ok "已通过 $pm 卸载 CLI"; break; }
  fi
done
$CLI_DONE || log_warn "未能自动卸载 CLI（可能已手动删除或不是通过包管理器安装）"
echo ""

# ── 汇总报告 ─────────────────────────────────────
echo -e "${C_BOLD}┌─────────────────────────────────────┐${C_RESET}"
echo -e "${C_BOLD}│          清理完成  ✅                │${C_RESET}"
echo -e "${C_BOLD}└─────────────────────────────────────┘${C_RESET}"
echo ""
echo -e "  共清理: ${C_GREEN}$TOTAL_FOUND 项${C_RESET}"
[[ -n "$FREED_TOTAL" ]] && echo -e "  释放空间（估算）: ${C_GREEN}$FREED_TOTAL${C_RESET}"
echo ""
echo -e "  OpenClaw 已彻底从系统中移除。🦞"
echo ""

# ── 自我清理 ─────────────────────────────────────
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
[[ -f "$SELF" ]] && rm -f "$SELF" && echo -e "  ${C_DIM}(脚本已自动删除)${C_RESET}"
echo ""
