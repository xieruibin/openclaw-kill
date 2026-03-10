# openclaw-clean.ps1 - Completely remove OpenClaw from Windows
# Usage: .\openclaw-killer.ps1 [-DryRun] [-Yes] [-Verbose]
#   -DryRun   Scan only, do not delete anything
#   -Yes      Skip confirmation prompt
#   -Verbose  Print each deleted file path

[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$Yes
)

$ErrorActionPreference = "Continue"

# ── Logging (with timestamp) ──────────────────────
function ts { Get-Date -Format 'HH:mm:ss' }

function log_ok   { param($m) Write-Host "$(ts) " -NoNewline; Write-Host "OK  $m" -ForegroundColor Green }
function log_skip { param($m) Write-Host "$(ts)  -  $m" -ForegroundColor DarkGray }
function log_warn { param($m) Write-Host "$(ts) " -NoNewline; Write-Host "WN  $m" -ForegroundColor Yellow }
function log_err  { param($m) Write-Host "$(ts) " -NoNewline; Write-Host "ER  $m" -ForegroundColor Red }
function log_info { param($m) Write-Host "$(ts) " -NoNewline; Write-Host ">   $m" -ForegroundColor Cyan }

# ── Size calculation ──────────────────────────────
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
    if ($bytes -gt 1MB)  { return "{0:N1} MB" -f ($bytes / 1MB) }
    if ($bytes -gt 1KB)  { return "{0:N1} KB" -f ($bytes / 1KB) }
    return "$bytes B"
}

# ── Safe delete ───────────────────────────────────
function Safe-Remove {
    param($Path, $Label)
    if (-not (Test-Path $Path)) {
        log_skip "Not found, skip: $Label"
        return
    }
    $size = Get-ItemSize $Path
    if ($DryRun) {
        Write-Host "$(ts) " -NoNewline
        Write-Host "[dry-run] " -ForegroundColor Yellow -NoNewline
        Write-Host "Would delete: $Label  " -NoNewline
        Write-Host "($size)" -ForegroundColor DarkGray
    } else {
        if ($VerbosePreference -eq 'Continue') { log_info "Deleting $Path  ($size)" }
        Remove-Item -Path $Path -Recurse -Force -ErrorAction SilentlyContinue
        log_ok "Removed: $Label  (-$size)"
        $script:FreedItems += $size
        $script:FreedCount++
    }
}

# ── Banner ────────────────────────────────────────
Write-Host ""
Write-Host "+-------------------------------------+" -ForegroundColor White
Write-Host "|  openclaw-clean  -- Windows         |" -ForegroundColor White
Write-Host "|  Remove every trace of OpenClaw     |" -ForegroundColor White
Write-Host "+-------------------------------------+" -ForegroundColor White
if ($DryRun) {
    Write-Host ""
    Write-Host "  [DRY-RUN] Scan only - nothing will be deleted" -ForegroundColor Yellow
}
Write-Host ""

log_info "OS: Windows"

# ── Detect CLI ────────────────────────────────────
$HasCLI = $null -ne (Get-Command openclaw -ErrorAction SilentlyContinue)
if ($HasCLI) { log_info "OpenClaw CLI found" } else { log_warn "OpenClaw CLI not found, will skip gateway commands" }

# ── Scan phase ────────────────────────────────────
Write-Host ""
log_info "Scanning..."

$StateDir = if ($env:OPENCLAW_STATE_DIR) { $env:OPENCLAW_STATE_DIR } else { "$env:USERPROFILE\.openclaw" }

$ScanTargets = New-Object System.Collections.Generic.List[hashtable]

function Scan-Add {
    param($Path, $Label)
    if (Test-Path $Path) {
        $script:ScanTargets.Add(@{ Path = $Path; Label = $Label; Size = (Get-ItemSize $Path) })
    }
}

Scan-Add $StateDir                                    "Config/state dir (.openclaw)"
Scan-Add "$env:USERPROFILE\.openclaw\gateway.cmd"     "gateway.cmd"

Get-ChildItem -Path $env:USERPROFILE -Directory -Filter ".openclaw-*" -ErrorAction SilentlyContinue | ForEach-Object {
    Scan-Add $_.FullName "Extra profile: $($_.Name)"
}

