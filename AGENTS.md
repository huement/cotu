# AGENTS.md — Shards (Godot 4.7)

Blobber / Wizardry-style first-person grid crawler. Space-cat party, ATB combat, CRT HUD.
Engine: **Godot 4.7** (`config/features` in `project.godot`; checked with 4.7.1), GL Compatibility renderer. Language: **GDScript 2.0**, strictly typed.

This file is the shared briefing for every AI agent (Claude, Codex, Cursor, Copilot, Gemini…). `CLAUDE.md` and
`GEMINI.md` only point here, so edit this file, not those. Deep system docs live in `_documentation/`. Prefer those over guessing.

**New to the project?** Read this file, then [`_documentation/AGENT_HANDOFF.md`](_documentation/AGENT_HANDOFF.md)
(setup from a fresh clone, step-by-step recipes, known traps, open work).
**Need a script, compiler, generator or build command?** [`_documentation/TOOLS.md`](_documentation/TOOLS.md) lists every one,
what it writes, and which ones overwrite hand-made work.

> **Before claiming a system is missing, read [`_documentation/SYSTEM_MAP.md`](_documentation/SYSTEM_MAP.md).**
> It lists every system (combat, spells, XP/leveling, gold, loot, shops, inventory, saves…), the files that own it,
> and whether it is done, partial or missing. It also lists stale file names that no longer exist
> (`world_turn_orchestrator.gd`, `combat_overlay.gd`, `models/`).

---

## Hard rules (do not violate)

1. **Strict static typing** on every `var`, param, and return. No untyped dynamics.
2. **SignalBus decoupling**: game logic never reaches into UI trees. Emit on `SignalBus`; UI listens.
3. **Composition over inheritance**: components + `Resource` data, not deep class trees.
4. **Grid movement**: `Vector2i` / cell math + Tweens + RayCast3D / GridMap. Never `CharacterBody3D` physics for party steps.
5. **Cardinal facings** on the wire are uppercase strings: `"NORTH" | "SOUTH" | "EAST" | "WEST"` (enums exist in code; convert at signal / save boundaries).
6. **Do not guess visual bugs** from source. Run the game, read logs, take a screenshot.
7. **Do not invent Godot 4.7 APIs** from memory. Query Context7 (`/godotengine/godot-docs`, 4.7 or latest stable) or read engine docs.
8. Prefer editing existing scripts/scenes over creating parallel systems.
9. **Never re-run a level generator on a shipped map** without reading its row in `_documentation/TOOLS.md`. They overwrite the whole scene, hand-placed nodes included.
10. **Folder names are case-sensitive in exports** but not on the owner's Mac. Use the existing `Shaders/`, never a new `shaders/`.

---

## Autoloads (`project.godot`)

