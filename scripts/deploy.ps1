<#
.SYNOPSIS
    Deploys RVGL Split-Screen Championship to an external RVGL installation and verifies prerequisites.

.EXAMPLE
    .\scripts\deploy.ps1 -RvglDir "D:\Games\RVGL"
    .\scripts\deploy.ps1 -RvglDir "D:\Games\RVGL" -RemoveLegacyMain
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$RvglDir,

    [switch]$RemoveLegacyMain
)

$ErrorActionPreference = "Stop"

$RepoRoot  = Split-Path -Parent $PSScriptRoot
$SourceLua = Join-Path $RepoRoot "mods\splitscreen_championship.lua"

if (-not (Test-Path $SourceLua)) {
    throw "Source script not found: $SourceLua"
}

if (-not (Test-Path $RvglDir)) {
    throw "RVGL directory not found: $RvglDir"
}

$ModsDir = Join-Path $RvglDir "mods"
if (-not (Test-Path $ModsDir)) {
    New-Item -ItemType Directory -Path $ModsDir | Out-Null
}

# 1. Verify RVGL Lua Modloader
$SdlPath     = Join-Path $RvglDir "SDL2.dll"
$SdlRealPath = Join-Path $RvglDir "SDL2_real.dll"
if (-not (Test-Path $SdlPath) -or -not (Test-Path $SdlRealPath)) {
    Write-Warning "RVGL Lua Modloader may not be installed (expected SDL2.dll + SDL2_real.dll in $RvglDir)."
} else {
    Write-Host "[OK] RVGL Lua Modloader detected." -ForegroundColor Green
}

# 2. Verify mandatory CustomGuiUtility dependency
$GuiUtilLua = Join-Path $ModsDir "custom_gui_utility.lua"
$GuiUtilImg = Join-Path $ModsDir "images\spruwire_white.png"
if (-not (Test-Path $GuiUtilLua) -or -not (Test-Path $GuiUtilImg)) {
    Write-Warning "Mandatory utility CustomGuiUtility is missing! Install custom_gui_utility.lua and mods\images\spruwire_white.png into $ModsDir."
} else {
    Write-Host "[OK] CustomGuiUtility detected." -ForegroundColor Green
}

# 3. Check for legacy main.lua conflict
$LegacyMain = Join-Path $ModsDir "main.lua"
if (Test-Path $LegacyMain) {
    if ($RemoveLegacyMain) {
        Remove-Item -Force $LegacyMain
        Write-Host "[CLEANED] Removed legacy $LegacyMain." -ForegroundColor Yellow
    } else {
        Write-Warning "Legacy $LegacyMain exists in $ModsDir and may conflict with splitscreen_championship.lua! Re-run with -RemoveLegacyMain or delete it manually."
    }
}

# 4. Copy mod script
$DestLua = Join-Path $ModsDir "splitscreen_championship.lua"
Copy-Item -Path $SourceLua -Destination $DestLua -Force
Write-Host "[DEPLOYED] $SourceLua -> $DestLua" -ForegroundColor Cyan

# 5. Copy example data files if not already present (never overwrite user edits)
$DestDataDir = Join-Path $ModsDir "splitscreen_championship_data"
foreach ($DataFile in @("point_schemes.txt", "podium_messages.txt", "custom_cpu_classes.txt")) {
    $SourceDataFile = Join-Path $RepoRoot "mods\splitscreen_championship_data\$DataFile"
    if (Test-Path $SourceDataFile) {
        $DestDataFile = Join-Path $DestDataDir $DataFile
        if (-not (Test-Path $DestDataFile)) {
            if (-not (Test-Path $DestDataDir)) {
                New-Item -ItemType Directory -Path $DestDataDir | Out-Null
            }
            Copy-Item -Path $SourceDataFile -Destination $DestDataFile
            Write-Host "[DEPLOYED] Example $DataFile -> $DestDataFile" -ForegroundColor Cyan
        } else {
            Write-Host "[KEPT] Existing custom $DataFile preserved at $DestDataFile" -ForegroundColor Gray
        }
    }
}

# 6. Ensure saves/ subdirectory exists for championship and future progress saves
$DestSavesDir = Join-Path $DestDataDir "saves"
if (-not (Test-Path $DestSavesDir)) {
    New-Item -ItemType Directory -Path $DestSavesDir -Force | Out-Null
    Write-Host "[CREATED] Saves directory -> $DestSavesDir" -ForegroundColor Cyan
}

# 6. Copy mod_cups cleanup helper scripts (always update to latest)
$DestModCupsDir = Join-Path $DestDataDir "mod_cups"
foreach ($CleanupScript in @("CLEANUP_REMOVED_CUPS_WINDOWS.bat", "CLEANUP_REMOVED_CUPS_LINUX.sh")) {
    $SourceCleanup = Join-Path $RepoRoot "mods\splitscreen_championship_data\mod_cups\$CleanupScript"
    if (Test-Path $SourceCleanup) {
        if (-not (Test-Path $DestModCupsDir)) {
            New-Item -ItemType Directory -Path $DestModCupsDir | Out-Null
        }
        $DestCleanup = Join-Path $DestModCupsDir $CleanupScript
        Copy-Item -Path $SourceCleanup -Destination $DestCleanup -Force
        Write-Host "[DEPLOYED] $CleanupScript -> $DestCleanup" -ForegroundColor Cyan
    }
}

Write-Host "Tip: Run rvgl.exe -dev and press Ctrl+M in-game to hot-reload scripts." -ForegroundColor Gray
