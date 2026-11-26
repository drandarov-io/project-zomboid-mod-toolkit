#Requires -Version 7
<#
.SYNOPSIS
    Runs the EmmyLua static analyzer over a mod's Lua files.
.DESCRIPTION
    emmylua_check (https://github.com/EmmyLuaLs/emmylua-analyzer-rust) is the command-line build of
    the analyzer behind the EmmyLua VS Code extension. It is downloaded fresh from its own GitHub
    releases on first use into the git-ignored tools/emmylua_check folder.

    The analysis uses the workspace .emmyrc.json (see MODDING.md, Tooling), so the Umbrella stubs
    (setup-umbrella.ps1) and the vanilla game Lua resolve the PZ API. It reports syntax errors,
    undefined globals and calls to fields or methods the stubs do not declare.

    tests\ is always skipped: specs run under LuaJIT with the harness globals and are checked by
    run_tests.ps1, not against the game API.
.PARAMETER SourceRoot
    The mod folder to analyze. Defaults to the current folder.
.PARAMETER Ignore
    Globs relative to SourceRoot to skip, e.g. "media/**" to leave out a Build 41 copy that the
    Build 42 stubs would flag.
.PARAMETER Config
    The .emmyrc.json to use. Defaults to the one in the folder above this toolkit.
.PARAMETER Severity
    Lowest severity to report: error, warn, info or hint.
.PARAMETER Force
    Re-downloads emmylua_check even if tools/emmylua_check already exists.
#>
param(
    [string]$SourceRoot = (Get-Location).Path,
    [string[]]$Ignore = @(),
    [string]$Config = (Join-Path (Split-Path $PSScriptRoot) ".emmyrc.json"),
    [ValidateSet("error", "warn", "info", "hint")] [string]$Severity = "warn",
    [switch]$Force
)

$ErrorActionPreference = "Stop"

$toolDir = Join-Path $PSScriptRoot "tools\emmylua_check"
$exe = Join-Path $toolDir "emmylua_check.exe"

if ($Force -or -not (Test-Path $exe)) {
    Write-Host "Downloading latest emmylua_check release..."
    $zipPath = Join-Path $PSScriptRoot "tools\emmylua_check.zip"
    New-Item -ItemType Directory -Force -Path (Split-Path $zipPath) | Out-Null
    Invoke-WebRequest `
        -Uri "https://github.com/EmmyLuaLs/emmylua-analyzer-rust/releases/latest/download/emmylua_check-win32-x64.zip" `
        -OutFile $zipPath
    Remove-Item -Recurse -Force $toolDir -ErrorAction SilentlyContinue
    Expand-Archive -Path $zipPath -DestinationPath $toolDir -Force
    Remove-Item -Force $zipPath
}

if (-not (Test-Path $Config)) { throw "No .emmyrc.json at $Config, see MODDING.md (Tooling)" }

& $exe $SourceRoot --config $Config --severity $Severity --ignore (@($Ignore) + "tests/**" -join ",")
exit $LASTEXITCODE
