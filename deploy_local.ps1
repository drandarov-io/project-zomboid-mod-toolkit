#Requires -Version 7
<#
.SYNOPSIS
    Assembles a Project Zomboid mod folder and syncs it into the local Workshop cache.
.DESCRIPTION
    Script-based replacement for the old Gradle buildWorkshop/localDeploy/localUndeploy tasks.
    Lua mods have no compile step, so this only stages files and copies them - no JVM required.

    Supports the structure documented at https://pzwiki.net/wiki/Mod_structure:
      <SourceRoot>/mod.info, poster.png, icon.png, media/  - Build 41 root (also the Build 42
                                                              fallback for mods with no common/
                                                              or version folder)
      <SourceRoot>/common/                                 - Build 42 shared assets, loaded first
      <SourceRoot>/<version>/                               - Build 42 version folder(s), e.g.
                                                              "42", "42.1", "42.1.5"
    mod.info/poster.png/icon.png/workshop.txt/preview.png are read from <SourceRoot> directly, or
    from <SourceRoot>/workshop/ if kept there instead (some repos keep source/design files, like
    .afdesign originals, next to the metadata they're exported from).
.PARAMETER ModId
    The mod's id= value from mod.info; also used as the Workshop folder name.
.PARAMETER SourceRoot
    Folder containing the mod's root/common/version folders. Defaults to this script's folder.
.PARAMETER WorkshopRoot
    The Zomboid cache Workshop folder to deploy into.
.PARAMETER Undeploy
    Removes the mod from WorkshopRoot instead of deploying it.
#>
param(
    [Parameter(Mandatory)] [string]$ModId,
    [string]$SourceRoot = $PSScriptRoot,
    [string]$WorkshopRoot = "$HOME\Zomboid\Workshop",
    [switch]$Undeploy
)

$ErrorActionPreference = "Stop"
$deployPath = Join-Path $WorkshopRoot $ModId

if ($Undeploy) {
    Remove-Item -Recurse -Force $deployPath -ErrorAction SilentlyContinue
    Write-Host "Removed $deployPath"
    return
}

# mod.info/poster.png/icon.png/workshop.txt/preview.png live either at SourceRoot directly
# (flat mods) or under SourceRoot/workshop (mods that keep source/design files alongside them).
function Resolve-SourceFile([string]$Name) {
    $direct = Join-Path $SourceRoot $Name
    if (Test-Path $direct) { return $direct }
    $nested = Join-Path $SourceRoot "workshop\$Name"
    if (Test-Path $nested) { return $nested }
    return $null
}

function Copy-IfFound([string]$Name, [string]$Destination) {
    $path = Resolve-SourceFile $Name
    if ($path) { Copy-Item $path $Destination }
    return $path
}

$distPath = Join-Path $SourceRoot "dist"
$modPath = Join-Path $distPath "Contents\mods\$ModId"

Remove-Item -Recurse -Force $distPath -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $modPath | Out-Null

Copy-IfFound "workshop.txt" $distPath | Out-Null
Copy-IfFound "preview.png" $distPath | Out-Null

# Build 41 root, also the Build 42 fallback for mods with no common/version folder.
$rootModInfo = Copy-IfFound "mod.info" $modPath
if ($rootModInfo) {
    Copy-IfFound "poster.png" $modPath | Out-Null
    Copy-IfFound "icon.png" $modPath | Out-Null
    $rootMedia = Join-Path $SourceRoot "media"
    if (Test-Path $rootMedia) { Copy-Item $rootMedia $modPath -Recurse }
}

# Build 42 common folder: shared assets loaded before every version folder.
$commonPath = Join-Path $SourceRoot "common"
if (Test-Path $commonPath) { Copy-Item $commonPath $modPath -Recurse }

# Build 42 version folders: buildVersion[.majorVersion[.minorVersion]], e.g. "42", "42.1", "42.1.5".
$versionFolders = @(Get-ChildItem $SourceRoot -Directory | Where-Object { $_.Name -match '^\d+(\.\d+){0,2}$' })
foreach ($version in $versionFolders) {
    $versionModPath = Join-Path $modPath $version.Name
    New-Item -ItemType Directory -Force -Path $versionModPath | Out-Null

    Copy-Item (Join-Path $version.FullName "mod.info") $versionModPath
    $versionMedia = Join-Path $version.FullName "media"
    if (Test-Path $versionMedia) { Copy-Item $versionMedia $versionModPath -Recurse }

    # A version folder's own poster/icon take priority, since mod.info's poster=/icon= fields
    # resolve relative to the version folder itself; fall back to the root/workshop ones.
    foreach ($image in "poster.png", "icon.png") {
        $ownImage = Join-Path $version.FullName $image
        if (Test-Path $ownImage) {
            Copy-Item $ownImage $versionModPath
        } else {
            Copy-IfFound $image $versionModPath | Out-Null
        }
    }
}

if (-not $rootModInfo -and $versionFolders.Count -eq 0) {
    throw "No Build 41 root mod.info and no Build 42 version folder found under $SourceRoot"
}

robocopy $distPath $deployPath /MIR /NFL /NDL /NJH /NJS | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed with exit code $LASTEXITCODE" }

Remove-Item -Recurse -Force $distPath
Write-Host "Deployed $ModId to $deployPath"
