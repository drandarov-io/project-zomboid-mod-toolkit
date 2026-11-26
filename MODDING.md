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

`icon=` is the square image the Build 42 mod list draws next to the mod name at the small font height plus 6 px (`ModListBox.lua:201`), and the load order list at 28 px (`ModOrderListBox.lua:235`). Like `poster=`, it resolves against the version folder first, then `common/` (`ChooseGameInfo.java:243`). Without it the list shows the icon of the mod's `category=` (`map`, `vehicle`, `features` or `modpack`), or nothing if that is unset too (`ModSelectorModel.lua:73`). A copy of the 256x256 Workshop `preview.png` works.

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

### Publishing to the Workshop

The in-game uploader publishes a folder from `Zomboid/Workshop/`, so deploy the mod there first. The WORKSHOP entry on the main menu only appears when the game runs through Steam (`MainScreen.lua:511`).

1. Main menu, WORKSHOP, Create and update items.
2. Pick the folder. Title, description, tags and visibility are read from its `workshop.txt` (`SteamWorkshopItem.readWorkshopTxt`). Next writes the values on the page back to that file (`WorkshopSubmitScreen.lua:351`).
3. Without an `id=` in `workshop.txt` the uploader asks whether to create a new item or enter the ID of an existing one. A new item's ID is written to `workshop.txt` (`WorkshopSubmitScreen.lua:1158`).
4. Edit Change Notes, then Upload to Steam Workshop now!.

Every upload sets the title, description, visibility, tags, content and preview image of the Steam item (`SteamWorkshop.java:137`), so the Workshop page always ends up with the values from `workshop.txt`. Edits made in the uploader, including a new ID, only change the deployed copy, and `deploy_local.ps1` mirrors over it on the next run: copy them back to the mod's source.

The uploader validates the folder first (`SteamWorkshopItem.validateContents`):

| Item | Rule |
|------|------|
| `preview.png` next to `Contents/` | Required. At most 1,024,000 bytes, square, 256 or 512 px (`SteamWorkshopItem.java:487`) |
| `Contents/` | Only the folders `mods`, `buildings` and `creative`, no loose files |
| Files under `Contents/` | No `.exe`, `.dll`, `.bat`, `.app`, `.dylib`, `.sh`, `.so` or `.zip`, except map `pyramid.zip` files (`SteamWorkshopItem.java:256`) |
| Tags | Only tags listed in the game's `media/WorkshopTags.txt` are kept (`WorkshopSubmitScreen.lua:1447`) |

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

### Custom character traits (Build 42)

Build 42 removed the B41 Lua `TraitFactory.addTrait(...)` API entirely. Adding a custom trait now needs **two parts**, confirmed against a real working Workshop mod ("More Traits", `1299328280`):

1. **`media/registries.lua`** — a plain Lua file (no `Events` wrapper) at the mod's `media/` root, loaded early, before `media/scripts/*.txt` is parsed. It must call `CharacterTrait.register("Namespace:TraitId")` for every custom trait, unconditionally at file scope:
   ```lua
   MyModRegistries = {}
   MyModRegistries.myTrait = CharacterTrait.register("MyMod:MyTrait")
   ```
   Skipping registration leaves the `character_trait_definition` script pointing at a missing `CharacterTrait`, which **aborts script loading** (fatal under `-debug`). This file name/location is a convention read automatically — it doesn't need to be referenced anywhere in `mod.info`.
2. A **`media/scripts/*.txt`** file with a `character_trait_definition` block per trait (same `module { }` syntax as other script types), referencing the registered id:
   ```
   module MyMod
   {
       character_trait_definition MyMod:MyTrait
       {
           IsProfessionTrait = false,
           DisabledInMultiplayer = false,
           CharacterTrait = MyMod:MyTrait,
           Cost = -4,
           UIName = UI_trait_MyTrait,
           UIDescription = UI_trait_MyTraitDesc,
           Texture = SomeFolder/SomeIcon,
           MutuallyExclusiveTraits = MyMod:OtherTrait,
       }
   }
   ```
   `Texture =` (optional) resolves against the mod's own `media/textures/<path>.png` (same shared-texture lookup used by item icons).

At runtime, check traits via `playerObj:hasTrait(MyModRegistries.myTrait)` — the old `playerObj:HasTrait("StringId")` no longer exists (`hasTrait` only accepts `CharacterTrait` objects or varargs, never a raw string).

