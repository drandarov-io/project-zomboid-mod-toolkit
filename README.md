# project-zomboid-mod-toolkit

Lightweight PowerShell tooling for developing Project Zomboid Lua mods without Gradle/JDK build
tooling, plus reference notes for both Lua and Java modding.

- [deploy_local.ps1](deploy_local.ps1) — assembles a mod's Build 41/42 folder layout and syncs it
  into your local Steam Workshop cache, so you can test changes without publishing.
- [setup-decompiler.ps1](setup-decompiler.ps1) — downloads
  [ZomboidDecompiler](https://github.com/demiurgeQuantified/ZomboidDecompiler) fresh from its own
  GitHub releases and uses it to produce decompiled Project Zomboid sources/jars, so your IDE can
  navigate the Java classes your Lua calls into.
- [MODDING.md](MODDING.md) — reference notes on the Build 42 mod folder structure, `mod.info`,
  the Lua/Java bridge, and common pitfalls.

Nothing from ZomboidDecompiler is vendored in this repo — `setup-decompiler.ps1` downloads its
latest release at setup time and both the downloaded tool and its output are git-ignored.

## Prerequisites

- **PowerShell 7+** (`pwsh`).
- **Project Zomboid**, installed via Steam.
- Only for `setup-decompiler.ps1`:
  - **Java 17+** on `PATH` (ZomboidDecompiler's own requirement).
  - A JDK's `jar` tool on `PATH` (used to package the sources jar for IDE "attach sources").

## Setup

Clone or copy this folder next to your mod source folders, e.g.:

```
project-zomboid/
  project-zomboid-mod-toolkit/   # this repo
  project-zomboid-mod-mymod/     # your mod, its own repo
```

Generate the decompiled reference sources (only needed once, and again after game updates):

```powershell
./setup-decompiler.ps1
```

This downloads the latest ZomboidDecompiler release into `tools/` (git-ignored) and produces:

```
decompiled/
  lib/projectzomboid.jar          # game classes, for Gradle/IDE dependency resolution
  lib/projectzomboid-sources.jar  # decompiled sources, for IDE "attach sources"
  source/                         # the same sources, extracted, for full-text search / grep
```

ZomboidDecompiler's auto-detection only looks at the default Steam library; if your game is
installed elsewhere (a second Steam library drive, a non-default path, etc.), pass it explicitly:

```powershell
./setup-decompiler.ps1 -GamePath "C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid"
```

## Deploying a mod locally

From your mod's own folder (or pointing `-SourceRoot` at it), assemble and sync it into
`~/Zomboid/Workshop/<id>/`:

```powershell
./deploy_local.ps1 -ModId mymod -SourceRoot "path\to\project-zomboid-mod-mymod"
```

Remove it again with:

```powershell
./deploy_local.ps1 -ModId mymod -Undeploy
```

`SourceRoot` defaults to the script's own folder, so a mod can also carry a tiny wrapper script
next to it, e.g. `deploy_local.ps1`:

```powershell
#Requires -Version 7
param([switch]$Undeploy)
& "$PSScriptRoot\..\project-zomboid-mod-toolkit\deploy_local.ps1" -ModId mymod -SourceRoot $PSScriptRoot -Undeploy:$Undeploy
```

See [MODDING.md §2](MODDING.md#2-mod-folder-structure) for the exact folder layout `deploy_local.ps1`
expects and produces, and [MODDING.md §5](MODDING.md#5-this-toolkits-scripts) for why this toolkit
exists instead of a Gradle build.

## Why not Gradle?

Lua has no compile step, so building a mod folder and syncing it to the Workshop cache is a pure
file-copy problem — it doesn't need a JVM, a build file, or a Gradle wrapper to maintain. Reach for
Gradle only if you're doing actual Java modding (real compile step, real dependency resolution
against `projectzomboid.jar`); point its `gradle.properties` at the jars under `decompiled/lib/`.

## Credits

[ZomboidDecompiler](https://github.com/demiurgeQuantified/ZomboidDecompiler) by
[demiurgeQuantified](https://github.com/demiurgeQuantified) does all the actual decompilation work;
this repo just automates downloading and running it.
