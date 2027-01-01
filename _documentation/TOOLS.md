# Tools: every script, compiler, generator and command

What you can run in this repo, what each one writes, and what it can break.
Last checked **2026-12-23** on Godot 4.7.1, against `main` at `6613ee8`. Tools marked ✔ were run that day on a throwaway copy.

**Add, rename or remove a tool? Update its row here in the same change.**

- [How to run things](#how-to-run-things)
- [Which tool do I need?](#which-tool-do-i-need)
- [Data compilers](#data-compilers-csv--tres)
- [Level generators](#level-generators)
- [Mesh library and tile tools](#mesh-library-and-tile-tools)
- [Enemy model and animation tools](#enemy-model-and-animation-tools)
- [VFX and shader tools](#vfx-and-shader-tools)
- [Pixel grass art](#pixel-grass-art)
- [Icons](#icons)
- [Build and install](#build-and-install)
- [Tests and debugging](#tests-and-debugging)
- [Editor plugins](#editor-plugins)
- [Runtime helpers in Scripts/Utilities (not tools)](#runtime-helpers-in-scriptsutilities-not-tools)
- [Known problems](#known-problems)

## How to run things

Three kinds of script. The first line of code tells you which one you have.

| Script starts with | How to run it |
|---|---|
| `extends SceneTree` | Terminal, from the repo root: `godot --path . --headless -s res://path/to/script.gd` |
| `extends EditorScript` | Godot editor only: open it in the Script editor, then **File → Run** (Ctrl/Cmd+Shift+X). Many have a headless `Build*.gd` twin. |
| `extends EditorScenePostImport` | Never run by hand. Set as the import script of a `.glb` in the Import tab. |

- **Fresh clone:** run `godot --headless --path . --import` once first. Without the `.godot` cache, `class_name` types do not resolve.
- **Start from a clean git tree**, then read `git diff` afterwards. That is your undo.
- **Exit code 0 is not proof.** Look for the script's own "compiled N" or "built" line.
- **Harmless noise:** `GameState: No save file found…`, `1 resources still in use at exit`.
- **Capture tools need a real GL context.** On a machine with no display, wrap them in `xvfb-run` (commands below). `--headless` renders nothing.

## Which tool do I need?

| I changed / want to… | Run |
|---|---|
| `Data/basic_items.csv` | `BuildItems.gd` |
| `Data/Loot.csv` | `BuildLoot.gd` |
| `Data/recipes.csv` | `BuildRecipes.gd` after compiling ingredients and outputs |
| `Data/Skills.csv` | `BuildSkills.gd` |
| `Data/Spells.csv` | `SpellCompiler.gd` in the editor (no headless twin) |
| `Data/status_effects.csv` | `BuildStatusEffects.gd` |
| `Data/Enemies.csv` | `BuildEnemies.gd` |
| `Data/Character_Classes.csv` | `ClassCompiler.gd` in the editor |
| `Data/Character_Races.csv` | `RaceCompiler.gd`, but it is broken today, see [Known problems](#known-problems) |
| `Data/Class_Progression.csv`, `Data/Lore/Bosses.csv` | Nothing. The game reads them directly at runtime. |
| A new forest map | `GenerateForestLevel.gd` |
| A new cave / dungeon | `GenerateCaveLevel.gd` / `GenerateDungeonLevel.gd` |
| Repaired cave walls after painting floor by hand | `RebuildCaveWalls.gd` |
| New enemy with Mixamo clips | `BuildEnemyModels.gd` |
| To find missing icons | `icon_scanner.py` |
| A picture of a map or effect | [capture tools](#vfx-and-shader-tools) |
| To jump around the running game | Debug menu, backtick key |

## Data compilers (CSV → .tres)

All in `Scripts/Utilities/`. Edit the CSV, compile, then commit the CSV and the `.tres` files together.
**Compiling rewrites every row's `.tres`**, so values changed only in the Inspector are lost. Put them in the CSV.

| CSV | Editor script | Headless | Writes |
|---|---|---|---|
| `Data/basic_items.csv` | `ItemCompiler.gd` | `BuildItems.gd` ✔ | `Data/Items/Equipment/`, `Consumables/`, `Misc/` |
| `Data/Loot.csv` (`gem_*`, `lrn_*`, `token_*` rows only) | `LootCompiler.gd` | `BuildLoot.gd` ✔ | `Data/Items/Loot/` |
| `Data/Skills.csv` | `SkillCompiler.gd` | `BuildSkills.gd` ✔ | `Data/Skills/` |
| `Data/Spells.csv` | `SpellCompiler.gd` | none | `Data/Spells/` |
| `Data/status_effects.csv` | `StatusEffectCompiler.gd` | `BuildStatusEffects.gd` ✔ | `Data/StatusEffects/` |
| `Data/recipes.csv` | One to four item/count pairs per output | `BuildRecipes.gd` ✔ | `Data/Recipes.tres` |
| `Data/Enemies.csv` | `EnemyCompiler.gd` | `BuildEnemies.gd` ✔ | `Data/Enemies/`, materials in `resources/Enemies/Kenny/Materials/` |
| `Data/Character_Classes.csv` | `ClassCompiler.gd` | none | `Data/Classes/` |
| `Data/Character_Races.csv` | `RaceCompiler.gd` (broken) | none | `Data/Races/` |

```bash
godot --path . --headless -s res://Scripts/Utilities/BuildSkills.gd
```

- On 2026-12-23 the five headless compilers changed no gameplay values, so the committed `.tres` files match their CSVs. Items, loot and enemies did
  produce a small diff of header and id lines (`load_steps`, `ext_resource` ids). That churn is harmless; leave it out of your commit if it is all you see.
- Removing a CSV row does **not** delete its old `.tres`. Delete that by hand.
- `Skills.csv` and `Spells.csv` have a `shader` column naming a template in `vfx/sequences/`. See `vfx/README.md`.
- After merging branches that both touched a CSV, merge the CSV and recompile. Do not hand-merge the `.tres` files.
- Column reference: `SKILLS_AND_SPELLS.md`, `ITEMS_AND_LOOT.md`, `ENEMY_ROSTER.md`, `LEVELING.md`.

Related one-off: `level_default_starters.gd` points `Data/default_save.tres` at the cats in `Data/StarterParty/`. It currently fails, see [Known problems](#known-problems).

## Level generators

> **These overwrite the whole scene.** Most shipped maps were edited by hand after they were generated. Running the generator again throws
> that work away. To change a shipped map, edit the scene. To make a new one, copy the generator and give it a new output name.

Nodes that disappeared when each generator was re-run on 2026-12-23:

| Script (`Scripts/Utilities/`) | Headless | Writes | Lost on a re-run |
|---|---|---|---|
| `generate_green_grove.gd` | itself ✔ | `Scenes/GreenGrove.tscn` | **Legacy only. Overwrites the expanded grove, patrols, search spots, cave and gate.** |
| `GenerateGroveCave.gd` | itself ✔ | `Scenes/Caves/GroveCave.tscn` | Replaces the complete Root Hollow floor using CaveFloorBuilder. Both stairs lead to CaveExitArrival. |
| `generate_castle_hollow.gd` | itself ✔ | `Scenes/CastleHollow.tscn` | **SunkenKeep, RiverMaze, dice locks, clue stones, Bridge Warden, altar, SignPost, PixelGroundApplier** |
| `GenerateVeroWoodDungeon.gd` | `BuildVeroWoodDungeon.gd` ✔ | `Scenes/Dungeons/VeroWoodDungeon_Upper.tscn`, `VeroWoodDungeon.tscn` | **The Arcanum Shard**, two corridors, MapFogProfile |
| `GenerateGloomReachDungeon.gd` | `BuildGloomReachDungeon.gd` ✔ | `GloomReachDungeon_Upper`, `_Middle`, `GloomReachDungeon` | MapFogProfile on all three floors |
| `GenerateBrokenBoneMarshDungeon.gd` | `BuildBrokenBoneMarshDungeon.gd` ✔ | `BrokenBoneMarshDungeon.tscn` | MapFogProfile |
| `GenerateBattleTestArena.gd` | `BuildBattleTestArena.gd` ✔ | `BattleTestArena.tscn` | No named nodes |
| `GenerateFeroShawDungeon.gd` | none | `FeroShawDungeon_Upper`, `FeroShawDungeon` | Not tested. Assume hand edits are lost (a secret wall was placed there). |
| `GenerateWindmillCaves.gd` | none | `Scenes/Caves/WindmillCave1`, `2` | Not tested. Same warning; Cave1 also has a secret wall. |
| `GenerateStoneTrail.gd` | itself (headless script) | `Scenes/StoneTrail.tscn` and its `Scenes/Environment/StoneTrail*` parts | **Every hand-placed node.** `-- rock` only re-bakes the cliffs around the painted FloorMap and keeps all nodes. `-- caves` rebuilds `StoneTrailCave1`–`3` and `StoneTrailGrotto1`–`3` instead. |

Only node names were compared, so changed properties on surviving nodes can be lost too.

For making **new** maps. Edit the CONFIG block at the top, then File → Run:

| Script | Makes | Safety |
|---|---|---|
| `GenerateForestLevel.gd` | `Scenes/<scene_name>.tscn`, mixing VeroWood, FeroShaw and BrokenBoneMarsh features (sky, lighting, ground, walls, enemies, fog, rain, eye height) | Refuses to replace an existing scene unless `overwrite_existing` is true |
| `GenerateCaveLevel.gd` | One cave, `Scenes/Caves/<LEVEL_NAME>.tscn` | **Overwrites.** Ships set to `BrokenBoneMarshCave`, a live map. Change `LEVEL_NAME` first. |
| `GenerateDungeonLevel.gd` | One dungeon floor, `Scenes/Dungeons/<LEVEL_NAME>.tscn` | **Overwrites.** Ships set to `DungeonLevel2`. Change `LEVEL_NAME` first. |
| `RebuildCaveWalls.gd` | Rebuilds `WallMap` of the **open** cave from its `FloorMap`; keeps crystals | Does not save. Check it, then press Ctrl/Cmd+S. |

After making a map: link it with `MapTransition` / a gate (`OVERWORLD_TOPOLOGY.md`), add it to the lists in `Scripts/Testing/DebugMenu.gd`, and add a
`ShardLedger.CATALOG` row if it holds a shard. More detail: `CAVE_LEVELS.md`, `DUNGEON_LEVELS.md`, `WEATHER.md`.

## Mesh library and tile tools

EditorScripts in `Scripts/Utilities/`. The first five act on the **open scene** and leave saving to you. Full guide: `TILE_PIPELINE_README.md`.

| Script | Does |
|---|---|
| `PrepareMeshLibraryScene.gd` | **Start here.** Runs the next four steps in one go, ready for *Export As → MeshLibrary* |
| `MakeNodesLocal.gd` | Unlinks top-level instances from their `.glb` / `.tscn` |
| `ScaleTilesTo2M.gd` | Scales meshes to 2×2×2 and doubles tile spacing. **Run once**: each run doubles the spacing again |
| `GenerateTileCollisions.gd` | Adds trimesh collision to tiles that have none |
| `ArrangeLibraryGrid.gd` | Lays tiles out in a 6-column grid |
| `build_mesh_library.gd` | Alternative to the built-in export. Writes `resources/mesh_library/forest_mesh_kenny.tres` with convex collision |
| `GenerateBlackMarshMeshLibrary.gd` | Recolours `knature_mesh_library.tres` into `blackmarsh_mesh_library.tres`. Edit `PALETTE`, re-run. Copy it to make another colour set |
| `TextureMaterialGenerator.gd` | Writes `texture-a.tres` … `texture-r.tres` in `resources/Enemies/Kenny/` |

## Enemy model and animation tools

Full guide: `MIXAMO.md`.

| Tool | Status | Does |
|---|---|---|
| `MergeEnemyAnims.gd` / `BuildEnemyModels.gd` ✔ | **Use this** | Merges the clip `.glb` files in `resources/Enemies/<slug>/` into one `<slug>.glb`. Add `-- <slug> [max texture size]` for one enemy only. Prints `0 merged` when no folder has new clips, which is the case today |
| `BakeEnemyAnimPacks.gd` | Older | Bakes a `Fight_Idle.glb` folder into `battle_anims.res` through `Scripts/3D/EnemyAnimPackLoader.gd` |
| `model_animation_importer.gd` | Older | Import script: renames `Armature\|idle` style clips. No model uses it now |
| `blobby_post_import.gd` | In use | Import script for `resources/Enemies/blobby.glb` (turns it upright) |
| `fbx_to_glb.sh <folder>` | In use | Converts every `.fbx` in a folder to `.glb` beside it. Needs `assimp` |

## VFX and shader tools

Guides: `vfx/README.md`, `Shaders/environment/README.md`.

| Script | Run | Writes |
|---|---|---|
| `vfx/tools/build_starter_sequences.gd` | headless ✔ | Starter templates in `vfx/sequences/` |
| `vfx/tools/build_skill_sequences.gd` | headless ✔ | Skill templates in `vfx/sequences/`. Then run `BuildSkills.gd` |
| `vfx/tools/build_spell_sequences.gd` | headless ✔ | Spell templates in `vfx/sequences/`. Then run `SpellCompiler.gd` |
| `Shaders/environment/tools/build_presets.gd` | headless ✔ | `Shaders/environment/presets/PG_*.tres` |
| `Shaders/environment/tools/build_preview.gd` | headless ✔ | `PixelGroundApplier.tscn` (used by live maps) and the preview scene |
| `Shaders/environment/tools/capture_preview.gd` | GL ✔ | `Shaders/environment/preview.png`, `preview_fp.png` |
| `vfx/demo/capture_contact_sheet.gd` | GL ✔ | `vfx/demo/contact_sheet.png`, all effects in one picture. `-- --no-pulse` leaves out the full-screen pulse |
| `vfx/tools/capture_template.gd` | GL ✔ | `user://template_<id>.png`. Args: template id, seconds after the hit, enemies hit |

The `build_*` scripts overwrite Inspector tweaks to the files they write. On 2026-12-23 they matched the committed values.

To see effects by hand, open `vfx/demo/VFXDemo.tscn` and press F6.

GL capture without a display:

```bash
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
  --resolution 1280x720 -s res://vfx/tools/capture_template.gd -- overdrive_strike 0.3 3
```

## Pixel grass art

| Tool | Does |
|---|---|
| `python3 tools/pixel_grass/paint_grass.py` ✔ | Repaints `resources/Textures/grass_*.png` and `resources/grass/pixel_grass_atlas.png`. Needs Pillow. Same output every run |
| `tools/pixel_grass/capture_level.gd` (GL ✔) | Takes a picture of any level at eye height |

`capture_level.gd` is the quickest way to look at a map without playing:

```bash
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
  --resolution 1280x720 -s res://tools/pixel_grass/capture_level.gd -- \
  res://Scenes/VeroWood.tscn /tmp/verowood.png new SpawnPoint 0 -8 2 0.5
```

Arguments: level, output file, `new` (or `old` for the pre-pixel-art look), marker, yaw, pitch, height, time of day (0.5 = noon).
It prints script errors because the level is loaded without the game world around it. Check that the picture was written.

## Azurian Drone model

| Tool | Does |
|---|---|
| `python3 tools/make_azurian_drone.py` ✔ | Builds the rock monster `resources/Enemies/azurian_drone/azurian_drone.glb` out of the Enraged Azurian (`generated/azurian_pixel.glb`, only read). Same skeleton and clips. Colors, plate count, boulders and crystals are lists at the top. **Overwrites the glb.** Needs numpy and Pillow. Same output every run |

## Icons

| Tool | Does |
|---|---|
| `python3 icon_scanner.py [folder] [out.csv] [--all]` ✔ | Lists image paths that will not load, with a suggestion for each. **Overwrites `missing_icons.csv`** unless you name another file. It cannot see paths built in code. 0 problems on 2026-12-23 |
| `_extra/iconfix.sh` | Replaces `.svg` files in the **script's own folder** with same-named ones from an icon set on the owner's Mac. Copy it into the icon folder first. Mac only |
| `../icon_builder` | Separate project beside this repo on the owner's Mac. Makes and places new icons |

Icons belong in `ui/icons/<kind>/`.

## Build and install

| Command | Result |
|---|---|
| `./build.sh` | Mac + Android |
| `./build.sh mac` | `build/macos/Shards.zip` |
| `./build.sh android` | `build/android/Shards.apk`. Makes a playtest signing key on first run |
| `./build.sh web` | `build/Shards_web.zip`, ready for itch.io |
| `./install_android.sh [--no-launch] [file.apk]` | Installs over USB with `adb` and starts the game. `ANDROID_SERIAL=<id>` picks a phone |

Needs Godot's export templates; Android also needs the Android SDK and Java. Set `GODOT=/path/to/Godot` if it is not in the usual place.
Windows, Linux and the Play Store AAB have presets in `export_presets.cfg` but no wrapper: use **Project → Export**.
`build/` is not committed. Keep the keystore safe: an APK signed with a different key cannot update an installed copy.

## Tests and debugging

```bash
# All tests: 357 passed in about 10 seconds on 2026-12-23
godot --path . --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit

# One file
godot --path . --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/combat/test_combat_math.gd -gexit

# Does it start?
godot --path . --headless --quit-after 2
```

`-gdir` (or `-gtest`) is required. The repo has no `.gutconfig.json`, so without it GUT runs nothing.

| Tool | Does |
|---|---|
| Debug menu (`Scripts/Testing/DebugMenu.gd`) | Press backtick in an editor or debug build. Jump to any map, level up, heal, add gold or items, set the time, storms, phone layout preview, battle test arena |
| Battle Test Arena | `Scenes/Dungeons/BattleTestArena.tscn`, from the debug menu. Pick any enemy group and fight it |
| `puzzles/scenes/PuzzleDemo.tscn` | Opens every door puzzle. Press F6 |
| `Scenes/Testing/ShaderTest.tscn` | Scratch scene for shaders |
| **Dev Start Override** on `world.tscn` → MapManager | Skips the menu and loads the test party on the default map. Editor only |
| `game.mjs` | Run, log and screenshot helper on the owner's Mac. Commands are in `AGENTS.md` |

## Editor plugins

| Folder in `addons/` | What |
|---|---|
| `godot_ai` | Godot AI 4.6.1: MCP server that lets an AI client drive the open editor. Set it up from its dock. Needs `uv`. Third-party code, do not edit |
| `gut` | GUT 9.5.0 unit tests |
| `dice_roller` | 3D dice control |
| `game_menu_kit`, `settings_menu`, `pulselite_ui` | Main menu, settings screen, interface sounds |

A second MCP server, `godot` (`@coding-solo/godot-mcp`), is configured in `.cursor/mcp.json` with paths for the owner's Mac.

## Runtime helpers in Scripts/Utilities (not tools)

The game or other scripts use these. Do not run them.

| Script | Used for |
|---|---|
| `CaveGenerator.gd` | Cave layout and automatic walls |
| `CaveFloorBuilder.gd` | Builds a cave scene from settings (Windmill and Stone Trail generators) |
| `StoneTrailLayout.gd`, `StoneTrailBuilder.gd`, `MountainRockBuilder.gd`, `StoneTrailCaveBuilder.gd` | Maze plan, level scene, cliff mesh and caves for `GenerateStoneTrail.gd` |
| `PartyGearLoot.gd` | Rolls gear that fits the party's classes |
| `StatusEffectDatabase.gd` | Looks up status effects by id |
| `RosterSaveSystem.gd` | Old name for `Scripts/Progression/CharacterRoster.gd`. Use that instead |
| `mesh_library_recolor.gd` | `MeshLibraryRecolor.recolor()`, used by the Black Marsh generator |

The dungeon equivalents are in `Scripts/Dungeon/` (`DungeonGenerator.gd`, `DungeonFloorBuilder.gd`).

## Known problems

Found while checking this page on 2026-12-23. Not fixed yet.

1. **`RaceCompiler.gd` cannot find its CSV.** It looks for `res://Character_Races_Races.csv`; the file is `Data/Character_Races.csv`. Until `CSV_PATH`
   is fixed, edit `Data/Races/*.tres` directly.
2. **`level_default_starters.gd` fails headless** with "is not a character" and exits 1 without changing anything. It names game classes in its own
   code, so Godot compiles them before the autoloads (`SignalBus`, `GameLogger`) exist. The working `Build*.gd` runners avoid this.
   The game builds its test party from `Data/StarterParty/` itself, so play is not affected.
3. **`SpellCompiler.gd` and `ClassCompiler.gd` have no headless twin.** For spells, copy `BuildSkills.gd` and swap the class and function names
   (`SpellCompiler.compile_spells()`). That was tried on 2026-12-23 and works. `ClassCompiler.compile_professions()` is not static, so it needs a small change first.
