#Requires -Version 7
<#
.SYNOPSIS
    Runs a mod's Lua unit tests outside the game.
.DESCRIPTION
    Runs every tests\*_spec.lua under the mod folder with LuaJIT, which has the same Lua 5.1
    semantics as the game's Kahlua runtime. testing\harness.lua provides describe/it/before_each,
    the expect.* assertions and helpers to load the mod's real Lua files into a sandbox with
    mocked game globals. See MODDING.md (Static check and unit tests).

    LuaJIT is not downloaded by this script: install it once with
        winget install DEVCOM.LuaJIT
    and open a new terminal so it is on PATH.
.PARAMETER SourceRoot
    The mod folder that contains tests\. Defaults to the current folder.
.PARAMETER Filter
    Only runs spec files whose name matches this wildcard, e.g. "pass_out*".
#>
param(
    [string]$SourceRoot = (Get-Location).Path,
    [string]$Filter = "*"
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command luajit -ErrorAction SilentlyContinue)) {
    throw "luajit is not on PATH. Install it with 'winget install DEVCOM.LuaJIT' and open a new terminal."
}

$root = (Resolve-Path $SourceRoot).Path
$specs = @(Get-ChildItem (Join-Path $root "tests") -Recurse -File -Filter "${Filter}_spec.lua" -ErrorAction SilentlyContinue |
    ForEach-Object { [IO.Path]::GetRelativePath($root, $_.FullName) })
if (-not $specs) { throw "No tests\${Filter}_spec.lua files under $root" }

& luajit (Join-Path $PSScriptRoot "testing\harness.lua") $root @specs
exit $LASTEXITCODE
