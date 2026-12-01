# Sync GearScore2 from project tree into the WoW 3.3.5a AddOns folder.
# Clean mirror: destination matches source (extra files at dest are removed).
$ErrorActionPreference = "Stop"

$Source = "C:\Users\mlolw\Coding\Projects\Addons\GS 2.0\GearScore2"
$AddOnsRoot = "C:\MLO\Software\World of Warcraft 3.3.5a\Interface\AddOns"
$Dest = Join-Path $AddOnsRoot "GearScore2"

function Write-Fail([string]$Message) {
    Write-Host "FAIL: $Message" -ForegroundColor Red
    exit 1
}

function Write-Ok([string]$Message) {
    Write-Host "OK: $Message" -ForegroundColor Green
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

Write-Host "Syncing:"
Write-Host "  Source: $Source"
Write-Host "  Dest:   $Dest"

# /MIR mirror; /NFL /NDL quieter file/dir lists; /NJH /NJS less banner noise; /NP no %.
# Robocopy exit codes: 0-7 success-ish; >=8 failure.
$robolog = & robocopy $Source $Dest /MIR /R:2 /W:1 /NFL /NDL /NJH /NJS /NP 2>&1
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

$srcCount = @(Get-ChildItem -LiteralPath $Source -Recurse -File -ErrorAction SilentlyContinue).Count
$dstCount = @(Get-ChildItem -LiteralPath $Dest -Recurse -File -ErrorAction SilentlyContinue).Count

Write-Ok "GearScore2 synced to $Dest"
Write-Host "  Source files: $srcCount"
Write-Host "  Dest files:   $dstCount"
Write-Host "  robocopy code: $code (0-7 = success)"
exit 0
