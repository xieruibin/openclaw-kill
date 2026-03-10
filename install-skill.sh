#!/bin/bash
# install-skill.sh — 将 openclaw-clean 注册为 OpenClaw Skill

set -e

# 检查 OpenClaw CLI
if ! command -v openclaw &>/dev/null; then
    echo "未检测到 OpenClaw CLI，请先安装 OpenClaw。"
    echo "也可直接运行 ./openclaw-killer.sh 手动清理。"
    exit 1
fi

SKILL_DIR="$HOME/.openclaw/skills/openclaw-clean"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "安装目录: $SKILL_DIR"
mkdir -p "$SKILL_DIR"

# 复制脚本和配置
for f in openclaw-killer.sh openclaw-killer.en.sh openclaw-killer.zh.ps1 openclaw-killer.ps1 skill.json; do
    if [[ -f "$SCRIPT_DIR/$f" ]]; then
        cp "$SCRIPT_DIR/$f" "$SKILL_DIR/"
        echo "  已安装: $f"
    fi
done
cp "$SCRIPT_DIR/openclaw-killer.skill.md" "$SKILL_DIR/README.md"
echo "  已安装: README.md"

echo ""
echo "安装完成！在 OpenClaw 中说 '清理 OpenClaw' 即可触发。"
echo ""