$tasks = Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like "OpenClaw*" }
foreach ($t in $tasks) {
    $ScanTargets.Add(@{ Path = "schtask:$($t.TaskName)"; Label = "Scheduled task: $($t.TaskName)"; Size = "-" })
}

# ── Show scan results ─────────────────────────────
Write-Host ""
if ($ScanTargets.Count -eq 0) {
    Write-Host "  No OpenClaw remnants found. System is clean!" -ForegroundColor Green
    exit 0
}

Write-Host "  Found $($ScanTargets.Count) item(s) to remove:" -ForegroundColor White
for ($i = 0; $i -lt $ScanTargets.Count; $i++) {
    $t = $ScanTargets[$i]
    Write-Host "  [$($i+1)] $($t.Label)  " -NoNewline
    Write-Host "($($t.Size))" -ForegroundColor DarkGray
}
Write-Host ""

if ($DryRun) {
    Write-Host "  Dry-run complete. Re-run without -DryRun to actually remove." -ForegroundColor Yellow
    Write-Host ""
    exit 0
}

# ── Confirmation ──────────────────────────────────
if (-not $Yes) {
    $answer = Read-Host "  Delete all of the above? [y/N]"
    if ($answer -notmatch '^[Yy]$') { Write-Host "  Cancelled."; exit 0 }
}
Write-Host ""

# ── Execute cleanup ───────────────────────────────
$script:FreedItems = @()
$script:FreedCount = 0

# 1. Stop services
log_info "Stopping OpenClaw gateway service..."
if ($HasCLI) {
    try { openclaw gateway stop 2>$null; log_ok "gateway stop" } catch { log_warn "gateway stop failed" }
    try { openclaw gateway uninstall 2>$null; log_ok "gateway uninstall" } catch { log_warn "gateway uninstall failed" }
} else {
    foreach ($t in $tasks) {
        try { Stop-ScheduledTask -TaskName $t.TaskName -ErrorAction SilentlyContinue; log_ok "Stopped task: $($t.TaskName)" } catch {}
    }
}
Write-Host ""

# 2. Delete scanned items
log_info "Removing files..."
foreach ($t in $ScanTargets) {
    if ($t.Path.StartsWith("schtask:")) {
        $taskName = $t.Path.Substring(8)
        schtasks /Delete /F /TN $taskName 2>$null | Out-Null
        log_ok "Removed scheduled task: $taskName"
        $script:FreedCount++
    } else {
        Safe-Remove $t.Path $t.Label
    }
}
Write-Host ""

# 3. Uninstall CLI package
log_info "Uninstalling CLI package..."
$cliDone = $false
foreach ($pm in @('npm','pnpm','bun')) {
    if (Get-Command $pm -ErrorAction SilentlyContinue) {
        try {
            switch ($pm) {
                'npm'  { $r = npm list -g openclaw 2>$null; if ($LASTEXITCODE -eq 0) { npm rm -g openclaw; $cliDone=$true } }
                'pnpm' { $r = pnpm list -g openclaw 2>$null; if ($LASTEXITCODE -eq 0) { pnpm remove -g openclaw; $cliDone=$true } }
                'bun'  { bun remove -g openclaw 2>$null; $cliDone=$true }
            }
            if ($cliDone) { log_ok "CLI uninstalled via $pm"; break }
        } catch {}
    }
}
if (-not $cliDone) { log_warn "CLI auto-uninstall skipped (may have been removed manually)" }
Write-Host ""

# ── Summary ───────────────────────────────────────
Write-Host "+-------------------------------------+" -ForegroundColor Green
Write-Host "|  Cleanup complete!                  |" -ForegroundColor Green
Write-Host "+-------------------------------------+" -ForegroundColor Green
Write-Host ""
Write-Host "  Items removed: " -NoNewline; Write-Host "$($script:FreedCount)" -ForegroundColor Green
if ($script:FreedItems.Count -gt 0) {
    Write-Host "  Space freed:   " -NoNewline
    Write-Host ($script:FreedItems -join "  ") -ForegroundColor Green
}
Write-Host ""
Write-Host "  OpenClaw has been fully removed from this system."
Write-Host ""

# ── Self-cleanup ──────────────────────────────────
$self = $MyInvocation.MyCommand.Path
if ($self -and (Test-Path $self)) {
    Remove-Item $self -Force -ErrorAction SilentlyContinue
    Write-Host "  (This script has deleted itself)" -ForegroundColor DarkGray
}
Write-Host ""
