#Requires -Version 7
<#
.SYNOPSIS
    Downloads ZomboidDecompiler and generates decompiled Project Zomboid reference sources/jars.
.DESCRIPTION
    ZomboidDecompiler (https://github.com/demiurgeQuantified/ZomboidDecompiler) is downloaded
    fresh from its own GitHub releases at setup time rather than vendored in this repo, so this
    toolkit never ships or redistributes someone else's binary. The download and its output both
    land in git-ignored folders (tools/, decompiled/) - safe to delete and re-run at any time,
    e.g. after a Project Zomboid update.

    Produces:
      decompiled/lib/projectzomboid.jar          - game classes (for Gradle/IDE dependency resolution)
      decompiled/lib/projectzomboid-sources.jar  - decompiled sources (for IDE "attach sources")
      decompiled/source/                         - the same sources, extracted, for full-text search

    Requires Java 17+ on PATH (ZomboidDecompiler's own requirement) and, on Windows, the "jar"
    tool from a JDK (used to package the sources jar).
.PARAMETER GamePath
    Path to the Project Zomboid install folder. If omitted, ZomboidDecompiler tries to auto-detect
    the Steam install itself.
.PARAMETER Force
    Re-downloads ZomboidDecompiler even if tools/ZomboidDecompiler already exists.
#>
param(
    [string]$GamePath,
    [switch]$Force
)

$ErrorActionPreference = "Stop"

$toolsDir = Join-Path $PSScriptRoot "tools"
$decompilerDir = Join-Path $toolsDir "ZomboidDecompiler"
$binDir = Join-Path $decompilerDir "bin"

if ($Force -or -not (Test-Path $binDir)) {
    Write-Host "Downloading latest ZomboidDecompiler release..."
    New-Item -ItemType Directory -Force -Path $toolsDir | Out-Null
    $zipPath = Join-Path $toolsDir "ZomboidDecompiler.zip"
    Invoke-WebRequest `
        -Uri "https://github.com/demiurgeQuantified/ZomboidDecompiler/releases/latest/download/ZomboidDecompiler.zip" `
        -OutFile $zipPath
    Remove-Item -Recurse -Force $decompilerDir -ErrorAction SilentlyContinue
    Expand-Archive -Path $zipPath -DestinationPath $toolsDir -Force
    Remove-Item -Force $zipPath
}

$outputDir = Join-Path $PSScriptRoot "decompiled-output"
$decompiledDir = Join-Path $PSScriptRoot "decompiled"
$libDir = Join-Path $decompiledDir "lib"
$sourceDir = Join-Path $decompiledDir "source"

Remove-Item -Recurse -Force $outputDir, $decompiledDir -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $libDir | Out-Null

Push-Location $binDir
try {
    if ($IsWindows) {
        $decompilerArgs = @($outputDir, "--add-docstrings", "--jar-game")
        if ($GamePath) { $decompilerArgs = @($GamePath) + $decompilerArgs }
        & .\ZomboidDecompiler.bat @decompilerArgs
    } else {
        $decompilerArgs = @($outputDir, "--add-docstrings", "--jar-game")
        if ($GamePath) { $decompilerArgs = @($GamePath) + $decompilerArgs }
        & ./ZomboidDecompiler @decompilerArgs
    }
} finally {
    Pop-Location
}

Move-Item -Force (Join-Path $outputDir "projectzomboid.jar") (Join-Path $libDir "projectzomboid.jar")

Push-Location $outputDir
try {
    jar --create --file (Join-Path $libDir "projectzomboid-sources.jar") -C source .
} finally {
    Pop-Location
}

Expand-Archive -Path (Join-Path $libDir "projectzomboid-sources.jar") -DestinationPath $sourceDir -Force
Remove-Item -Recurse -Force (Join-Path $sourceDir "META-INF") -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force $outputDir

Write-Host "Decompiled sources ready: $((Get-ChildItem $sourceDir -Recurse -Filter *.java | Measure-Object).Count) java files in $sourceDir"
