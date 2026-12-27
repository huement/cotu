# TODO & Fixes — Blobber Feature Audit

Master checklist comparing **Shards** against standard blobber (*Wizardry*, *Etrian Odyssey*, *Legend of Grimrock*, *Might & Magic*) systems, excluding towns/NPCs. Check items off as they are implemented and verified.

---

## 1. Half-Wired Systems Already in the Codebase

- [x] **Ability Ranks (`ability_ranks`) scaling in combat & field:** Read `CatCharacter.get_ability_rank()` in `CombatMath.ability_power()` (and field heals) so spending Skill/Spell Points on ranks increases potency.
- [x] **Wire unimplemented non-combat skills (`Data/skills.csv`):**
  - [x] `sk_lockpicking` (`LOCKPICK`) — bypass/unlock locked chests or doors.
  - [x] `sk_stealth_search` (`STEALTH_SEARCH`) — activate silent scan / suppress enemy aggro & random encounters briefly + reveal nearby secrets/interactables.
  - [x] `sk_craft_throwable` (`CRAFT_THROWABLE`) — craft Throwing Knives / Kunai from inventory/energy.
  - [x] `sk_alchemy` (`CRAFT_POTION`) — brew Catnip / Health potions using energy.
  - [x] `sk_enchant_gear` (`ENCHANT_EQUIPMENT`) — permanently boost an equipped weapon or armor piece's stats.
- [x] **Fix 4 mismatched spells in `Data/Spells.csv`:**
  - [x] `sp_smoke_screen` — grant party Evasion Up status (`eff_evasion_up_3`) instead of flat defense.
  - [x] `sp_feedback_glitch` — drain target Energy/MP and apply `SILENCE` (`eff_silence_2`).
  - [x] `sp_neural_distortion` — apply `ACCURACY_DOWN` (`eff_accuracy_down_3`) to all enemies.
  - [x] `sp_stimulant_mist` — restore both HP and Energy/MP to the target ally.
- [x] **Cleanse, Dispel, and status-curing consumables:**
  - [x] Add `Antidote`, `Burn Salve`, `Thaw Ampoule`, `Vocal Salve`, and `Panacea` consumables to `Data/basic_items.csv` & `ShopMenu`.
  - [x] Add `Cleanse` (`sp_cleanse`) and `Dispel` (`sp_dispel`) spells to `Data/Spells.csv`.
  - [x] Wire `cleanse_effects()` / `dispel_positive_effects()` on `Combatant`, `CombatManager`, and `Inventory`.
- [x] **Main-hand & enemy critical hits:** Roll crits on standard physical attacks in `CombatManager._execute_physical_attack()` matching the `CRT%` formula shown in `CharacterStatsPanel`.
- [x] **Clean up dead display fields (`Durability` & `Karma`):** Hide `DUR: 100/100` on undamaged gear in `CharacterLoadoutPanel` and repurpose hardcoded `KAR: 10` in `CharacterStatsPanel` to display live `EVA:`.

---

## 2. Classic Blobber Dungeon & Exploration Mechanics

- [x] **Fog-of-War Automap & Full Map View:** Visited-tile tracking (`MapExplorationLedger`), instant-turning minimap compass arrow, fog-of-war + auto-locked door/entrance markers (`AutomapOverlay` — stairs, caves, dungeons, gates, passages, revealed secrets; chests excluded), and toggleable full-floor map (`M` / click minimap).
- [x] **Locked & Trapped Chests:** Lock & trap system on `DungeonChest` (`POISON`, `ALARM`, `DART`) with disarm/lockpick popup (`LOCKED_CHEST`), DEX + `sk_lockpicking` scaling, and Force Open fallback.
- [x] **Secret Doors & Illusory Walls:** `SecretWall` (`DUNGEON_GATE` solid wall → dungeon gate; `CAVE_OPENING` solid wall → open passage), `SEARCH` random `-1 Energy` party cost, `sk_stealth_search` reveal, and test placements in `FeroShawDungeon` and `WindmillCave1`.
- [ ] **Dungeon Hazards & Tile Gimmicks:** Floor traps (spike/poison/alarm plates), one-way doors / unlockable shortcuts, keyed doors (`ItemType.QUEST` keys in `DungeonGenerator`), spinners, teleporters, dark zones, and pits/chutes.
- [x] **Persistent Post-Battle Status Ailments:** Poison, HP Burn, and Silence persist post-battle on `CatCharacter.persistent_statuses`, Poison ticks every 3 steps down to 1 HP, curable via Antidote/Salves/Panacea/`Cleanse`/Rest, shown on `CharacterSheetMenu`, and Slimes (`en_slime_drone`, `en_slime_lord`, `en_blob`) + `en_marsh_crab` apply Poison on hit.

