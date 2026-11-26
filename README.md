# project-zomboid-mod-toolkit

Lightweight PowerShell tooling for developing Project Zomboid Lua mods without Gradle/JDK build
tooling, plus reference notes for both Lua and Java modding.

- [deploy_local.ps1](deploy_local.ps1) — assembles a mod's Build 41/42 folder layout and syncs it
  into your local Steam Workshop cache, so you can test changes without publishing.
- [setup-decompiler.ps1](setup-decompiler.ps1) — downloads
  [ZomboidDecompiler](https://github.com/demiurgeQuantified/ZomboidDecompiler) fresh from its own
  GitHub releases and uses it to produce decompiled Project Zomboid sources/jars, so your IDE can
  navigate the Java classes your Lua calls into.
- [setup-umbrella.ps1](setup-umbrella.ps1) — clones the [Umbrella](https://github.com/PZ-Umbrella/Umbrella)
  EmmyLua stubs for the Lua API, used by the IDE and by `check_lua.ps1`.
- [check_lua.ps1](check_lua.ps1) — runs the EmmyLua static analyzer over a mod's Lua against the
  Umbrella stubs and the vanilla Lua.
- [run_tests.ps1](run_tests.ps1) — runs a mod's `tests\*_spec.lua` unit tests with LuaJIT and
  [testing/harness.lua](testing/harness.lua).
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
- Only for `run_tests.ps1`: **LuaJIT** on `PATH` (`winget install DEVCOM.LuaJIT`, then open a new
  terminal).
- Only for `check_lua.ps1`: the workspace `.emmyrc.json` from
  [MODDING.md](MODDING.md#ctrlclick--go-to-definition-setup) and `setup-umbrella.ps1` run once.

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

## Checking and testing a mod

From the mod's folder:

```powershell
..\project-zomboid-mod-toolkit\check_lua.ps1   # static check, exits with 1 on errors
..\project-zomboid-mod-toolkit\run_tests.ps1   # unit tests in tests\*_spec.lua
```

The harness API and the mock pattern are described in
[MODDING.md §3](MODDING.md#static-check-and-unit-tests), testing in game in
[Testing in debug mode](MODDING.md#testing-in-debug-mode) and publishing in
[Publishing to the Workshop](MODDING.md#publishing-to-the-workshop).

## Why not Gradle?

Lua has no compile step, so building a mod folder and syncing it to the Workshop cache is a pure
file-copy problem — it doesn't need a JVM, a build file, or a Gradle wrapper to maintain. Reach for
Gradle only if you're doing actual Java modding (real compile step, real dependency resolution
against `projectzomboid.jar`); point its `gradle.properties` at the jars under `decompiled/lib/`.

## Credits

[ZomboidDecompiler](https://github.com/demiurgeQuantified/ZomboidDecompiler) by
[demiurgeQuantified](https://github.com/demiurgeQuantified) does all the actual decompilation work;
this repo just automates downloading and running it.
