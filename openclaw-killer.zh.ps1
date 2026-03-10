# openclaw-clean.zh.ps1 - 彻底清理 Windows 上 OpenClaw 的所有残留
# 注意：在 Windows PowerShell 5.1 下需将本文件另存为 UTF-8 BOM 编码
#       VS Code 操作：右下角编码 → 通过编码保存 → UTF-8 with BOM
#       PowerShell 7+（pwsh）原生支持 UTF-8，无需 BOM。
#
# 用法: .\openclaw-killer.zh.ps1 [-DryRun] [-Yes] [-Verbose]
#   -DryRun   仅扫描，不删除任何文件
#   -Yes      跳过确认提示，直接执行
#   -Verbose  打印每个被删除的文件路径

[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$Yes
)

$ErrorActionPreference = "Continue"

# 设置控制台输出编码为 UTF-8，确保中文正常显示
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# 日志函数（带时间戳）
function ts { Get-Date -Format 'HH:mm:ss' }

function log_ok   { param($m) Write-Host "$(ts) " -NoNewline; Write-Host "OK  $m" -ForegroundColor Green }
function log_skip { param($m) Write-Host "$(ts)  -  $m" -ForegroundColor DarkGray }
function log_warn { param($m) Write-Host "$(ts) " -NoNewline; Write-Host "WN  $m" -ForegroundColor Yellow }
function log_err  { param($m) Write-Host "$(ts) " -NoNewline; Write-Host "ER  $m" -ForegroundColor Red }
function log_info { param($m) Write-Host "$(ts) " -NoNewline; Write-Host ">   $m" -ForegroundColor Cyan }

# 计算目录或文件大小
function Get-ItemSize {
    param($Path)
    if (-not (Test-Path $Path)) { return "0" }
    $bytes = 0
    if (Test-Path $Path -PathType Container) {
        $bytes = (Get-ChildItem $Path -Recurse -Force -ErrorAction SilentlyContinue |
                  Measure-Object -Property Length -Sum).Sum
    } else {
        $bytes = (Get-Item $Path -Force).Length
    }
    if ($null -eq $bytes -or $bytes -eq 0) { return "0 B" }
    if ($bytes -gt 1MB) { return "{0:N1} MB" -f ($bytes / 1MB) }
    if ($bytes -gt 1KB) { return "{0:N1} KB" -f ($bytes / 1KB) }
    return "$bytes B"
}

# 安全删除（支持 dry-run / verbose）
function Safe-Remove {
    param($Path, $Label)
    if (-not (Test-Path $Path)) {
        log_skip "不存在，跳过: $Label"
        return
    }
    $size = Get-ItemSize $Path
    if ($DryRun) {
        Write-Host "$(ts) " -NoNewline
        Write-Host "[dry-run] " -ForegroundColor Yellow -NoNewline
        Write-Host "将删除: $Label  " -NoNewline
        Write-Host "($size)" -ForegroundColor DarkGray
    } else {
        if ($VerbosePreference -eq 'Continue') { log_info "正在删除 $Path  ($size)" }
        Remove-Item -Path $Path -Recurse -Force -ErrorAction SilentlyContinue
        log_ok "已删除: $Label  (-$size)"
        $script:FreedItems += $size
        $script:FreedCount++
    }
}

# 横幅
Write-Host ""
Write-Host "+-------------------------------------+" -ForegroundColor White
Write-Host "|  openclaw-clean (Windows)           |" -ForegroundColor White
Write-Host "|  彻底清理 OpenClaw 的所有残留       |" -ForegroundColor White
Write-Host "+-------------------------------------+" -ForegroundColor White
if ($DryRun) {
    Write-Host ""
    Write-Host "  [DRY-RUN] 仅扫描，不会删除任何文件" -ForegroundColor Yellow
}
Write-Host ""

log_info "系统: Windows"

# 检测 CLI
$HasCLI = $null -ne (Get-Command openclaw -ErrorAction SilentlyContinue)
if ($HasCLI) { log_info "找到 OpenClaw CLI" } else { log_warn "未找到 OpenClaw CLI，将跳过 gateway 命令" }

# 扫描阶段：收集所有待清理目标
Write-Host ""
log_info "扫描中，请稍候..."

$StateDir = if ($env:OPENCLAW_STATE_DIR) { $env:OPENCLAW_STATE_DIR } else { "$env:USERPROFILE\.openclaw" }

$ScanTargets = New-Object System.Collections.Generic.List[hashtable]

function Scan-Add {
    param($Path, $Label)
    if (Test-Path $Path) {
        $script:ScanTargets.Add(@{ Path = $Path; Label = $Label; Size = (Get-ItemSize $Path) })
    }
}