| Name | Path | Role |
|---|---|---|
| `SignalBus` | `Core/SignalBus.gd` | Global event bus (exploration, combat, VFX, UI) |
| `GameState` | `Core/GameState.gd` | Session mode, party, save/load, encounter locks |
| `CombatManager` | `Scripts/Managers/CombatManager.gd` | ATB brain; **only emitter of `combat_ended`** |
| `TargetSelectionManager` | `Scripts/Managers/TargetSelectionManager.gd` | Pending item/ability between popup → combat |
| `GameLogger` | `Core/GameLogger.gd` | Log plumbing |
| `AudioManager` | `Core/AudioManager.gd` | BGM / SFX / voice |
| `VFXManager` | `vfx/VFXManager.gd` | Shader attack/magic VFX, hit-stop, chromatic pulse (`vfx/README.md`) |
| `LoreManager` | `Scripts/Singletons/LoreManager.gd` | Boss / lore rows from `Data/Lore/Bosses.csv` |
| `DebugMenu` | `Scripts/Testing/DebugMenu.gd` | Backtick (`` ` ``) debug menu: map jumps, level up, items, weather, battle arena. Removes itself in release builds |
| Menu / settings addons | `addons/...` | MenuKit, PulseLiteUI, SettingsManager |
| `_mcp_game_helper` | `addons/godot_ai/runtime/game_helper.gd` | Lets the Godot AI MCP plugin talk to the running game |

---

## Directory map

```
Core/                 Autoload singletons (SignalBus, GameState, Audio, Logger)
Scripts/
  player.gd           DungeonPlayer — grid party controller
  MapManager.gd       Sub-map swap without tearing down World/Player/HUD
  Components/         GridMovementComponent, etc.
  Managers/           CombatManager, LevelManager, BattleFacing, BattleArena (dungeon / cave battle room), TargetSelection
  Combat/             Pure combat helpers: Combatant, ActiveEffect, CombatMath, CombatTargeting, AbilityInfo
  Dungeon/            Procedural dungeon rooms / generator / boss chamber
  Environment/        MapTransition, caves, chests, day/night, interactables
  Enemies/            WorldEnemy, bosses, AI, ambush
  UI/                 BattleHUD, NineHUD, inventory, skills, menus
  Resources/          ItemData, SpellData, SkillData, EnemyData, SaveGame…
  Grid/               GridDefinitions, GridCommand
  3D/                 Enemy visuals, camera shake, weapon animator, boss juice
  Progression/        Character creation, roster, ability rules, class XP sheet, shard + automap ledgers
  Cutscenes/          Boss cutscenes
  Testing/            DebugMenu
  Utilities/          Generators, compilers (CSV → .tres), loot helpers (all listed in _documentation/TOOLS.md)
resources/            CatCharacter, DungeonParty, breeds, professions, mesh libs
Data/                 CSV sources + compiled .tres (Items, Enemies, Spells, Skills…)
puzzles/              Door lock puzzles (puzzles/README.md)
world/clues/          Clue props that hint at puzzle answers
tools/                Python / capture tools for the pixel grass art
vfx/                  Shader VFX: VFXManager autoload, effect scenes, demo bench (shaders in Shaders/vfx/)
Scenes/               world.tscn, maps, UI, dungeons, caves, menus
ui/                   Shared UI scenes / frames
  icons/              ALL game icons, one subfolder per kind: items/, loot/, spells/, skills/, status/, menu/ (SVG)
addons/               gut, godot_ai (MCP), dice_roller, game_menu_kit, pulselite_ui, settings_menu
_documentation/       System docs (source of truth for agents)
tests/                GUT unit tests (tests/combat/ = pure combat helpers)
```

Ignore when searching unless asked: `.godot/`, `*.import`, `*.translation`, `addons/gut/` internals, `_backup*`.

**Icons:** every icon lives under `res://ui/icons/<kind>/` (above). Never add icons next to data (`Data/...`) or
under `assets/`. Point `icon_path` in CSVs / `.tres` there. `python3 icon_scanner.py` lists missing or broken
icon references; new icons are generated and placed by the sibling `../icon_builder` project (`confirm.py`).

---

## Core gameplay contracts

### Party matrix (`resources/Party.gd` → `DungeonParty`)

- Exactly **6 slots**.
- **Front row**: indices `0, 1, 2` (melee-exposed).
- **Back row**: indices `3, 4, 5` (melee-safe; ranged / spells / claws).
- The row that combat reads is `CatCharacter.is_front_row`, not the slot number. Keep the two in step.
- At least one living member should remain front-row when reorganizing.
- Identity resource: `CatCharacter` → bridges vitals through `CharacterStats` getters/setters. Do not flatten that boundary.

### Exploration

- Player: `Scripts/player.gd` (`DungeonPlayer`) + `GridMovementComponent`.
- Maps swap via `MapManager.switch_map()` / `MapTransition.travel()` — keep Player + HUD alive.
- Arrival markers: named nodes (e.g. `SpawnPoint`, `CaveExitArrival`); facing uses marker **-Z**.
- Topology reference: `_documentation/OVERWORLD_TOPOLOGY.md`.

### Combat (ATB)

Canonical doc: **`_documentation/COMBAT_README.md`**.

Flow:

1. World enemy / boss emits `SignalBus.combat_started(group, party, facing)`.
2. `CombatManager` snapshots combatants, runs turn meters, resolves actions.
   Formulas are NOT in CombatManager — read the small typed helpers in `Scripts/Combat/` instead
   (`CombatMath` damage/potency/flee/meters, `CombatTargeting` target resolve, `AbilityInfo` ability reads,
   `Combatant` / `ActiveEffect` stat + buff math). Change a formula there + its test in `tests/combat/`.
3. `BattleHUD` / popups emit `player_action_selected`; never call CombatManager UI APIs from random scripts.
4. Only `CombatManager` emits `combat_ended`.

Targets in CSV / resources: `SINGLE_ENEMY | SINGLE_ALLY | ALL_ENEMY | ALL_ALLY | SELF`.

### Data

- Author in CSV under `Data/` when a compiler exists; then compile to `.tres`. Commands per sheet: `_documentation/TOOLS.md`. Commit the CSV and the `.tres` together.
- Do not hand-edit huge generated `.translation` sidecars.
- Default save template (test party): `Data/default_save.tres`. Runtime saves: 5 slots, `user://saves/slot_1.tres` … `slot_5.tres`; the session uses `GameState.save_slot` (set from the main menu; an old `user://save_game.tres` is moved into slot 1). Dev-start sessions: `user://save_game_dev.tres`; always go through `GameState.get_save_path()`).

