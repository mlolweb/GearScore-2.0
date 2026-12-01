# Sync GearScore2 from project tree into the WoW 3.3.5a AddOns folder.
# Embeds tools\ExtraFuncs.lua into GearScore2.lua (this client rejects new TOC .lua files).
# Project GearScore2\ folder and dist\GearScore2.zip are the same player package.
$ErrorActionPreference = "Stop"

$ProjectRoot = "C:\Users\mlolw\Coding\Projects\Addons\GS 2.0"
$Source = Join-Path $ProjectRoot "GearScore2"
$ExtraFuncsSource = Join-Path $ProjectRoot "tools\ExtraFuncs.lua"
$AddOnsRoot = "C:\MLO\Software\World of Warcraft 3.3.5a\Interface\AddOns"
$Dest = Join-Path $AddOnsRoot "GearScore2"
$ReleaseDir = Join-Path $ProjectRoot "dist"
$ExpectedFiles = @(
    "CharacterUI.lua",
    "GearScore2.lua",
    "GearScore2.toc",
    "InspectCache.lua",
    "Score.lua",
    "Tooltips.lua"
)

function Write-Fail([string]$Message) {
    Write-Host "FAIL: $Message" -ForegroundColor Red
    exit 1
}

function Write-Ok([string]$Message) {
    Write-Host "OK: $Message" -ForegroundColor Green
}

function Embed-ExtraFuncs {
    $gsPath = Join-Path $Source "GearScore2.lua"
    if (-not (Test-Path -LiteralPath $gsPath)) {
        Write-Fail "GearScore2.lua missing: $gsPath"
    }
    if (-not (Test-Path -LiteralPath $ExtraFuncsSource)) {
        Write-Fail "ExtraFuncs.lua missing: $ExtraFuncsSource"
    }

    $gs = [IO.File]::ReadAllText($gsPath)
    $ef = [IO.File]::ReadAllText($ExtraFuncsSource)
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
    Write-Host "Embedded tools\ExtraFuncs.lua into GearScore2.lua ($($ef.Length) chars)"
}

function Assert-ShipFolder([string]$Folder, [string]$Label) {
    if (-not (Test-Path -LiteralPath $Folder -PathType Container)) {
        Write-Fail "$Label folder missing: $Folder"
    }

    $names = @(Get-ChildItem -LiteralPath $Folder -File | ForEach-Object { $_.Name } | Sort-Object)
    $expected = @($ExpectedFiles | Sort-Object)
    $missing = @($expected | Where-Object { $names -notcontains $_ })
    $extra = @($names | Where-Object { $expected -notcontains $_ })
    if ($missing.Count -gt 0) {
        Write-Fail "$Label missing files: $($missing -join ', ')"
    }
    if ($extra.Count -gt 0) {
        Write-Fail "$Label has unexpected files: $($extra -join ', ')"
    }

    $toc = Get-Content -LiteralPath (Join-Path $Folder "GearScore2.toc")
    foreach ($line in $toc) {
        $l = $line.Trim()
        if ($l -and -not $l.StartsWith("##")) {
            if ($expected -notcontains $l) {
                Write-Fail "$Label TOC lists unexpected file: $l"
            }
            if (-not (Test-Path -LiteralPath (Join-Path $Folder $l))) {
                Write-Fail "$Label TOC file missing on disk: $l"
            }
        }
    }

    $gs = [IO.File]::ReadAllText((Join-Path $Folder "GearScore2.lua"))
    if (($gs -notmatch "-- GS2_EXTRAFUNCS_BEGIN") -or ($gs -notmatch "-- GS2_EXTRAFUNCS_END")) {
        Write-Fail "$Label GearScore2.lua missing ExtraFuncs embed markers"
    }
    if ($gs -notmatch "function GS2\.InitExtraFuncs") {
        Write-Fail "$Label GearScore2.lua missing InitExtraFuncs"
    }
    if ($gs -match "SLASH_GEARSCORE|SlashCmdList") {
        Write-Fail "$Label GearScore2.lua still has slash commands"
    }
    if ($gs -match "\bloadfile\b") {
        Write-Fail "$Label GearScore2.lua uses loadfile"
    }

    $ef = [IO.File]::ReadAllText($ExtraFuncsSource).TrimEnd()
    $m = [regex]::Match($gs, "(?s)-- GS2_EXTRAFUNCS_BEGIN\r?\n(.*)\r?\n-- GS2_EXTRAFUNCS_END")
    if (-not $m.Success) {
        Write-Fail "$Label could not extract ExtraFuncs embed block"
    }
    $embedded = $m.Groups[1].Value.TrimEnd()
    $eN = ($embedded -replace "`r`n", "`n").Trim()
    $sN = ($ef -replace "`r`n", "`n").Trim()
    if ($eN -ne $sN) {
        Write-Fail "$Label embedded ExtraFuncs does not match tools\ExtraFuncs.lua"
    }
}

