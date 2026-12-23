# Agent handoff

For any AI agent (or person) picking this project up cold. `AGENTS.md` has the rules and architecture. This page has the practical side:
how to get running, how to do common jobs, what has bitten people before, and what is still open.

Written **2026-12-23**, against `main` at `6613ee8`. If the code disagrees with this page, trust the code and fix the page.

## Reading order

1. [`../AGENTS.md`](../AGENTS.md): rules, architecture, where to look.
2. This page.
3. [`SYSTEM_MAP.md`](SYSTEM_MAP.md): what is built and where. **Check it before saying something is missing.** Other AIs have repeatedly reported
   gold, XP, spells, shops and saves as missing when all of them work.
4. [`TOOLS.md`](TOOLS.md): every script and command.
5. The one system page for your task, from [`INDEX.md`](INDEX.md).

## The project in one minute

*Shards of Arcanum* is a first-person, grid-based party RPG in the Wizardry style, with space cats. Six cats, speed-based turn battles, retro CRT look.
Godot 4.7, GDScript, GL Compatibility renderer, shipping to web (itch.io), Android and desktop.

The full loop works: main menu, party creation, intro, seven overworld maps, caves, dungeons with bosses, battles, loot, leveling, shops, saves.
Work now is mostly content, polish and bug fixing, not missing foundations.

## Set up

**On the owner's Mac** (`/Users/eris/Developer/_Godot/shards`) everything is installed. Use the run loop in `AGENTS.md`.

**Anywhere else** (Linux, cloud container):

```bash
# 1. Godot 4.7.1, from the official GitHub releases
mkdir -p ~/godot && cd ~/godot
curl -LO https://github.com/godotengine/godot/releases/download/4.7.1-stable/Godot_v4.7.1-stable_linux.x86_64.zip
unzip Godot_v4.7.1-stable_linux.x86_64.zip
sudo ln -sf "$PWD/Godot_v4.7.1-stable_linux.x86_64" /usr/local/bin/godot

# 2. From the repo root: build the cache (about 30 seconds), then test
godot --headless --path . --import
godot --path . --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
```

Expect all tests to pass (357 on 2026-12-23). If they do not on a clean checkout, find out why before changing anything.
Check `git status` after importing and do not commit files that only the import touched.

To see a map or effect without a display, use the capture tools in [`TOOLS.md`](TOOLS.md#vfx-and-shader-tools).

## Recipes

**Change an item, skill, spell, enemy or status effect**
1. Edit the CSV in `Data/`, never only the `.tres`.
2. Compile it ([which command](TOOLS.md#which-tool-do-i-need)).
3. Read the diff. Commit the CSV and `.tres` together.

**Change a combat formula**
1. Edit the helper in `Scripts/Combat/`, not `CombatManager`.
2. Update its test in `tests/combat/`, and `COMBAT_README.md` if the rule changed.

**Add a skill or spell effect**
1. Make or reuse a template in `vfx/sequences/` (guide: `vfx/README.md`).
2. Put its id in the `shader` column of the CSV and compile.

**Add an enemy**
1. Put the model and clips in `resources/Enemies/<slug>/` and run `BuildEnemyModels.gd` (`MIXAMO.md`).
2. Add the row to `Data/Enemies.csv` and run `BuildEnemies.gd`.
3. Try it in the Battle Test Arena (debug menu), then place it and update `ENEMY_ROSTER.md`.

**Add a map**
1. Generate a new one ([level generators](TOOLS.md#level-generators)) or copy a scene.
2. Link it both ways with `MapTransition` or a gate and named arrival markers (`OVERWORLD_TOPOLOGY.md`).
3. Add it to `DebugMenu.gd`.
4. Any Arcanum Shard needs a `ShardLedger.CATALOG` row with the same `shard_id`. A test checks both directions.

**Add a locked door or clue**
1. Instance a scene from `puzzles/scenes/`, set `unlocks` to a node that has `unlock()` (`puzzles/README.md`).
2. Clues live in `world/clues/` and find puzzles through the `door_lock_puzzles` group.

**Add a menu that opens over the world**
1. Pause with `get_tree().paused`, restore the old value on close, and use `PROCESS_MODE_ALWAYS`.
2. Close it on `SignalBus.combat_started`. A battle must never trap the player in a menu.
3. Test it like `tests/ui/test_menu_battle_safety.gd`.

## Traps

**Scenes and files**
- Level generators overwrite hand-edited maps. See the table in [`TOOLS.md`](TOOLS.md#level-generators).
- The owner's Mac ignores case in file names; exported builds do not. Match existing folders exactly (`Shaders/`, not `shaders/`).
- Big floor GridMaps live in their own compressed `.scn` files so levels stay small. Paint tiles in the `.scn`, not through the level that instances it.
- `Data/Items/Equipment/` has older hand-made items (such as `Lute.tres`) beside the compiled ones, sometimes with the same `item_id` and fewer fields.
  The compiled file is the real one.
- In `.tscn` text, packed arrays have no inner brackets: `PackedFloat32Array(1.0, 2.0)`.
- Move `.uid` files together with their scripts.

**Code**
- Scripts run with `-s` that name game classes such as `CatCharacter` can fail, because autoloads do not exist yet when they compile. Keep the runner tiny and
  let it call a compiler script, like `BuildSkills.gd` does. To test live game behaviour, use a scene.
- "Could not find type X" right after a pull usually means a stale class cache. Run `--import`, or Project → Reload Current Project.
- A map's camera height is the `eye_height` metadata on its **root node**.
- Map environments do not turn on glow. Glowing things use additive shaders plus a light.

**Tests**
- Do not emit `combat_started` or `combat_ended` on the real `SignalBus`; `CombatManager` will start a fight or pay out gold. Call the handler directly.
- For key presses use `get_viewport().push_input()`. `Input.parse_input_event` was unreliable.
- Headless Godot cannot read back MultiMesh data. Test the placement function instead.

## Open work

Lists the owner keeps. Confirm an item is still open before starting; some may already be fixed.

| List | Holds |
|---|---|
| [`fixes_needed.txt`](fixes_needed.txt) | The owner's own bug and wish list |
| [`TODO_FIXES.md`](TODO_FIXES.md) | Feature checklist. Unticked: dungeon hazards, item stat comparison, battle log and turn order, inventory sorting, bestiary |
| [`TODO.md`](TODO.md) | Animation wishes |
| [`STATUS_AUDIT.md`](STATUS_AUDIT.md) | November audit. Priority 3 polish is the useful part |
| [`SYSTEM_MAP.md`](SYSTEM_MAP.md#genuinely-missing-or-partial-short-list) | Systems that are missing or partial |
| [`TOOLS.md`](TOOLS.md#known-problems) | Broken tools: the race compiler and the starter party script |

## Working with the owner

- Derek plays and edits in the Godot editor, often with uncommitted scene and asset work. Pull before starting and keep scene edits small to avoid conflicts.
- Default to a branch and a pull request. Push straight to `main` only when he says so for that change.
- He decides look and feel. For visual work, show a screenshot.
- Report what you ran and what you did not. "Tests pass, not played yet" is a good report.

## Before you finish

- [ ] Full test run passes.
- [ ] You ran the game, or a capture tool, for anything visible.
- [ ] `git diff` holds only your change: no import churn, no accidental regenerated scenes.
- [ ] `SYSTEM_MAP.md` updated if a system changed; `TOOLS.md` if a script changed; this page if you hit a new trap.