### Startup / dev start / export

- Main scene: `Scenes/Boot.tscn` → main menu. New Game → roster → `IntroVideo.tscn` → `world.tscn` (GreenGrove @ `SpawnPointNewGame`).
- **Dev start**: tick **Dev Start Override** on `world.tscn` → MapManager. Editor runs then skip the menu and load the test party on MapManager's **Default Map Scene**. Untick to play like a player. Exported builds ignore it.
- `world.tscn` opened without a session (`GameState.session_active`) redirects to the main menu.
- Export presets: `export_presets.cfg` (Android, Android Play AAB, macOS, Windows, Linux, Web → `build/`). `./build.sh` wraps Mac, Android and Web. Files read with `FileAccess` (CSV, markdown, ascii art) must be covered by the presets' include filter.

### Arcanum Shards (collectibles)

- Scene `Scenes/Objects/ArcanumShard.tscn` + `Scripts/Objects/ArcanumShard.gd`. Walk next to it: party frozen, aura + sound, message box, OK → shard vanishes and is recorded.
- Per shard: `shard_id`, `level_name`, `dialog_text`, optional `boss` (hidden until that boss is beaten, then appears where it stood).
- Tracking: `ShardLedger` (`Scripts/Progression/ShardLedger.gd`). `CATALOG` = every shard in the game (id, area, place, guardian, scene); collected ones → `GameState.collected_shards` (saved on pickup). Menus read `ShardLedger.areas()` and listen to `SignalBus.shard_collected` (see `HudShardMenu`).
- New shard = node in the level **and** a `CATALOG` row with the same `shard_id` (`tests/progression/test_shard_ledger.gd` checks both directions).

### UI / CRT

- **Fonts**: only the Pixeloid pixel fonts in `resources/Fonts/`. Titles and buttons: `PixeloidSans-Bold`. Text: `PixeloidSans` (the
  project default, so leave it unset). Monospace: `PixeloidMono`. They run wider than normal fonts; multiples of 9 px are sharpest.
- Layered `Control` modules; Scene Unique Nodes via `%Name`.
- PNG frames: `TextureRect`, Expand Mode **Ignore Size**, filter **Nearest**.
- Minimap `SubViewport` cameras stay decoupled from the FP camera.
- Battle UI entry: `Scripts/UI/BattleHUD.gd`. Exploration HUD: `Scripts/hud.gd` / NineHUD docs.

---

## Where to read before coding

| Task | Read first |
|---|---|
| What exists / where a system lives | `_documentation/SYSTEM_MAP.md` |
| First session, recipes, traps, open work | `_documentation/AGENT_HANDOFF.md` |
| Any script, compiler, generator, build or capture tool | `_documentation/TOOLS.md` |
| Door puzzles / clues | `puzzles/README.md` |
| Shader VFX for skills and spells | `vfx/README.md` |
| Pixel ground / grass shaders | `Shaders/environment/README.md` |
| Enemy models and Mixamo clips | `_documentation/MIXAMO.md` |
| Combat formulas / targeting | `Scripts/Combat/*.gd` + `tests/combat/` — not CombatManager |
| Combat flow / abilities / turn meters | `_documentation/COMBAT_README.md`, `BATTLES.md` |
| Auto Battler menu and rules | `_documentation/AUTO_BATTLER.md` |
| Skills / spells data shape | `_documentation/SKILLS_AND_SPELLS.md` |
| XP / level-up / point grants | `_documentation/LEVELING.md`, `Data/Class_Progression.csv` |
| Items / loot | `_documentation/ITEMS_AND_LOOT.md` |
| Status effects | `_documentation/SYSTEM_MAP.md` (status row) + `StatusEffectData.gd`, `Data/status_effects.csv` |
| Caves | `_documentation/CAVE_LEVELS.md` |
| Dungeons | `_documentation/DUNGEON_LEVELS.md` |
| Overworld links | `_documentation/OVERWORLD_TOPOLOGY.md` |
| Sky / day-night / clouds | `_documentation/SKY_AND_DAYLIGHT.md` |
| HUD layout | `_documentation/NINE_HUD.md`, `UI.md` |
| Mobile / touch layouts, phone preview | `_documentation/MOBILE_UI.md` (keep it updated with every mobile tweak) |
| Tile / mesh pipeline | `_documentation/TILE_PIPELINE_README.md` |
| Boss villain cutscene (Malviathan) | `_documentation/BOSS_CUTSCENE.md` |
| Enemy placement + stats per level | `_documentation/ENEMY_ROSTER.md` |
| Known bugs / backlog | `_documentation/STATUS_AUDIT.md`, `TODO.md` |