function Assert-FoldersMatch([string]$A, [string]$B, [string]$Label) {
    foreach ($name in $ExpectedFiles) {
        $ha = (Get-FileHash -LiteralPath (Join-Path $A $name) -Algorithm SHA256).Hash
        $hb = (Get-FileHash -LiteralPath (Join-Path $B $name) -Algorithm SHA256).Hash
        if ($ha -ne $hb) {
            Write-Fail "$Label mismatch on $name"
        }
    }
}

if (-not (Test-Path -LiteralPath $Source -PathType Container)) {
    Write-Fail "Source addon folder not found: $Source"
}

# Keep player package free of source-only files.
foreach ($stray in @("ExtraFuncs.lua", "README.txt", "DuelPopup.lua")) {
    $p = Join-Path $Source $stray
    if (Test-Path -LiteralPath $p) {
        Remove-Item -LiteralPath $p -Force
        Write-Host "Removed stray $stray from project GearScore2\"
    }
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

$legacyExtra = Join-Path $AddOnsRoot "ExtraFuncs"
if (Test-Path -LiteralPath $legacyExtra) {
    Remove-Item -LiteralPath $legacyExtra -Recurse -Force
    Write-Host "Removed legacy AddOns\ExtraFuncs"
}

foreach ($stray in @("ExtraFuncs.lua", "README.txt", "DuelPopup.lua")) {
    $p = Join-Path $Dest $stray
    if (Test-Path -LiteralPath $p) {
        Remove-Item -LiteralPath $p -Force
        Write-Host "Removed stray $stray from install folder"
    }
}

# Build shareable zip (Interface\AddOns\GearScore2 layout).
New-Item -ItemType Directory -Force -Path $ReleaseDir | Out-Null
$zipPath = Join-Path $ReleaseDir "GearScore2.zip"
if (Test-Path -LiteralPath $zipPath) {
    Remove-Item -LiteralPath $zipPath -Force
}
foreach ($legacy in @("GearScore2-1.0.0.zip", "_verify_extract", "_stage_GearScore2", "_verify_zip")) {
    $p = Join-Path $ReleaseDir $legacy
    if (Test-Path -LiteralPath $p) {
        Remove-Item -LiteralPath $p -Recurse -Force
    }
}
$stage = Join-Path $ReleaseDir "_stage_GearScore2"
New-Item -ItemType Directory -Force -Path (Join-Path $stage "GearScore2") | Out-Null
Copy-Item -Path (Join-Path $Source "*") -Destination (Join-Path $stage "GearScore2") -Force
Compress-Archive -Path (Join-Path $stage "GearScore2") -DestinationPath $zipPath -Force
Remove-Item -LiteralPath $stage -Recurse -Force
Write-Host "Release zip: $zipPath"

# Verify project folder, install folder, and zip contents are identical ship packages.
Assert-ShipFolder $Source "Project"
Assert-ShipFolder $Dest "Install"
Assert-FoldersMatch $Source $Dest "Project vs install"

$verify = Join-Path $ReleaseDir "_verify_zip"
New-Item -ItemType Directory -Force -Path $verify | Out-Null
Expand-Archive -LiteralPath $zipPath -DestinationPath $verify -Force
$zipRoot = Join-Path $verify "GearScore2"
Assert-ShipFolder $zipRoot "Zip"
Assert-FoldersMatch $Source $zipRoot "Project vs zip"
Remove-Item -LiteralPath $verify -Recurse -Force

$srcCount = @(Get-ChildItem -LiteralPath $Source -File).Count
$dstCount = @(Get-ChildItem -LiteralPath $Dest -File).Count

Write-Ok "GearScore2 ship package verified (project == install == zip)"
Write-Host "  Source files: $srcCount"
Write-Host "  Dest files:   $dstCount"
Write-Host "  robocopy code: $code (0-7 = success)"
exit 0
