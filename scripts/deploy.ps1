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
foreach ($DataFile in @("point_schemes.txt", "podium_messages.txt", "custom_car_classes.txt")) {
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
$LegacyCpuClasses = Join-Path $DestDataDir "custom_cpu_classes.txt"
if (Test-Path $LegacyCpuClasses) {
    Write-Warning "Legacy $LegacyCpuClasses detected. The mod now uses custom_car_classes.txt (shared by CPU & Player Car Class); migrate any custom edits into custom_car_classes.txt and remove the old file."
}

# 6. Deploy bundled language_strings files (always update to latest; preserves user-added languages)
#    Also verifies key & placeholder parity between hardcoded English in Lua and bundled language files.
$SourceLangDir = Join-Path $RepoRoot "mods\splitscreen_championship_data\language_strings"
$DestLangDir   = Join-Path $DestDataDir "language_strings"
if (Test-Path $SourceLangDir) {
    # Extract hardcoded STRINGS.English keys from splitscreen_championship.lua
    $EnKeys = @{}
    $InEnglishBlock = $false
    foreach ($Line in (Get-Content -Path $SourceLua -Encoding UTF8)) {
        if (-not $InEnglishBlock) {
            if ($Line -match '^\s*English\s*=\s*\{\s*$') { $InEnglishBlock = $true }
            continue
        }
        if ($Line -match '^\s*\},\s*$') { break }
        if ($Line -match '^\s*([a-zA-Z0-9_]+)\s*=\s*"(.*)",\s*$') {
            $EnKeys[$matches[1]] = $matches[2]
        }
    }

    function Get-FormatSpecSignature([string]$Text) {
        $Specs = [System.Collections.Generic.List[string]]::new()
        $i = 0
        while ($i -lt $Text.Length) {
            $p = $Text.IndexOf('%', $i)
            if ($p -lt 0) { break }
            if ($p + 1 -ge $Text.Length) { return "INVALID" }
            if ($Text[$p + 1] -eq '%') { $i = $p + 2; continue }
            $Sub = $Text.Substring($p)
            if ($Sub -match '^%([\-\+ #0]*\d*\.?\d*([cdiouxXeEfgGaAqsp]))') {
                $Kind = $matches[2]
                if ($Kind -cmatch '^[diuoxXc]$') { $Specs.Add("int") }
                elseif ($Kind -cmatch '^[feEgGaA]$') { $Specs.Add("num") }
                else { $Specs.Add($Kind) }
                $i = $p + $matches[0].Length
            } else {
                return "INVALID"
            }
        }
        return ($Specs -join ",")
    }

    if (-not (Test-Path $DestLangDir)) {
        New-Item -ItemType Directory -Path $DestLangDir -Force | Out-Null
    }

    foreach ($LangFile in (Get-ChildItem -Path $SourceLangDir -Filter "*.txt" -File | Sort-Object Name)) {
        if ($EnKeys.Count -gt 0) {
            $FileKeys = @{}
            foreach ($RawLine in (Get-Content -Path $LangFile.FullName -Encoding UTF8)) {
                $Trimmed = $RawLine.Trim()
                if ($Trimmed -eq "" -or $Trimmed.StartsWith("#") -or $Trimmed.StartsWith(";") -or $Trimmed.StartsWith("--")) { continue }
                $EqIdx = $RawLine.IndexOf('=')
                if ($EqIdx -lt 0) { continue }
                $K = $RawLine.Substring(0, $EqIdx).Trim()
                $V = $RawLine.Substring($EqIdx + 1).Trim()
                if ($V.Length -ge 2 -and $V.StartsWith('"') -and $V.EndsWith('"')) {
                    $V = $V.Substring(1, $V.Length - 2)
                }
                if ($K -ne "") { $FileKeys[$K] = $V }
            }

            $Missing = @($EnKeys.Keys | Where-Object { -not $FileKeys.ContainsKey($_) } | Sort-Object)
            $Extra   = @($FileKeys.Keys | Where-Object { -not $EnKeys.ContainsKey($_) } | Sort-Object)
            $BadFmt  = [System.Collections.Generic.List[string]]::new()
            foreach ($K in $EnKeys.Keys) {
                if ($FileKeys.ContainsKey($K)) {
                    $EnSig = Get-FormatSpecSignature $EnKeys[$K]
                    if ($EnSig -ne "") {
                        $FileSig = Get-FormatSpecSignature $FileKeys[$K]
                        if ($FileSig -ne $EnSig) { $BadFmt.Add($K) }
                    }
                }
            }

            if ($Missing.Count -eq 0 -and $Extra.Count -eq 0 -and $BadFmt.Count -eq 0) {
                Write-Host "[OK] Language parity verified: $($LangFile.Name) ($($FileKeys.Count)/$($EnKeys.Count) keys)." -ForegroundColor Green
            } else {
                if ($Missing.Count -gt 0) {
                    Write-Warning "Language file $($LangFile.Name) is missing $($Missing.Count) key(s): $($Missing -join ', ')"
                }
                if ($Extra.Count -gt 0) {
                    Write-Warning "Language file $($LangFile.Name) has $($Extra.Count) unknown/stale key(s): $($Extra -join ', ')"
                }
                if ($BadFmt.Count -gt 0) {
                    Write-Warning "Language file $($LangFile.Name) has format-placeholder mismatch in: $($BadFmt -join ', ')"
                }
            }
        }

        $DestLangFile = Join-Path $DestLangDir $LangFile.Name
        Copy-Item -Path $LangFile.FullName -Destination $DestLangFile -Force
        Write-Host "[DEPLOYED] Language file $($LangFile.Name) -> $DestLangFile" -ForegroundColor Cyan
    }
}

# 7. Ensure saves/ subdirectory exists for championship and future progress saves
$DestSavesDir = Join-Path $DestDataDir "saves"
if (-not (Test-Path $DestSavesDir)) {
    New-Item -ItemType Directory -Path $DestSavesDir -Force | Out-Null
    Write-Host "[CREATED] Saves directory -> $DestSavesDir" -ForegroundColor Cyan
}

# 8. Copy mod_cups cleanup helper scripts (always update to latest)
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