**Narrative tasks only** (dialogue, lore text, boss story beats, naming characters/places): `_documentation/BOSSES.md`, `_extra/WORLD.md`.
Do not open them for code, data-balance, level-building or UI work — they are story notes, not system contracts.

---

## Run / look / test

Use the project skill `.cursor/skills/godot-shards` and the game runner:

```bash
# Fresh clone only: build the .godot cache first, or class_name types will not resolve
godot --headless --path . --import

# Preferred look loop on the owner's Mac (from repo root)
node /Users/eris/.claude/skills/game-development/game.mjs run
node /Users/eris/.claude/skills/game-development/game.mjs logs --errors
node /Users/eris/.claude/skills/game-development/game.mjs shot
node /Users/eris/.claude/skills/game-development/game.mjs stop

# Direct Godot
godot --path . --headless --quit-after 2          # smoke
godot --path . --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit   # GUT
godot --path .                                    # play
godot --path . --editor
```

Godot binary: `/Applications/Godot.app/Contents/MacOS/Godot` (also `godot` on PATH).
Those paths exist only on the owner's Mac. Anywhere else, see "Set up" in `_documentation/AGENT_HANDOFF.md`.
GUT needs `-gdir`; without it no tests run.
Two optional MCP servers: `godot` (configured in `.cursor/mcp.json`; launch, debug output, scene node edits) and the
in-editor **Godot AI** plugin (`addons/godot_ai`, works while the editor is open). Prefer them when connected.

`SCRIPT ERROR:` lines with `res://…` map 1:1 to workspace files.

---

## Code style (GDScript)

```gdscript
# ✅
var current_hp: int = 50
@onready var camera: Camera3D = $Camera3D as Camera3D
@onready var label: Label = %CompassLabel as Label

func _get_cell() -> Vector2i:
	return current_grid_pos

# ❌ untyped, uncast, path-coupled UI from combat logic
var hp = 50
@onready var camera = $Camera3D
CombatManager.get_node("…/BattleHUD").show()
```

- Match existing naming in the file you touch (`snake_case` funcs/vars, `PascalCase` classes).
- New signals go on `SignalBus` if cross-system; keep typed args.
- Prefer `%UniqueName` for UI nodes referenced from scripts.

---

## Hot files (large — read selectively)

| File | ~LOC | Notes |
|---|---|---|
| `Scripts/Managers/CombatManager.gd` | ~2300 | Combat state + orchestration. For formulas read `Scripts/Combat/` instead |
| `Scripts/UI/BattleHUD.gd` | ~1450 | Battle presentation |
| `Scripts/player.gd` | ~920 | Movement / facing / proximity |
| `Scripts/MapManager.gd` | ~680 | Map swaps |
| `Core/GameState.gd` | ~940 | Mode + save |
| `Core/SignalBus.gd` | ~140 | Add signals here |

---

## Agent workflow checklist

1. Find the owning system in `_documentation/SYSTEM_MAP.md` and the table above; open the matching `_documentation/` page.
2. Grep `SignalBus` + the manager before adding a new coupling path.
3. Keep changes scoped; no drive-by refactors of CombatManager/BattleHUD unless asked.
4. After gameplay / UI changes: run GUT, then smoke or run + `logs --errors` (+ `shot` for visuals).
5. Update the docs in the same change: the `SYSTEM_MAP.md` row when a system is added, moved or removed; `TOOLS.md` when a script in
   `Scripts/Utilities/`, `tools/`, `vfx/tools/` or the repo root is added, renamed or removed.
6. Do not commit unless the user asks. Do not edit `.godot/` or mass-regenerate `.import` files.