Scan-Add $StateDir                                    "配置/状态目录 (.openclaw)"
Scan-Add "$env:USERPROFILE\.openclaw\gateway.cmd"     "gateway.cmd"

Get-ChildItem -Path $env:USERPROFILE -Directory -Filter ".openclaw-*" -ErrorAction SilentlyContinue | ForEach-Object {
    Scan-Add $_.FullName "额外 profile: $($_.Name)"
}

$tasks = Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like "OpenClaw*" }
foreach ($t in $tasks) {
    $ScanTargets.Add(@{ Path = "schtask:$($t.TaskName)"; Label = "计划任务: $($t.TaskName)"; Size = "-" })
}

# 显示扫描结果
Write-Host ""
if ($ScanTargets.Count -eq 0) {
    Write-Host "  未发现任何 OpenClaw 残留，系统已干净！" -ForegroundColor Green
    exit 0
}

Write-Host "  发现 $($ScanTargets.Count) 项待清理：" -ForegroundColor White
for ($i = 0; $i -lt $ScanTargets.Count; $i++) {
    $t = $ScanTargets[$i]
    Write-Host "  [$($i+1)] $($t.Label)  " -NoNewline
    Write-Host "($($t.Size))" -ForegroundColor DarkGray
}
Write-Host ""

if ($DryRun) {
    Write-Host "  Dry-run 结束。去掉 -DryRun 参数重新运行以执行清理。" -ForegroundColor Yellow
    Write-Host ""
    exit 0
}

# 确认提示
if (-not $Yes) {
    $answer = Read-Host "  确认删除以上所有内容？[y/N]"
    if ($answer -notmatch '^[Yy]$') { Write-Host "  已取消。"; exit 0 }
}
Write-Host ""

# 执行清理
$script:FreedItems = @()
$script:FreedCount = 0

log_info "停止 OpenClaw 网关服务..."
if ($HasCLI) {
    try { openclaw gateway stop 2>$null;      log_ok "gateway stop"      } catch { log_warn "gateway stop 失败（可能已停止）" }
    try { openclaw gateway uninstall 2>$null; log_ok "gateway uninstall" } catch { log_warn "gateway uninstall 失败" }
} else {
    foreach ($t in $tasks) {
        try { Stop-ScheduledTask -TaskName $t.TaskName -ErrorAction SilentlyContinue; log_ok "停止任务: $($t.TaskName)" } catch {}
    }
}
Write-Host ""

log_info "清理文件..."
foreach ($t in $ScanTargets) {
    if ($t.Path.StartsWith("schtask:")) {
        $taskName = $t.Path.Substring(8)
        schtasks /Delete /F /TN $taskName 2>$null | Out-Null
        log_ok "已删除计划任务: $taskName"
        $script:FreedCount++
    } else {
        Safe-Remove $t.Path $t.Label
    }
}
Write-Host ""

log_info "卸载 CLI 包..."
$cliDone = $false
foreach ($pm in @('npm','pnpm','bun')) {
    if (Get-Command $pm -ErrorAction SilentlyContinue) {
        try {
            switch ($pm) {
                'npm'  { $r = npm list -g openclaw 2>$null;  if ($LASTEXITCODE -eq 0) { npm rm -g openclaw;      $cliDone=$true } }
                'pnpm' { $r = pnpm list -g openclaw 2>$null; if ($LASTEXITCODE -eq 0) { pnpm remove -g openclaw; $cliDone=$true } }
                'bun'  { bun remove -g openclaw 2>$null; $cliDone=$true }
            }
            if ($cliDone) { log_ok "已通过 $pm 卸载 CLI"; break }
        } catch {}
    }
}
if (-not $cliDone) { log_warn "未能自动卸载 CLI（可能已手动删除或不是通过包管理器安装）" }
Write-Host ""

# 汇总报告
Write-Host "+-------------------------------------+" -ForegroundColor Green
Write-Host "|  清理完成！                         |" -ForegroundColor Green
Write-Host "+-------------------------------------+" -ForegroundColor Green
Write-Host ""
Write-Host "  共清理: " -NoNewline; Write-Host "$($script:FreedCount) 项" -ForegroundColor Green
if ($script:FreedItems.Count -gt 0) {
    Write-Host "  释放空间（估算）: " -NoNewline
    Write-Host ($script:FreedItems -join "  ") -ForegroundColor Green
}
Write-Host ""
Write-Host "  OpenClaw 已彻底从系统中移除。"
Write-Host ""

# 自我清理
$self = $MyInvocation.MyCommand.Path
if ($self -and (Test-Path $self)) {
    Remove-Item $self -Force -ErrorAction SilentlyContinue
    Write-Host "  (脚本已自动删除)" -ForegroundColor DarkGray
}
Write-Host ""
