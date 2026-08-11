# Project Zomboid Modding — Build 42 Stable

Reference notes for modding Project Zomboid on **Build 42 stable** (`42.20.0`, released July 29, 2026; hotfix `42.20.1` shortly after), covering both **Lua** and **Java** modding.

> Sources: [PZwiki Modding](https://pzwiki.net/wiki/Modding), [Mod structure](https://pzwiki.net/wiki/Mod_structure), [mod.info](https://pzwiki.net/wiki/Mod.info), [Lua (API)](https://pzwiki.net/wiki/Lua_(API)), [Java](https://pzwiki.net/wiki/Java), [Decompiling game code](https://pzwiki.net/wiki/Decompiling_game_code), [Getting started with modding](https://pzwiki.net/wiki/Getting_started_with_modding), [Build 42](https://pzwiki.net/wiki/Build_42). Verify against the wiki before relying on details, since the API evolves between builds — pages are tagged with the build version they were last revised for.

## 1. Build 42 status

- Build 42 ("Expanded Crafting and Balance") went **stable on July 29, 2026** as version `42.20.0`, replacing Build 41 as the default branch. A `42.20.1` hotfix followed.
- Build 41 is still selectable via the Steam beta branch (`b41-multiplayer` or similar) for players/mods that haven't migrated yet.
- Key modding-relevant changes introduced across B42: new mod folder layout with `common/` and per-version folders (see §2), native `ModOptions` API, fluids registry, weapon parts system, animals, expanded farming/crafting — all of which add new Lua/Java hooks and script types.
- Always recreate saves without mods after major updates; old B41 saves/mods are not guaranteed compatible.

## 2. Mod folder structure

Two separate root folders are recognized by the game, both inside the cache folder (`%UserProfile%\Zomboid` on Windows, `~/Zomboid` elsewhere):

- `Zomboid/mods/<ModID>/` — manual install, **not recommended for development** (no easy Workshop upload path).
- `Zomboid/Workshop/<FolderName>/Contents/mods/<ModID>/` — the folder to develop in. `Contents/` is what actually gets uploaded to Steam Workshop; anything next to `Contents/` (README, `.git`, images, IDE folders) is ignored by the game and safe to use for your repo.

Never stay subscribed to your own mod's Workshop item while developing — duplicate copies of the same Mod ID clash and cause silent overwrite issues.

### Build 41 layout (legacy)

```
Contents/mods/MyMod/
  media/
  mod.info
  poster.png
```

### Build 42 layout (current)

```
Contents/mods/MyMod/
  mod.info                 # optional here, better placed per-version
  poster.png
  icon.png
  common/                  # large shared assets (models, textures, anims) — mandatory unless a version folder exists
    media/
      AnimSets/
      models_X/
  42.0/                    # version folder — loaded for game version >= 42.0
    media/
      lua/
        client/
        server/
        shared/
      scripts/
    mod.info
    poster.png
```

- **At least one `common/` or version folder is required** for the mod to be detected in Build 42.
- Version folder naming: `buildVersion[.majorVersion[.minorVersion]]`, e.g. `42`, `42.1`, `42.1.5` (minor version is ignored: `42.1.5` behaves as `42.1`).
- Load order: `common/` loads first, then the **closest matching version folder** to the running game version overrides it.
- Build 41 and Build 42 structures can coexist in the same mod folder (`media/` next to `common/`) since B42's structure is one directory deeper and won't clash.
- Folder/file names are case-sensitive on Linux/macOS — always use `common`, not `Common`.

### `mod.info`

Plain text key=value file, required at the root of each versioned mod folder (or the B41 mod root). Minimum viable fields are `id` and `name`.

```
name=My amazing mod !
id=myAmazingModID
author=an amazing modder!
description=Hello World !
poster=preview.png
icon=icon.png
require=otherModID,anotherModID
```

Other common fields: `modversion`, `pzversion` (B41-style compatibility string, e.g. `41+`), `url`. Use an all-lowercase filename (`mod.info`) for Linux/macOS compatibility, and make sure your file explorer isn't hiding a `.txt` extension.

### `media/` subfolders

Subfolder needed depends on the modding field:

| Field | Subfolder(s) |
|---|---|
| Lua | `lua/client`, `lua/server`, `lua/shared` |
| Scripts | `scripts`, `clothing`, `textures`, `models_X`, `sound` |
| Animation | `anims_X`, `AnimSets` |
| Mapping | `maps` |
| Translation | `lua/shared/Translate/<lang>` |
| UI assets | `ui`, `textures` |

## 3. Lua modding

Project Zomboid embeds **Kahlua**, a Java implementation of Lua 5.1, so Lua scripts run inside the Java game process and can call into exposed Java classes/methods directly. This is the recommended starting point for all new modders — simpler, hot-reloadable, and loads automatically from Workshop.

### Folder & load order

```
media/lua/
  client/   # loaded on the client only
  server/   # loaded only when a save is actually launched (unloaded between saves/menu reloads)
  shared/   # loaded on both client and server
```

Load order at startup: `shared` (vanilla) → `shared` (mods) → `client` (vanilla) → `client` (mods) → then, once a save loads: `server` (vanilla) → `server` (mods).

Files sharing a relative path with a vanilla file (or another mod's file) will **overwrite** it — prefer hooking/overwriting specific functions instead of whole files, and namespace your files under a folder named after your mod to avoid collisions.

### Java-Lua bridge basics

- Static methods: `ClassName.method(args)`. Instance methods: `instance:method(args)` (note the colon).
- Constructors: `ClassName.new(args)` — e.g. `IsoZombie.new(getCell())`.
- Only **public** Java members are exposed to Lua; the [JavaDocs](https://projectzomboid.com/modding/) mirror what's exposed but don't explicitly flag which classes are exposed.
- `LuaManager.GlobalObject` methods (e.g. `getPlayer()`, `getCell()`) are called as plain global functions, not through an instance.
- Fields aren't directly exposed; reading arbitrary fields requires reflection helpers (`getNumClassFields`, `getClassField`, `getClassFieldVal`) or the community **Starlit Library**, which exposes `object.field` directly with caching.
- Hooking a Java method only intercepts **Lua-side calls** to it, not Java-side internal calls:
  ```lua
  local index = __classmetatables[ClassName.class].__index
  local old_method = index.method
  function index:method(...)
      old_method(self, ...)
  end
  ```
- Most gameplay logic hooks into [Lua events](https://pzwiki.net/wiki/Lua_event) (`Events.OnZombieUpdate.Add(fn)`, `Events.OnGameStart`, etc.) rather than polling.
- Build 42 added the native **ModOptions** API for exposing sandbox-style mod settings in the in-game mod configuration UI, replacing ad-hoc solutions.

### Tooling

- **VS Code** is the community standard, with the **Umbrella** extension for Lua API syntax highlighting and **Project Zomboid Script Support** / **Zed Script** for `scripts` files.
- Reference the [JavaDocs](https://projectzomboid.com/modding/) and/or [decompiled game code](#4-java-modding) to know what's exposed instead of guessing — hallucinated methods are the single most common AI-assisted modding failure (see §6).

## 4. Java modding

Java modding edits/extends the actual game engine classes. More powerful, much more fragile:

- Java mods **cannot be loaded automatically from Steam Workshop** — they require a manual one-time install by the player (dropping `.class` files into the game's `zombie/` folder, or installing a Java mod loader once).
- Any vanilla class you overwrite will be **reset by every game update**, so Java mods need far more maintenance than Lua mods.
- Recommended only after you're comfortable with Lua modding.

### Workflow

1. **Decompile** the game's `zombie` package into readable `.java` source. Options:
   - [Zomboid Decompiler](https://pzwiki.net/wiki/Zomboid_Decompiler) (recommended, PZ-aware formatting using the JavaDocs — this is what [setup-decompiler.ps1](setup-decompiler.ps1) in this toolkit automates, see §5).
   - [Beautiful Java](https://pzwiki.net/wiki/Beautiful_Java) (renames obfuscated-looking variables).
   - Generic: [Vineflower](https://github.com/Vineflower/vineflower) —
     ```
     java -jar vineflower-<version>.jar "<PZ install>\zombie" "<output folder>"
     ```
   - Generic (Linux): CFR via `find . -name "*.class" -exec cfr --outputdir ./decompiled {} \;`
2. Open the decompiled sources in **IntelliJ IDEA** (or VS Code) to navigate/search the codebase.
3. Edit/add `.java` files, then compile with **Java 25** (required as of Build 42.13.0):
   ```
   javac -cp "<PZ install>\projectzomboid.jar" "path\to\File.java"
   ```
4. Drop the resulting `.class` file into the game/server's `zombie/` folder (create it if absent), mirroring the package path of any vanilla class you intend to override. `ProjectZomboid64.json` tells the JVM to load `projectzomboid.jar` plus this root folder, so loose `.class` files here are picked up automatically by the JVM classpath.

### Java mod loaders

Manually distributing raw `.class` file overwrites is brittle and incompatible between mods that touch the same class. Community loaders solve this by hooking instead of replacing:

- **ZombieBuddy** (recommended) — Java agent, hook via `@Patch` + `OnEnter`/`OnExit` annotations.
- **Leaf** — mod loader avoiding full-class rewrites.
- **Necroid** — external loader that compiles mods on the fly.

## 5. This toolkit's scripts

This repo replaces the old Gradle `buildWorkshop`/`localDeploy`/`localUndeploy` tasks some Lua mods accumulate for two jobs that don't actually need a JVM build tool:

1. Copying `media/` + `mod.info` + `poster.png`/`icon.png` into `Contents/mods/<id>/` and syncing that into `~/Zomboid/Workshop/<id>/`. **Lua has no compile step**, so this is a pure file-copy problem — see [deploy_local.ps1](deploy_local.ps1).
2. Referencing a decompiled game jar + sources jar so an IDE can `Ctrl+Click` into Java classes called from Lua. This only needs a `source/` folder to be open/searchable, no jar dependency or classpath resolution — see [setup-decompiler.ps1](setup-decompiler.ps1).

```
setup-decompiler.ps1   # downloads ZomboidDecompiler fresh from its own GitHub releases (not
                       # vendored here) and produces decompiled/lib/*.jar + decompiled/source/
deploy_local.ps1       # assembles the Build 41/42 folder layout (§2) from a mod's source folder
                       # and robocopies it into ~/Zomboid/Workshop/<id>/
```

Both `tools/` (the downloaded decompiler) and `decompiled/` (its output) are git-ignored and safe to delete or regenerate at any time, e.g. after a Project Zomboid update — just re-run `setup-decompiler.ps1`.

**Gradle remains the right tool if you do actual Java modding** (§4): Java mods have a real compile step, real dependency resolution against `projectzomboid.jar`, and benefit from Gradle's incremental build + packaging. Point a Gradle mod's `gradle.properties` at the jars in `decompiled/lib/` rather than hand-invoking `javac`.

## 6. General guidance & pitfalls

- **AI-generated Lua/Java is prone to hallucinating methods that don't exist.** The wiki explicitly calls this out: wrapping a hallucinated call in `if object.notAFunction then ... end` doesn't fix it, it just makes the bug silent (the branch never executes). Verify every Java method/field against the JavaDocs or decompiled source before trusting it; unexplained `pcall` usage is a red flag for the same reason (PZ Lua errors are meant to surface as red error text, not be silently swallowed).
- Prefer overwriting/hooking specific functions over whole vanilla files, for compatibility with other mods.
- 256×256 PNG is required for Workshop `poster.png` / preview images.
- `require=` in `mod.info` declares Mod ID dependencies (comma separated) so the game enforces load order/presence.
- See [workshop.txt](https://pzwiki.net/wiki/Workshop.txt) for the metadata file used by the in-game Workshop uploader (title, description, tags, visibility, workshop ID once published).
- `mod.info` is cached in-memory per game process — a full game restart (not just re-opening the mods menu) is needed to see edits reflected in-game.
- Do not modify files under the Steam install or Workshop cache roots — they're regenerated/overwritten by Steam and are read-only references for this workflow.
