# Sync GearScore2 from project tree into the WoW 3.3.5a AddOns folder.
# Embeds ExtraFuncs.lua into GearScore2.lua (this client rejects new TOC .lua files).
# Install/ship folder excludes ExtraFuncs.lua source (already embedded).
$ErrorActionPreference = "Stop"

$Source = "C:\Users\mlolw\Coding\Projects\Addons\GS 2.0\GearScore2"
$AddOnsRoot = "C:\MLO\Software\World of Warcraft 3.3.5a\Interface\AddOns"
$Dest = Join-Path $AddOnsRoot "GearScore2"
$ReleaseDir = "C:\Users\mlolw\Coding\Projects\Addons\GS 2.0\dist"

function Write-Fail([string]$Message) {
    Write-Host "FAIL: $Message" -ForegroundColor Red
    exit 1
}

function Write-Ok([string]$Message) {
    Write-Host "OK: $Message" -ForegroundColor Green
}

function Embed-ExtraFuncs {
    $gsPath = Join-Path $Source "GearScore2.lua"
    $efPath = Join-Path $Source "ExtraFuncs.lua"
    if (-not (Test-Path -LiteralPath $gsPath)) {
        Write-Fail "GearScore2.lua missing: $gsPath"
    }
    if (-not (Test-Path -LiteralPath $efPath)) {
        Write-Fail "ExtraFuncs.lua missing: $efPath"
    }

    $gs = [IO.File]::ReadAllText($gsPath)
    $ef = [IO.File]::ReadAllText($efPath)
    $begin = "-- GS2_EXTRAFUNCS_BEGIN"
    $end = "-- GS2_EXTRAFUNCS_END"
    $bi = $gs.IndexOf($begin)
    $ei = $gs.IndexOf($end)
    if ($bi -lt 0 -or $ei -lt 0 -or $ei -lt $bi) {
        Write-Fail "GearScore2.lua missing GS2_EXTRAFUNCS_BEGIN/END markers"
    }

    $before = $gs.Substring(0, $bi + $begin.Length)
    $after = $gs.Substring($ei)
    $embedded = $before + "`r`n" + $ef.TrimEnd() + "`r`n" + $after
    $embedded = $embedded -replace "`r`n", "`n" -replace "`n", "`r`n"
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [IO.File]::WriteAllText($gsPath, $embedded, $utf8)
    Write-Host "Embedded ExtraFuncs.lua into GearScore2.lua ($($ef.Length) chars)"
}

if (-not (Test-Path -LiteralPath $Source -PathType Container)) {
    Write-Fail "Source addon folder not found: $Source"
}

try {
    if (-not (Test-Path -LiteralPath $AddOnsRoot -PathType Container)) {
        New-Item -ItemType Directory -Force -Path $AddOnsRoot | Out-Null
        Write-Host "Created AddOns directory: $AddOnsRoot"
    }
} catch {
    Write-Fail "Could not create AddOns directory '$AddOnsRoot': $($_.Exception.Message)"
}

Embed-ExtraFuncs

$tocPath = Join-Path $Source "GearScore2.toc"
$toc = @"
## Interface: 30300
## Title: GearScore 2.0
## Notes: GearScore, iLvl, and Resilience for mouseover, Inspect, and duel requests.
## Author: Sorcher @ Icecrown
## Version: 1.0.0

Score.lua
InspectCache.lua
Tooltips.lua
CharacterUI.lua
GearScore2.lua
"@
$toc = $toc -replace "`r`n", "`n" -replace "`n", "`r`n"
$utf8 = New-Object System.Text.UTF8Encoding $false
[IO.File]::WriteAllText($tocPath, $toc, $utf8)

Write-Host "Syncing:"
Write-Host "  Source: $Source"
Write-Host "  Dest:   $Dest"

$robolog = & robocopy $Source $Dest /MIR /R:2 /W:1 /NFL /NDL /NJH /NJS /NP /XF ExtraFuncs.lua README.txt 2>&1
$code = $LASTEXITCODE

if ($robolog) {
    $robolog | ForEach-Object { Write-Host $_ }
}

if ($code -ge 8) {
    Write-Fail "robocopy failed with exit code $code"
}

if (-not (Test-Path -LiteralPath $Dest -PathType Container)) {
    Write-Fail "Destination folder missing after sync: $Dest"
}

# Ensure source-only files are not installed.
foreach ($exclude in @("ExtraFuncs.lua", "README.txt")) {
    $p = Join-Path $Dest $exclude
    if (Test-Path -LiteralPath $p) {
        Remove-Item -LiteralPath $p -Force
        Write-Host "Removed $exclude from install folder"
    }
}

$legacyExtra = Join-Path $AddOnsRoot "ExtraFuncs"
if (Test-Path -LiteralPath $legacyExtra) {
    Remove-Item -LiteralPath $legacyExtra -Recurse -Force
    Write-Host "Removed legacy AddOns\ExtraFuncs"
}

foreach ($stray in @("DuelPopup.lua")) {
    $p = Join-Path $Dest $stray
    if (Test-Path -LiteralPath $p) {
        Remove-Item -LiteralPath $p -Force
        Write-Host "Removed stray $stray"
    }
}

# Build shareable zip (Interface\AddOns\GearScore2 layout).
New-Item -ItemType Directory -Force -Path $ReleaseDir | Out-Null
$zipPath = Join-Path $ReleaseDir "GearScore2.zip"
if (Test-Path -LiteralPath $zipPath) {
    Remove-Item -LiteralPath $zipPath -Force
}
$legacyZip = Join-Path $ReleaseDir "GearScore2-1.0.0.zip"
if (Test-Path -LiteralPath $legacyZip) {
    Remove-Item -LiteralPath $legacyZip -Force
}
$stage = Join-Path $ReleaseDir "_stage_GearScore2"
if (Test-Path -LiteralPath $stage) {
    Remove-Item -LiteralPath $stage -Recurse -Force
}
New-Item -ItemType Directory -Force -Path (Join-Path $stage "GearScore2") | Out-Null
Copy-Item -Path (Join-Path $Dest "*") -Destination (Join-Path $stage "GearScore2") -Force
Compress-Archive -Path (Join-Path $stage "GearScore2") -DestinationPath $zipPath -Force
Remove-Item -LiteralPath $stage -Recurse -Force
Write-Host "Release zip: $zipPath"

$srcCount = @(Get-ChildItem -LiteralPath $Source -Recurse -File -ErrorAction SilentlyContinue).Count
$dstCount = @(Get-ChildItem -LiteralPath $Dest -Recurse -File -ErrorAction SilentlyContinue).Count

Write-Ok "GearScore2 synced to $Dest"
Write-Host "  Source files: $srcCount"
Write-Host "  Dest files:   $dstCount"
Write-Host "  robocopy code: $code (0-7 = success)"
exit 0
