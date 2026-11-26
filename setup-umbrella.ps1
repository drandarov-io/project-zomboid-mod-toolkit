#Requires -Version 7
<#
.SYNOPSIS
    Downloads Umbrella, the EmmyLua type stub library for Project Zomboid's Lua API.
.DESCRIPTION
    Umbrella (https://github.com/PZ-Umbrella/Umbrella) is downloaded fresh from its own GitHub
    releases at setup time rather than vendored in this repo. The download lands in a git-ignored
    folder (tools/Umbrella) - safe to delete and re-run at any time, e.g. after a Project Zomboid
    update.

    Produces:
      tools/Umbrella/library/ - EmmyLua stub declarations for the PZ Java API, referenced by
                                 .emmyrc.json's "workspace.library" so ctrl+click / go-to-definition
                                 works on Java-exposed classes and methods from Lua mod code.

    Requires the EmmyLua VS Code extension (tangzx.emmylua) to consume the stubs.
.PARAMETER Force
    Deletes and re-clones tools/Umbrella even if it already exists, instead of just pulling.
#>
param(
    [switch]$Force
)

$ErrorActionPreference = "Stop"

$toolsDir = Join-Path $PSScriptRoot "tools"
$umbrellaDir = Join-Path $toolsDir "Umbrella"
$libraryDir = Join-Path $umbrellaDir "library"

New-Item -ItemType Directory -Force -Path $toolsDir | Out-Null
if ($Force) {
    Remove-Item -Recurse -Force $umbrellaDir -ErrorAction SilentlyContinue
}
if (-not (Test-Path (Join-Path $umbrellaDir ".git"))) {
    Write-Host "Cloning Umbrella..."
    Remove-Item -Recurse -Force $umbrellaDir -ErrorAction SilentlyContinue
    git clone --depth 1 https://github.com/PZ-Umbrella/Umbrella.git $umbrellaDir
} else {
    Write-Host "Updating Umbrella..."
    git -C $umbrellaDir pull
}

Write-Host "Umbrella library ready at $libraryDir"
