# Leveling system

How XP, level-ups, and point grants work in Shards. Source of truth for the curve and per-class numbers: **`Data/Class_Progression.csv`** (read at runtime by `Scripts/Progression/ClassProgression.gd` — edit the sheet and run; no compile step). Character application lives on `CatCharacter` (`resources/CatCharacter.gd`).

---

## Pipeline (exploration → level)

1. Combat victory → `CombatManager._collect_victory_rewards()` sums each dead enemy's `xp_value` (from enemy data / `Data/Enemies.csv`) into `total_xp`.
2. `GameState._award_victory_xp` splits that pool evenly across **living** party members: `xp_per_member = total_xp / living_count`.
3. Each living cat calls `CatCharacter.add_xp(xp_per_member)`.
4. While `current_xp >= max_xp` and under `Max Level`, the character levels: leftover XP carries over, then `_on_level_up()` runs.

Exploration pickups (skulls, masks, etc.) can also call `GameState.add_xp` / character XP helpers; battle XP is the main path.

---

## XP needed per level

For a class row at current level `L` (the level you are leaving):

```
Level L → L+1 = floor( Base XP × L ^ XP Growth ) × early factor
early factor  = 0.455 (to level 2), 0.65 (to level 3), 0.75 (to level 4), 1 after that
```

- `L` is clamped to at least `1`.
- `Base XP` and `XP Growth` come from that class's row in `Class_Progression.csv`.
- All classes share exponent 1.40. Level 1 to 3 saves made under an older, higher requirement keep all earned XP. Meeting the new threshold grants the level on load with overflow carried forward. Other curve changes scale partial XP proportionally, rounded down. Earned levels and past stat allocations stay intact.

Implemented as `ClassProgression.xp_to_next_level(row, level)`. `CatCharacter.get_required_xp_for_level(level)` wraps that with the character's profession row.

### Current tiers

| Tier | Classes | Base XP | Level 2 XP | Level 3 XP | Level 4 XP | Total to level 10 | Total to level 20 |
|---|---|---:|---:|---:|---:|---:|---:|
| Easy | Spartan, Shade | 360 | 164 | 618 | 1,256 | 32,299 | 186,106 |
| Normal | Soulwright, Archanist | 396 | 180 | 679 | 1,382 | 35,529 | 204,718 |
| Tricky | Warden, Echo, Maester, Psynic | 432 | 197 | 741 | 1,508 | 38,759 | 223,329 |
| Hard | Amazon, Wizard, Crusader | 486 | 221 | 833 | 1,697 | 43,605 | 251,247 |
| Expert | Ronin, Voidhand, Ghostblade | 540 | 246 | 926 | 1,885 | 48,449 | 279,161 |

Unknown / missing class names fall back to `ClassProgression.DEFAULTS` (Base XP **450**, Growth **1.5**).

### Tuning

- Want slower early levels → raise **Base XP** (affects every step).
- Want slower late levels relative to early → raise **XP Growth**.
- Tune only the first levels with `ClassProgression.EARLY_LEVEL_FACTORS`. Six living party members each receive 6 XP per Grove Slime and 8 per Grove Savage. The five standard Power Cell fights yield 52 or 60 XP per member.

---

## What happens on level-up

`CatCharacter._on_level_up()` (in order):

1. Apply the level 11 Try Hard bonus if eligible, then automatic class stats.
2. Open any newly available spellbook and grant starters before counting known abilities.
3. Bank the sheet grants. Automatic plus free stats total six per level, seven for Expert. Every fifth level adds two free points.
4. Queue a level-up die and announce signatures at levels 4, 8 and 12. The level 1 signature is automatic at creation. These four unranked abilities are derived from class and level, including on old saves. They never count toward skill caps.
5. Recalculate vitals and refill HP and energy.

XP stops advancing once `level` hits **Max Level** (50 for every current class).

---

## Point grants (sheet values)

`ClassProgression.points_for_level(row, new_level)` returns `Vector3i(stat, skill, spell)`:

| Pool | Sheet columns | Notes |
|---|---|---|
| Stat points | `Stat Points Per Level` + milestone | Milestone: every `Milestone Every` levels, add `Milestone Stat Points` |
| Skill points | `Skill Points Per Level` | Then **ability cap** (below) |
| Spell points | `Spell Points Per Level` | **0** until `new_level >= Spells Unlock At Level`; unlock `0` means never |

These sheet numbers are the *requested* grant. Stat points are applied in full. Skill and spell points are clamped before they hit the character.

---

## Skill / spell point cap (half of known abilities)

**Skill and spell points — not stat points** — are capped so you never bank more ability ranks than you can usefully spend.

On every grant (`grant_level_points` and the ability portion of `apply_level_roll`):

```
granted = min( sheet_or_dice_amount, floor( known_count / 2 ) )
```

- Skill pool uses `known_skills.size()`.
- Spell pool uses `known_spells.size()`.
- Examples: 2 skills → at most **1** skill point that grant; 1 spell → **0** spell points; 4 spells → at most **2**.
- Sheet values (e.g. Spartan 4 skill/level) are unchanged; the cap only trims what actually banks into `unspent_skill_points` / `unspent_spell_points`.

Helper: `CatCharacter._capped_ability_grant(raw, known_count)`.

Stat points (`unspent_stat_points`) are **not** limited by known skills/spells.

---

## Level-up dice

Each level queues one pending roll. When the Level Up UI resolves it, `apply_level_roll(1..6)` applies `LevelUpDice` bonuses (extra stats, ability bank split across skills/spells, optional permanent max-HP %). Ability dice points go through the same half-known cap.

---

## HP / MP from the sheet

```
max HP = Base HP + VIT × HP Per VIT + (level − 1) × HP Per Level
         (+ permanent % from lucky level-up dice)
max MP = INT + PIE + (level − 1) × MP Per Level
```

Nobody's max HP is ever below 25 (`ClassProgression.MIN_MAX_HP`). Base HP is 12 to 18 per class. Loading a save recalculates max HP (`CatCharacter.refresh_vitals`) and gives living characters the difference.

`Speed Bonus` is a flat SPD the class always has (Spartan +3). It is added in `CatCharacter.get_effective_stat`, never stored in `speed`.

(`ClassProgression.max_hp` / `max_mp`; warriors vs casters differ via `HP Per VIT` / `HP Per Level` / `MP Per Level`.)

---

## Related files

| Piece | Path |
|---|---|
| Curve + point sheet | `Data/Class_Progression.csv` |
| Reader / formulas | `Scripts/Progression/ClassProgression.gd` |
| Apply XP / grants / cap | `resources/CatCharacter.gd` |
| Victory XP split | `Core/GameState.gd` (`_award_victory_xp`) |
| Enemy XP sources | `Data/Enemies.csv` → `xp_value`; summed in `CombatManager._collect_victory_rewards` |
| Level-up UI / dice | `Scripts/UI/LevelUpMenu.gd`, `Scripts/Progression/LevelUpDice.gd` |
| Learning skills/spells | `_documentation/SKILLS_AND_SPELLS.md` |
| Tests | `tests/progression/test_class_progression.gd`, `test_level_up_dice.gd` |