To dynamically hide a trait (e.g. based on server/sandbox options, which a static script file can't express), remove it from `CharacterTraitDefinition.characterTraitDefinitions` (a Lua-accessible map) on `Events.OnGameBoot`, after scripts have loaded — this is the pattern "More Traits" uses in its `HideTraits.lua`:
```lua
local function removeTraits()
    local traitDefs = CharacterTraitDefinition.characterTraitDefinitions
    if traitDefs:containsKey(MyModRegistries.myTrait) then
        traitDefs:remove(MyModRegistries.myTrait)
    end
end
Events.OnGameBoot.Add(removeTraits)
```
Removing a definition also requires stripping it from any other trait's `MutuallyExclusiveTraits` list, or `CharacterCreationProfession` errors on a stale reference during character creation.

### Tooling

- **VS Code** is the community standard, with the **Umbrella** extension for Lua API syntax highlighting and **Project Zomboid Script Support** / **Zed Script** for `scripts` files.
- Reference the [JavaDocs](https://projectzomboid.com/modding/) and/or [decompiled game code](#4-java-modding) to know what's exposed instead of guessing — hallucinated methods are the single most common AI-assisted modding failure (see §6).

#### Ctrl+Click / go-to-definition setup

[Umbrella](https://github.com/PZ-Umbrella/Umbrella) is a set of [EmmyLua](https://marketplace.visualstudio.com/items?itemName=tangzx.emmylua) type stubs for the Lua API — install the **EmmyLua** VS Code extension (not `sumneko.lua`/LuaLS: per Umbrella's own docs, LuaLS doesn't support the generics/overloads its stubs use and is "by far the inferior language server" for this purpose). This toolkit's [setup-umbrella.ps1](setup-umbrella.ps1) clones Umbrella into a git-ignored `tools/Umbrella/` folder.

A single `.emmyrc.json` at the root of the multi-root workspace (e.g. `x:\modding\project-zomboid\.emmyrc.json`, one level above all mod repos) wires it up:

```json
{
    "$schema": "https://raw.githubusercontent.com/EmmyLuaLs/emmylua-analyzer-rust/refs/heads/main/crates/emmylua_code_analysis/resources/schema.json",
    "workspace": {
        "library": [
            "project-zomboid-mod-toolkit/tools/Umbrella/library",
            "<path to Project Zomboid install>/media/lua"
        ],
        "workspaceRoots": ["project-zomboid-mod-*/**/media/lua"]
    },
    "runtime": {
        "requirePattern": ["shared/?.lua", "client/?.lua", "server/?.lua"],
        "version": "Lua5.1"
    },
    "diagnostics": {
        "disable": ["unnecessary-if"]
    }
}
```

- `workspace.library` adds both the Umbrella stubs (Ctrl+Click into Java-exposed classes/methods jumps to their EmmyLua declaration) and the vanilla game's own `media/lua` (Ctrl+Click into vanilla `require()`s/globals jumps to real vanilla Lua source).
- `workspace.workspaceRoots` indexes every mod's `media/lua` folder together for cross-mod navigation.
- **EmmyLua only loads the first top-level `.emmyrc.json` it finds in a multi-root workspace** — don't add a second one per-mod, it'll be ignored.
- `diagnostics.disable` turns off `unnecessary-if`, which flags every existence guard on a global or method the stubs declare, e.g. `if sm and sm.setOverrideSearchManager then`.

### Static check and unit tests

Two scripts check a mod's Lua outside the game. Both take `-SourceRoot` (default: the current folder).

| Script | Checks | Needs |
|--------|--------|-------|
| [check_lua.ps1](check_lua.ps1) | Runs `emmylua_check`, the command-line build of the EmmyLua analyzer, with the workspace `.emmyrc.json`: syntax errors, undefined globals, calls to fields or methods the Umbrella stubs don't declare | [setup-umbrella.ps1](setup-umbrella.ps1) and the `.emmyrc.json` above. `emmylua_check` is downloaded to `tools/` on first use |
| [run_tests.ps1](run_tests.ps1) | Runs every `tests\*_spec.lua` of the mod under LuaJIT with [testing/harness.lua](testing/harness.lua) | LuaJIT: `winget install DEVCOM.LuaJIT`, then a new terminal |

```powershell
..\project-zomboid-mod-toolkit\check_lua.ps1 -Ignore "media/**"   # e.g. skip a Build 41 copy
..\project-zomboid-mod-toolkit\run_tests.ps1 -Filter "foo*"       # only tests\foo*_spec.lua
```

`check_lua.ps1` always skips `tests/**`, since specs use the harness globals instead of the game API. It exits with 1 on errors such as undefined globals; warnings are printed but exit with 0. `run_tests.ps1` exits with 1 if a test fails.

LuaJIT implements Lua 5.1, the language version of Kahlua. The harness gives spec files these globals:

| Global | Use |
|--------|-----|
| `describe(name, fn)`, `it(name, fn)`, `before_each(fn)` | Group tests and run setup before each test |
| `expect.eq(actual, expected)`, `expect.near(actual, expected, tolerance)`, `expect.truthy(v)`, `expect.falsy(v)`, `expect.fails(fn, pattern)` | Assertions. `eq` compares plain tables by content. Each takes an optional note as the last argument |
| `harness.sandbox(globals)` | A fresh global table that falls back to the real globals, so state never leaks between tests |
| `harness.load(env, relPath, ...)` | Runs a mod file, path relative to the mod folder, with `env` as its globals |
| `harness.events()` | A stand-in `Events` table. Returns `events, fire, handlers`: `fire("EveryOneMinute", ...)` calls the handlers added so far |
| `harness.root` | The mod folder |

`tests/` is added to `package.path`, so specs can `require` helpers from it. The usual layout is a `tests/mocks.lua` that builds the game globals the mod calls (players, stats, moodles, `ZombRand`, `SandboxVars`, time) in a sandbox, loads the mod's real files into it with `harness.load` and returns a handle to drive and inspect it. Base the fakes on the decompiled code and cite it, e.g. moodle thresholds from `Moodle.java`. The Pass Out mod's `tests/` folder is a complete example.

Unit tests don't cover rendering, animations, sounds or multiplayer sync. Check those in debug mode.

### Testing in debug mode

Add `-debug` to the game's Steam launch options (Properties, General, Launch Options). The flag sets `Core.debug` (`MainScreenState.java:227`) and enables these tools:

| Tool | Where | Use |
|------|-------|-----|
| Lua console | `` ` `` key in game (`GameWindow.java:738`) | Run Lua against the live game, e.g. `getPlayer():getStats():set(CharacterStat.FATIGUE, 1)` |
| Debug menu | Bug icon in the in-game sidebar (`ISEquippedItem.lua:453`) | General debuggers (Game tab with a Game Speed slider, Body tab with stat sliders such as Fatigue and Panic, Search Mode), Player's Stats, Cheats, Sandbox Settings |
| Lua debugger | F11 in game (`GameWindow.java:726`) | Breaks into the Lua debugger |
| Reset Lua | Main menu button, only shown in debug mode (`MainScreen.lua:410`) | Reloads everything without restarting the game |

Debug menu panels to know about:

| Panel | Notes |
|-------|-------|
| General debuggers, Game tab, Game Speed | 0 to 1000 (`ISGameDebugPanel.lua:42`). `EveryOneMinute` fires at most once per frame (`GameTime.java:658`), so at high speeds several in-game minutes pass between two calls. Code that compares `getGametimeTimestamp()` stays exact, code that counts calls runs slower in game time |
| Cheats, God Mode | Resets fatigue, endurance, temperature and hunger on every update (`IsoGameCharacter.java:9135`). Turn it off when testing anything that depends on these stats |
| Cheats, Invisible | Zombies drop the character as a target (`IsoZombie.java:809`). Leaves stats alone, but mutes sounds played through the character (`CharacterSoundEmitter.java:155`) |
| Player's Stats, Add Trait | Lists every trait in `CharacterTraitDefinition.getTraits()` the character doesn't have, including a mod's (`ISPlayerStatsChooseTraitUI.lua:24`). Untick "Good Trait" to list traits with a negative cost |
| Sandbox Settings | In single-player, Apply only changes the Java options (`ISServerSandboxOptionsUI.lua:739`, `SandboxOptions.set`). Run `getSandboxOptions():toLua()` in the Lua console afterwards to copy them into `SandboxVars`, which is what mods read |

How changes get into a running game:

| Action | Effect |
|--------|--------|
| Quit to the main menu (`IngameState.exit`, `IngameState.java:960`) | Reloads all Lua, scripts, registries, translations and `mod.info` files |
| Reset Lua (`Core.ResetLua`, `Core.java:3895`) | Same as quitting to the main menu |
| Reload in the debug Lua file browser or source window (`LuaManager.reloadLuaFile`, `LuaManager.java:3693`) | Runs one file again in the current Lua state. Event handlers and function wrappers it adds are registered a second time |
| Changing files in a mod's root folder or its `media` folders (`ZomboidFileSystem.java:493`) | No Lua reload. On the main menu, the mod list and `mod.info` files are re-read 2 seconds later (`ZomboidFileSystem.update`, `ZomboidFileSystem.java:1306`) |

The dev loop for a Lua mod is: run `deploy_local.ps1`, quit to the main menu (or press Reset Lua there) and load the save again.

Multiplayer and split-screen:

- Hosting from a `-debug` game starts the server with `-Ddebug` (`CoopMaster.java:100`), and debug clients may join it. A dedicated server only accepts debug clients whose role has the `ConnectWithDebug` capability (`ConnectToServerState.java:191`).
- Server settings are in `%UserProfile%\Zomboid\Server\<servername>.ini`, its sandbox options in `<servername>_SandboxVars.lua` next to it. `SleepAllowed` and `SleepNeeded` default to `false`.
- In game, pressing A on a controller without a player opens the split-screen join prompt (`JoyPadSetup.lua:330`).

Log files in `%UserProfile%\Zomboid\`:

| File | Written by |
|------|------------|
| `console.txt` | The game client and single-player (`MainScreenState.java:173`) |
| `coop-console.txt` | The server started with Host (`CoopSlave.java:37`) |
| `server-console.txt` | A dedicated server (`GameServer.java:437`) |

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

This repo replaces the old Gradle `buildWorkshop`/`localDeploy`/`localUndeploy` tasks some Lua mods accumulate for jobs that don't actually need a JVM build tool:

1. Copying `media/` + `mod.info` + `poster.png`/`icon.png` into `Contents/mods/<id>/` and syncing that into `~/Zomboid/Workshop/<id>/`. **Lua has no compile step**, so this is a pure file-copy problem — see [deploy_local.ps1](deploy_local.ps1).
2. Referencing a decompiled game jar + sources jar so an IDE can `Ctrl+Click` into Java classes called from Lua. This only needs a `source/` folder to be open/searchable, no jar dependency or classpath resolution — see [setup-decompiler.ps1](setup-decompiler.ps1).
3. Fetching the [Umbrella](https://github.com/PZ-Umbrella/Umbrella) EmmyLua stubs so an IDE can `Ctrl+Click` into Java-exposed classes/methods from Lua without opening the decompiled source — see [setup-umbrella.ps1](setup-umbrella.ps1) and [§3 Tooling](#tooling).
4. Checking a mod's Lua without starting the game: a static check against the same stubs and unit tests under LuaJIT. See [check_lua.ps1](check_lua.ps1), [run_tests.ps1](run_tests.ps1) and [§3 Static check and unit tests](#static-check-and-unit-tests).

```
setup-decompiler.ps1   # downloads ZomboidDecompiler fresh from its own GitHub releases (not
                       # vendored here) and produces decompiled/lib/*.jar + decompiled/source/
setup-umbrella.ps1     # clones Umbrella fresh from its own GitHub repo (not vendored here) and
                       # produces tools/Umbrella/library/, referenced by the workspace's .emmyrc.json
deploy_local.ps1       # assembles the Build 41/42 folder layout (§2) from a mod's source folder
                       # and robocopies it into ~/Zomboid/Workshop/<id>/
check_lua.ps1          # downloads emmylua_check into tools/emmylua_check/ on first use and runs it
                       # over a mod's Lua with the workspace's .emmyrc.json
run_tests.ps1          # runs a mod's tests\*_spec.lua with LuaJIT and testing/harness.lua
```

Both `tools/` (the downloaded decompiler, Umbrella and emmylua_check) and `decompiled/` (the decompiler's output) are git-ignored and safe to delete or regenerate at any time, e.g. after a Project Zomboid update — just re-run the relevant setup script.

**Gradle remains the right tool if you do actual Java modding** (§4): Java mods have a real compile step, real dependency resolution against `projectzomboid.jar`, and benefit from Gradle's incremental build + packaging. Point a Gradle mod's `gradle.properties` at the jars in `decompiled/lib/` rather than hand-invoking `javac`.

## 6. General guidance & pitfalls

- **AI-generated Lua/Java is prone to hallucinating methods that don't exist.** The wiki explicitly calls this out: wrapping a hallucinated call in `if object.notAFunction then ... end` doesn't fix it, it just makes the bug silent (the branch never executes). Verify every Java method/field against the JavaDocs or decompiled source before trusting it; unexplained `pcall` usage is a red flag for the same reason (PZ Lua errors are meant to surface as red error text, not be silently swallowed).
- Prefer overwriting/hooking specific functions over whole vanilla files, for compatibility with other mods.
- The Workshop `preview.png` must be a square 256 or 512 px PNG (see [Publishing to the Workshop](#publishing-to-the-workshop)). The uploader doesn't check the `poster.png` named in `mod.info`.
- `require=` in `mod.info` declares Mod ID dependencies (comma separated) so the game enforces load order/presence.
- See [workshop.txt](https://pzwiki.net/wiki/Workshop.txt) for the metadata file used by the in-game Workshop uploader (title, description, tags, visibility, workshop ID once published).
- `mod.info` is cached in-memory per game process and re-read when you quit to the main menu or press Reset Lua (see [Testing in debug mode](#testing-in-debug-mode)).
- Do not modify files under the Steam install or Workshop cache roots — they're regenerated/overwritten by Steam and are read-only references for this workflow.
