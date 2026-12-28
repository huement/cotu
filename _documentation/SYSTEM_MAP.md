# System map — what is built and where it lives

**Read this first.** It lists every gameplay system, the files that own it, and whether it is done,
partial or missing. Combat rows, shops, exploration and debug rows re-checked against `main` on **2026-12-23** (commit `6613ee8`);
the other rows date from 2026-12-11. Scripts and commands are listed separately in [TOOLS.md](TOOLS.md).

If an analysis (yours or another tool's) says a system is missing, check this page and `grep` the
named files before believing it. Older notes and AI summaries often cite files that no longer exist.

## Files that do NOT exist (stale references)

| Name you may see | Reality |
|---|---|
| `world_turn_orchestrator.gd` | Removed Aug 2026. Combat turns are run by `CombatManager` (autoload). |
| `combat_overlay.gd` | Does not exist. Battle UI is `Scripts/UI/BattleHUD.gd` + `BattleActionBar.gd`. |
| `models/` folder, `models/ItemData`, `models/Inventory` | No such folder. See *Items & inventory* below. |
| A single player `CharacterStats` entity in combat | Combat builds one `Combatant` per party cat (`CombatManager._build_player_combatant`). |
| `Party.shared_pouch` | Not a field. The shared party bag is `GameState.inventory`. |
| `player.gd` `damage_random_front_row_member` / `..._back_row_member` | Not in the code. Party damage outside combat: `GameState.apply_party_damage()`. |
| `_documentation/STATUS.md`, `_documentation/FIX.md` | Do not exist. Use `STATUS_AUDIT.md` and `TODO.md`. |

## Status legend

- **Done**: works in game, wired end to end.
- **Partial**: works, with a gap listed in the row.
- **Missing**: not built.

## Systems

### Party & characters

| System | Status | Key files |
|---|---|---|
| 6-slot party, front row 0–2 / back row 3–5 | Done | `resources/Party.gd` (`DungeonParty`, formation only) |
| Character (stats, HP, energy, level, XP, gear, known abilities) | Done | `resources/CatCharacter.gd`, `resources/CatStats.gd`, `resources/character_stats.gd` |
| Breeds (races) and professions (classes) | Done | `resources/CatBreed.gd`, `resources/ProfessionData.gd`, `Data/Character_Races.csv`, `Data/Character_Classes.csv` (`ClassCompiler`; `RaceCompiler` is broken, see `TOOLS.md`) |
| Character creation + roster pool | Done | `Scripts/Progression/CharacterCreation.gd`, `CharacterRoster.gd`, `Scripts/UI/CharacterCreator/`, `Scripts/Utilities/RosterSaveSystem.gd` (`user://character_pool/`) |

### Combat (ATB)

Docs: `COMBAT_README.md`, `BATTLE_SYSTEM.md`, `BATTLES.md`.

| System | Status | Key files |
|---|---|---|
| Whole party fights, one turn per cat | Done | `Scripts/Managers/CombatManager.gd` (`_build_player_combatant` per slot) |
| Speed-based turn meters (initiative) | Done | `CombatManager._tick_turn_meters`, `CombatMath.next_meter` |
| Actions: attack, guard, run, skill, spell, item, throw | Done | `CombatManager` (`_execute_physical_attack`, `execute_guard_action`, `execute_run_action`, `_execute_ability`, `_execute_item_use_in_combat`, `_throw_item`) |
| Damage / flee / meter formulas | Done | `Scripts/Combat/CombatMath.gd` (tests: `tests/combat/`) |
| Targeting (single / all / self / ally) | Done | `Scripts/Combat/CombatTargeting.gd` |
| Rows in combat | Done | Enemies attack the front row 75% of the time when both rows have living cats, and always go for a taunting cat (`CombatTargeting.pick_opponent`). Damage depends on weapon reach S / M / L (`CombatMath.reach_row_multiplier`): short melee takes ×0.5 from or into the back row, medium only back to back, long never. When the front row falls, the back row steps up (`CombatManager._advance_party_back_row_if_needed`, `_advance_enemy_back_row_if_needed`). Back-row enemies show `[BACK]` on their target button. Party rows are changed on the character sheet. |
| Equipment in combat | Done | Equipped stats summed into the combatant; item effects RESIST / PIERCE / BURN. 2nd Strike (`sk_second_strike`): off-hand hit when dual-wielding, 75% follow-up with a 2H weapon (`CombatManager._execute_second_strike`). |
| First-person weapon swings / shield | Done | `Scripts/3D/weapon_animatior.gd` + `Scenes/3D/weapon_animatior.tscn`: one swing per hit (repeated clip restarts), clip per `ItemData.swing_anim` (knives/daggers default `knife_swing`, spears `lance_swing`, Bloody Ax `ax_swing`), missing clips fall back to `sword_swing`. Shield raise on Defend / guarded hits with a shield (`SignalBus.shield_raise_requested`). |
| Enemy spells / AI | Done | `CombatManager._run_enemy_turn`, `_choose_enemy_spell`; `Scripts/Enemies/` |
| Battle UI | Done | `Scripts/UI/BattleHUD.gd`, `BattleActionBar.gd`, `battle_ability_popup.gd`, `battle_victory_popup.gd` |
| Auto Battler | Done | Per-character rules menu (world HUD, battle HUD, character sheet, `B`). Rules in `Scripts/Combat/AutoBattle.gd`, menu in `Scripts/UI/Menus/AutoBattler/`, settings in `GameState` / each save slot. See `AUTO_BATTLER.md`. |

### Magic, skills & status effects

Docs: `SKILLS_AND_SPELLS.md`, `vfx/README.md`.

| System | Status | Key files |
|---|---|---|
| Spell data (22 spells, energy cost, element, target, status) | Done | `Data/Spells.csv` → `SpellCompiler` → `Data/Spells/*.tres` (`Scripts/Resources/SpellData.gd`) |
| Skill data | Done | `Data/Skills.csv` → `SkillCompiler` → `Data/Skills/` (`SkillData.gd`) |
| Known spells per cat | Done | `CatCharacter.known_spells` / `known_skills`, `Scripts/Progression/AbilityLibrary.gd`, `AbilityRules.gd` |
| Cast spells in combat | Done | `CombatManager._execute_ability` (costs energy) |
| Cast spells outside combat | Done | `Scripts/UI/SkillsSpellsPanel.gd` (`field_use_blocker`: field-usable abilities only) |
| Learn spells (spell books, skill crystals, level-up points) | Done | `Scripts/UI/AbilityLearnScreen.gd`, `Inventory._learn_from_item` |
| Spell / skill VFX | Done | `vfx/` (`VFXManager`, `vfx/sequences/*.tres`) |
| Status effects: poison, stun, freeze, silence, burn, shields, regen, stat up/down | Done | `Data/status_effects.csv` → `StatusEffectCompiler` → `Data/StatusEffects/`; `Scripts/Resources/StatusEffectData.gd`, `Scripts/Combat/ActiveEffect.gd`, `CombatManager._apply_status`, `Scripts/UI/status_effect_badge.gd` |
| Element resistances / weaknesses | Done | `Combatant.element_resists`, `CombatMath` (physical + spell damage) |
| Sleep, hypnosis | Missing | Not in `status_effects.csv`. Breed descriptions mention them as text only. |
| Breed resistances (disease, radiation, poison, magic) | **Partial** | `CatBreed.disease_resistance` / `radiation_resistance` exist but nothing reads them. Race resistances in `Character_Races.csv` are description text, not columns. |

### Progression

Doc: `LEVELING.md`.

| System | Status | Key files |
|---|---|---|
| XP tracking | Done | `CatCharacter.current_xp` / `max_xp`, `add_xp()`; `SignalBus.character_xp_changed` |
| XP from battles | Done | `CombatManager._collect_victory_rewards` → `GameState._award_victory_xp` (split across living cats) |
| XP from world objects / puzzles | Done | `xp_reward` on `Masoleum.gd`, `HornedSkull.gd`, `CryptHole.gd`, lore rows |
| Level up (per-class XP curve, HP, stat/skill/spell points, dice rolls) | Done | `Data/Class_Progression.csv`, `Scripts/Progression/ClassProgression.gd`, `LevelUpDice.gd`, `CatCharacter._on_level_up` / `apply_level_up_allocation`, `Scripts/Managers/LevelManager.gd`, `Scripts/UI/LevelUpMenu.gd` |
| Arcanum Shards (collectibles) | Done | `Scripts/Progression/ShardLedger.gd`, `Scripts/Objects/ArcanumShard.gd` |

### Items, inventory & equipment

Doc: `ITEMS_AND_LOOT.md`.

| System | Status | Key files |
|---|---|---|
| Item data (~250 items) | Done | `Scripts/Resources/item_data.gd` (`ItemData`), `Data/basic_items.csv` → `ItemCompiler` → `Data/Items/` |
| Shared party inventory, stackable consumables | Done | `Scripts/Resources/inventory.gd` (`Inventory`), lives at `GameState.inventory`; `ItemStack.gd`. Stacks hold 99 (`Inventory.MAX_STACK`), more starts another stack. Shown by `CharacterInventoryGrid` (sheet, items popup, battle items) made of `Scripts/UI/inventory_slot.gd` squares |
| Equipment slots (head, body, arms, legs, feet, two hands, two accessories) | Done | `CatCharacter.equipment`, `equip_item` / `unequip_item`, profession weapon rules in `ProfessionData` |
| Inventory / equipment UI | Done | `Scripts/UI/items_inventory_popup.gd`, `character_inventory_grid.gd`, `character_loadout_panel.gd`, `character_sheet_menu.gd`. The character sheet pauses the world while open, and it (plus overworld popups, game/shard menus, shop) closes itself on `combat_started`; `GameState` unpauses if a battle ever starts paused. Tests: `tests/ui/test_menu_battle_safety.gd` |
| Ask Nine codex | Done | Exploration HUD `%NineMenuButton`. `Scripts/UI/Menus/hud_nine_menu.gd`, `nine_codex.gd`. Spells, skills, and status come from the compiled sheets (`Data/Spells.csv`, `Data/Skills.csv`, `Data/status_effects.csv`). The seven stats match the character sheet. Bestiary is not in yet. Tests: `tests/ui/test_nine_codex.gd` |
| Two-handed weapons blocking the off hand | Done | `CatCharacter.get_conflicting_slots` / `equip_item`: a `BOTH_HANDS` weapon clears and blocks `LEFT_HAND`. |
| Choosing a hand / accessory slot on equip | Done | `CatCharacter.get_equip_slot_options`: a one-handed weapon or accessory fills the free slot it fits; when all are full the item actions popup (`universal_popup.gd`) shows one button per slot to replace. Shields and ammo stay in the left hand. (tests: `tests/progression/test_equip_slot_choice.gd`) |
| Boss trophy weapon (Bloody Ax) | Done | `CombatManager._grant_boss_rewards` drops `WeapBloodyAx.tres` after a boss until the party owns one. |

### Economy, loot & shops

| System | Status | Key files |
|---|---|---|
| Gold | Done | `GameState.party_gold`, `add_gold()` / `spend_gold()`, `SignalBus.party_gold_changed`, HUD gold label (`Scripts/hud.gd`) |
| Gold + XP from battles | Done | `EnemyData.gold_value`, `CombatManager._collect_victory_rewards` |
| Enemy loot drops | Done | `EnemyData.loot_table` (`Scripts/Resources/loot_table.gd`, `loot_item.gd`), `Data/Loot.csv` → `LootCompiler`; `CombatManager._resolve_enemy_loot` / `_generate_fallback_loot` |
| Boss rewards (spell books, skill crystals) | Done | `CombatManager._grant_boss_rewards`, `GameState.register_boss_rewards` |
| Treasure chests (locks and traps included) | Done | `Scripts/Environment/DungeonChest.gd`, `HypeChest.gd`, `Scripts/UI/LootPopup.gd`; chest gold also from lore rows (`LoreManager`) |
| Shop | **Partial** | `Scripts/UI/ShopMenu.gd` works (buy/sell, saves). Two vendor types: the field `Quartermaster` (`Scripts/Environment/Quartermaster.gd`, in `Scenes/FeroShaw.tscn`) and `VendingMachine` (`Scripts/Environment/VendingMachine.gd`, own stock and prices). The only map with a vending machine is `Scenes/SylvianRuins.tscn`, which no other map links to yet. |

### Save / load

| System | Status | Key files |
|---|---|---|
| Full run save (5 slots) | Done | `Core/GameState.gd` (`save_game`, `load_game`, `get_save_path`), `Scripts/Resources/SaveGame.gd` |
| What is saved | — | Party (each cat with HP, energy, XP, gear, abilities), shared inventory, gold, map + tile + facing, world object states (chests, puzzles, bosses…), clock, play time, kills, shards |
| Autosave | Done | After every battle (not a wipe), every map travel, shop trades, level-ups |
| Roster pool (characters between runs) | Done | `Scripts/Utilities/RosterSaveSystem.gd` → `user://character_pool/` (separate from run saves) |

### World & exploration

| System | Status | Key files / doc |
|---|---|---|
| Grid movement, party controller | Done | `Scripts/player.gd`, `Scripts/Components/` |
| Map swaps | Done | `Scripts/MapManager.gd`, `Scripts/Environment/MapTransition.gd`, `OVERWORLD_TOPOLOGY.md` |
| Caves / dungeons | Done | `Scripts/Utilities/CaveGenerator.gd`, `Scripts/Dungeon/`, `CAVE_LEVELS.md`, `DUNGEON_LEVELS.md` |
| World enemies, ambushes, bosses | Done | `Scripts/Enemies/`, `ENEMY_ROSTER.md` |
| Automap, full map, fog of war | Done | `Scripts/UI/AutomapOverlay.gd`, `Scripts/Progression/MapExplorationLedger.gd` |
| Secret walls | Done | `Scripts/Environment/SecretWall.gd` |
| Lasting status effects after battle | Done | `CatCharacter.persistent_statuses`, `GameState.tick_persistent_statuses_on_step` |
| Debug menu (backtick, debug builds) | Done | `Scripts/Testing/DebugMenu.gd` |
| Resting, campfires | Done | `GameState.can_party_rest` / `_process_party_rest`, `CatCharacter.rest` |
| Day/night, weather, sky | Done | `SKY_AND_DAYLIGHT.md`, `WEATHER.md` |
| New forest map generator | Done | `Scripts/Utilities/GenerateForestLevel.gd` (EditorScript; mixes VeroWood / FeroShaw / BrokenBoneMarsh features, eye height, fog profile, per-map rain amount) |
| Door puzzles + clues | Done | `puzzles/`, `world/clues/` |
| Lore | Done | `Scripts/Singletons/LoreManager.gd`, `Data/Lore/` |

## Genuinely missing or partial (short list)

1. Sleep and hypnosis statuses; breed resistances wired into combat.
2. A town the player can reach, with real vendors (today: the FeroShaw Quartermaster only).
3. Bestiary tab in the Ask Nine codex.
4. Dungeon floor hazards: trap plates, keyed doors, spinners, teleporters (`TODO_FIXES.md`, section 2).

Keep this page current: when you add, move or remove a system, update its row and the date at the top.
