# Character Creation & Roster

Players can create a party of up to six. **Help → Load Starter Party** copies missing starter IDs into the roster. It preserves existing characters, even when a template changes. **Quick Start** in debug builds and Dev Start use fresh copies directly, with the extra test loadout. Both paths read `Data/StarterParty/`. The default save also references those six resources and supplies starting inventory and gold.

Each starter uses an Optimum pairing. A single birth roll was saved per character through `CharacterCreation.build_character`. Loading never rerolls it.

| Row | Name | Race | Class | Birth roll | Starting focus |
|---|---|---|---|---:|---|
| Front | Nyx | Bengal | Spartan | 6 | STR 18 |
| Front | Socks | Savannah | Spartan | 4 | STR 16 |
| Front | Tigris | Bobtail | Shade | 4 | DEX 16 |
| Back | Talon | Persian | Soulwright | 5 | PIE 17 |
| Back | Sable | Siamese | Archanist | 1 | INT 13 |
| Back | Pixel | Abyssinian | Maester | 3 | INT 15 |

## Flow
```
Main Menu
 ├─ NEW GAME ──► (replace save? ) ──► RosterScreen [START]
 │                                     ├─ + NEW CHARACTER ─► CharacterCreator (2 steps + birth die) ─► roster
 │                                     ├─ ADD TO PARTY / TO BACK ROW / slot buttons (front 0-2, back 3-5)
 │                                     ├─ START GAME ─► SessionFlow.start_new_game_with_roster()
 │                                     └─ QUICK START (TEST PARTY)  [debug builds only]
 └─ PARTY BUILDER ─► RosterScreen [MANAGE]  (create / edit / delete, no party)
```
START GAME: deletes the old save, builds the party from **copies** of the roster characters, keeps the
test save's supplies (potions, gold), **locks** the roster characters, and starts on GreenGrove at
`SpawnPointNewGame` (`GameState.NEW_GAME_MAP` / `NEW_GAME_MARKER`).

## The creator (`Scripts/UI/CharacterCreator/CharacterCreator.gd`)
| Step | What happens |
|---|---|
| 1 Race & Class | Race list (left) · fur image ⬢ class portrait · class list (right, easiest → hardest, with difficulty). Compare race and START columns. 96 of 154 pairs are selectable. Locked classes stay visible. Switching races retains the highlighted class but disables Confirm if it becomes locked. The highlighted stat uses class training. **? INFO** opens race / class details. |
| 2 Abilities & Name | Starting spells / class skills (race skills free), name (or **RANDOM**), summary. **CREATE** (or **SAVE CHANGES** when editing a rolled character). |
| Birth roll (on CREATE) | One irrevocable 1d6 (`DiceRollPopup`). No re-roll. Face value goes to the class **primary** stat (capped at 18). **5** also banks +1 skill/spell; **6** banks +2 — spent on the first level-up via existing `unspent_*_points`. Editing keeps stored `creation_dice` / allocation unless race/class changes. |

## Rules (`Scripts/Progression/CharacterCreation.gd`, tested)
- Six stats come from the race. The focus stat starts at 12 for Optimum, 11 for Try Hard, or 10 for Standard. Each `CharacterCreation.TRAINING` row lists the focus and three eligible groups. Unlisted races are locked. This supersedes the open-selection and Stretch rules in the earlier proposal. Existing parties still load. Legacy profession minimums do not gate selection or saving.
- Try Hard adds two focus points on reaching level 11, once. The new creation flag keeps historical roster and save stats intact. Signed allocation deltas represent the difference from race base, so a negative value is valid.
- Birth die: 1–4 → `+face` primary; 5 → +5 primary +1 ability; 6 → +6 primary +2 ability. Ability split uses `LevelUpDice.split_ability_points`.
- Spell picks = `min(AbilityRules.STARTER_SPELLS, learnable spells at level 1)`; skill picks = `min(AbilityRules.STARTER_CLASS_SKILLS, class skills the race doesn't already get)`.
- `build_character(draft)` makes a level-1 character with `abilities_initialized = true`, full HP/MP, stores `creation_dice` / `creation_allocation`, and may leave `unspent_skill_points` / `unspent_spell_points` for level-up.

## Art
- Race image: `Data/Furs/<race lower-case>.png` (pixel art, nearest filter).
- Class image: `Data/Portraits/<ClassName>.png` (e.g. `Warden.png`). Missing ones show the Arcanum crest
  (`ui/LOGOS/arcanum_crest_100.png`). Characters made before a portrait existed pick it up automatically
  the next time the roster loads them.
- Header logo: `ui/LOGOS/arcanum_logo_40.png`. Colours / buttons: `CreationUI.gd`.

## Roster storage (`Scripts/Progression/CharacterRoster.gd`)
- One file per character: `user://character_pool/<roster_id>.tres` (outside the save game, so it survives New Game).
- `roster_locked` is set when a character is taken into a game: no edit, no delete (it can still join new parties).
- The game always plays with copies (`build_party`), so the roster keeps the level-1 character.
- `RosterSaveSystem` (old API) now forwards to `CharacterRoster`.

## Tests
`tests/progression/test_character_creation.gd` — races/classes load, primary/reachability, 1d6 birth outcomes,
ability picks, build + ability bank on 5/6, validation, roster save/list/lock/remove/party.

## Starter kit (`Scripts/Progression/StarterKit.gd`)
When the game starts, every created character gets their class's **regular** gear from `Data/basic_items.csv`
(`armor_<class>_regular_*` + `weap_<class>_regular_*`, compiled to `Data/Items/Equipment/` by ItemCompiler):
5 armour pieces + weapon(s), each in its slot (two-handed weapons go in RIGHT_HAND). Items that don't fit a
free slot go in the party pack: the Warden's backup Iron Dagger, the Ghostblade's Steel Shuriken (slot NONE)
and backup dagger. Voidhand begins unarmed with knuckles in the pack. Change a class's kit by editing its `_regular_` rows and re-running ItemCompiler.
`basic_items.csv` is imported as *Keep File* so the game can read it in exported builds too.

Each class starts with a free signature even if there is no extra class skill to pick. See [leveling](LEVELING.md).