---

## 3. Combat Depth & Tactical Mechanics

- [x] **Physical Skill Stat & Weapon Scaling:** Physical `DAMAGE` skills in `CombatMath.ability_power()` now scale with `STR` + weapon ATK (`get_effective_attack`) for melee skills and `DEX` + weapon ATK for ranged skills.
- [x] **Weapon Reach (S / M / L):** Added `reach` (`"S" | "M" | "L"`) to `ItemData`, `Data/basic_items.csv`, and `ItemCompiler.gd` (`BuildItems.gd` runner), plus `CombatMath.reach_row_multiplier()` so Lances/Staves (`M`) hit full damage from back→front & front→back and Ranged/Foci (`L`) hit full damage from any row.
- [x] **Enemy Front/Back Rows & Formation Tactics:** Enemy formation slots 4–5 start in the back row (auto-advancing when frontliners fall), added `sk_taunt` (`TAUNT`) and `sk_parry` (`PARRY` with melee riposte) to `Data/Skills.csv`, and added a mid-battle `ROW` swap action in `BattleHUD` / `CombatManager`.
- [x] **Enemy Status Immunities & Multi-Element Resists:** Added CSV-friendly pipe-separated `resist_elements` and `immune_statuses` columns to `Data/Enemies.csv`, `EnemyData`, and `EnemyCompiler.gd` (`BuildEnemies.gd` runner); bosses are immune to Stun/Freeze (plus Poison/Burn where appropriate) to stop stun-locking.
- [x] **Enemy Intent / Charge Telegraphs & Model Shaders:** Bosses & heavy elites telegraph charged attacks a turn ahead, and `Shaders/enemy_combat_fx.gdshader` + `EnemyHitReaction.gd` render shader-driven impact flashes (Mode 0), pulsing red charge glows (Mode 1), and black-and-white death strobes (Mode 2) on 3D enemy models.

---

## 4. Blobber QoL & Feedback

- [ ] **Equipment Stat Comparison Diff:** Side-by-side green/red stat deltas (`ATK`, `DEF`, `SPD`, `EVA`) when inspecting equippable items in `universal_popup.gd`.
- [ ] **Scrollable Battle Log & Turn-Order Strip:** Persistent scrollable combat log in `BattleHUD` plus a compact ATB turn-order preview.
- [x] **Repeat Last Turn:** Battle HUD `AUTO` button remembers and re-executes each party member's previous turn action (Attack, Defend, Spell, Skill, Item) with safe fallbacks when targets fall or MP/items run out. *(Replaced 2026-12-27 by the Auto Battler menu, see `AUTO_BATTLER.md`.)*
- [ ] **Inventory Sorting / Category Tabs & Quick Field Heal:** Filter/sort tabs (Weapons, Armor, Consumables, Quest/Loot) and an out-of-combat "Heal Party" shortcut.
- [ ] **Bestiary / Monster Compendium:** Ledger tracking defeated enemies and revealing HP, weaknesses, and loot drops.
- [ ] ~~**Unified Party Formation Screen:** 6-slot quick-swap formation & row toggle view~~.
