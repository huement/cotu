# Combat System: How It Works

Scripts involved:

| Script | Job |
|---|---|
| `Scripts/Managers/CombatManager.gd` (autoload) | The brain. Builds combatants, fills turn meters, runs every action, does all damage math, ends the battle. **Only it emits `combat_ended`.** |
| `Scripts/UI/BattleHUD.gd` | Action bar, target buttons, enemy HP header, chevron flash, spell VFX, **screen slice shader**. Sends `player_action_selected`. |
| `Scripts/UI/battle_ability_popup.gd` | Spell/skill picker. Stores the chosen ability in `TargetSelectionManager`, then sends `player_action_selected(SPELL/SKILL)`. |
| `Scripts/Managers/TargetSelectionManager.gd` (autoload) | Holds the pending item / ability between the popup and CombatManager. |
| `Scripts/3D/EnemyVisualManager.gd` | Spawns/positions enemy models, plays attack / hit / death animations from SignalBus events. |
| `Scripts/3D/weapon_animatior.gd` | First-person weapon swing (`weapon_swing_requested`). |
| `Scripts/3D/CameraShake.gd` | `camera_shake_requested` (trauma) + earthquakes. |
| `Scripts/Resources/EnemyData.gd`, `resources/CatCharacter.gd`, `ItemData`, `SpellData`, `SkillData`, `StatusEffectData` | The numbers. |

All communication goes through **SignalBus**.

---

## Class signatures

`Scripts/Progression/Signatures.gd` defines the 56 free unlocks. The character sheet shows all unlocked signatures. The battle popup adds only actives to the skill list, with a separate Blade Channeling choice per eligible spell. The five attachments keep the same turn open and spend energy on the matching action. Select again to cancel. Conditional signatures are excluded from automatic repeats.

`SignatureBattle.gd` owns encounter state and uses the manager for HP, energy, ammo and ATB updates. `Combatant.kit` is the unlock snapshot. `sig` and `duration` store short-lived state. Downing removes temporary effects but preserves spent once-per-battle uses. Sanctuary and Crescendo are shared across the party. Soft Paws persists per chest. Crafted throwables stack separately to track Stable Mixture eligibility.

See [the original proposal](CLASS_BALANCE_PROPOSAL.pdf) and `tests/combat/test_signatures.gd`.

## 1. Battle start

Something in the world (WorldEnemy, BlobBossController, TentacleBoss…) emits:

```
SignalBus.combat_started(enemy_group, party_slots, facing)
```

`CombatManager._on_combat_started`:
1. Bumps `_battle_serial` (any leftover coroutine from a previous battle sees the change and quits).
2. Builds one **Combatant** per party member and per enemy. All stats are **snapshotted here** (see §5).
3. Sets every turn meter to `speed × 5` (capped at 100), so fast characters start partly charged. An ambush fills that enemy's meter and queues it first, so it acts before the party. A ghost haunt is always an ambush. Any other enemy with `can_surprise_player` ambushes only when the party meets it with its back turned (a flank, or looking straight at it, is a normal fight). The check happens before the party is turned to face the battle. Anyone who starts already full is queued too — the meter tick skips a full gauge, so they would otherwise never take a turn.

At the same time the HUD shows itself and builds the enemy header, and EnemyVisualManager spawns the models.

---

## 2. Turn meters (the "gauges")

Every frame (`_process`) while the battle can advance:

```
meter += effective_speed × base_tick_rate × delta      (base_tick_rate = 25)
```

- At **100** the combatant joins `turn_queue`.
- Meters are **frozen** while: a player is choosing an action, an action is playing out (`_is_resolving_action`), or the battle is ending.
- `turn_meter_updated(id, 0..1)` is emitted every frame for the portrait/enemy gauges.

Speed 10 → full meter in 0.4 s of *unfrozen* time. Raise/lower `base_tick_rate` in the CombatManager autoload inspector to change overall battle tempo.

---

## 3. A turn, start to finish

### 3a. Start of turn: `_process_turn_queue()`
For the next combatant in the queue:
1. **Party member:** their **Guard ends** (guard lasts until your own next turn).
2. **Tick effects** (`_tick_effects_at_turn_start`): DoT deals damage, HoT heals, every effect's duration −1, expired effects are removed.
3. If that killed them → meter reset, skip. If it ended the battle → stop.
4. **Stunned / frozen** (`SKIP_TURN`) → "unable to act", meter reset, skip.
5. Otherwise:
   - **Party member:** `is_paused_for_input = true`, emit `combatant_turn_ready(id, slot)`. HUD shows the action bar (or the Auto Battler acts for a character that is set up, see `AUTO_BATTLER.md`).
   - **Enemy:** `_run_enemy_turn()` starts immediately.

### 3b. The action
Player picks an action → HUD/popup emits `player_action_selected(slot, action, target)`. Meters stay frozen from here until the end of the turn.

| Action | What happens |
|---|---|
| **ATTACK** | Weapon swing animation → wait `player_attack_windup` (0.25 s) → damage lands (slice/shake/sound/VFX at impact) → weapon on-hit effects roll (Burn/Freeze/Stun). Ranged weapons use 1 ammo; no ammo = unarmed punch. |
| **SPELL / SKILL** | Cost check & mana spent (CombatManager only) → skill accuracy roll → spell VFX + shake → wait `spell_windup` (0.35 s) → effect applied to each target (see §4). Silenced characters can't cast. |
| **ITEM** | Inventory `use_item` on the chosen party member, HP/MP synced back. |
| **DEFEND** | Added to `guarding_characters` → takes 50% physical damage until their next turn. |
| **RUN** | Flee chance = 60% + 5% per point of (your speed − average enemy speed), clamped 15–95%. Success ends the battle (no rewards). |

**Enemy turn:** if `can_cast_spells` and it rolls under `enemy_spell_chance` (50%) it casts a random spell from `spell_ids`; otherwise it attacks physically. Either way `enemy_attack_started` fires first (model plays its attack / blob lunge), then after `enemy_attack_windup` (0.45 s) the hit lands. Targets are random living party members (heals go to the most-hurt ally).

### 3c. End of turn: `_end_action()`
1. Actor's meter → 0.
2. **Victory/defeat check.** If one side is wiped → §6.
3. Wait `action_recovery` (0.55 s) so hit/death animations finish.
4. Unfreeze meters, start the next queued turn (or keep ticking).

Because meters are frozen from the windup until the recovery ends, **every action's animation plays fully before the next action starts**: no more hits landing before swings, or several enemies acting in the same frame.

---

## 4. Spells & skills

The category comes from the resource's `effect_type` enum:

| SpellData.effect_type | SkillData.effect_type | Does |
|---|---|---|
| DAMAGE | DAMAGE | Damage (§5), then applies `status_effect` if the target survives |
| HEAL | HEAL | Heals `power` HP (Revive spells can target the dead). Multi-turn spells add a HoT. |
| BUFF | — | Applies `status_effect` (e.g. `eff_shield_2`), or +`power` flat defense if none |
| DEBUFF | — | Applies `status_effect`, or −`power` flat defense if none |
| UTILITY | other skill types | Applies `status_effect` if any |

Targets come from `target_type`: SINGLE_ENEMY, ALL_ENEMY, SINGLE_ALLY, ALL_ALLY, SELF (NONE = self).

**Power**
- Spells: `SpellData.calculate_potency(caster_stat)` = `base_amount + random(0, base_amount × var_multiplier) + caster_stat / 2`.
  - Player `caster_stat` = the stat in `stat_scaling` (`INT` / `PIE` / `PER` …) **including equipment bonuses**.
  - Enemy `caster_stat` = `EnemyData.magic_power`.
  - Then × "Magic Up/Down" status × equipment **Amplify**.
- Skills: `effect_amount`.

**Status effects** come from `Data/StatusEffects/*.tres` (built from `Data/status_effects.csv`) by `effect_id`:

| modifier_type | In combat |
|---|---|
| MULTIPLIER | ±% to DEF / ATK / SPD / MAG / ACC / DEX |
| PERCENT_MAX_HP_TICK | DoT: % of target max HP each of its turns (poison, burn) |
| PERCENT_MAX_HP_HEAL | HoT |
| PERCENT_SHIELD | Absorbs any damage up to % max HP |
| PERCENT_MAGIC_SHIELD | Absorbs spell damage up to % max HP |
| CC_SKIP_TURN | Stun/freeze: meter reset + skips its next turn(s) |
| CC_LOCK_MAGIC | Silence: can't cast spells |

Duration = the larger of the status's `duration` and the ability's duration.

---

## 5. Damage math

### Stats (snapshotted at battle start)

**Party member**
- **Attack** = STR *(with "+STR" gear, same as the character sheet)* + equipped item `attack_bonus` (excluding non-ammo `LEFT_HAND` off-hand weapons, which strike separately if **2nd Strike** is unlocked; ranged ammo in `LEFT_HAND` still adds to ranged shots).
- **Defense** = `player_base_defense` (2) + every equipped item's `defense_bonus` (HEAD, BODY, **ARMS**, LEGS, **FEET**, hands, accessories).
- **Speed** = SPD *(with "+SPD" gear and the class's `Speed Bonus`, Spartan +3)* + every item's `speed_bonus`. Regular heavy armour costs 1 SPD on the body piece only.
- **Accuracy** = `85 + floor((DEX + PER) / 2)` (modified by `accuracy` buffs/debuffs).
- **Evasion** = `floor((DEX + SPD) / 4)` + every item's `evasion_bonus` (shields, parrying daggers).
- **Two-Handed (`BOTH_HANDS`)**: occupies both hands (blocks `LEFT_HAND`), grants higher base ATK and **15% inherent armor pierce** (`CombatMath.TWO_HANDED_BASE_PIERCE`, stacks with explicit `Pierce` effects).
- **Equipment specials** (`ItemData.effects`):

  | effects | effect_amount | Combat effect |
  |---|---|---|
  | Resist | fraction (0.5 = 50%) | Ignore that much damage of `effect_element` (MAGIC = **magic defense**) |
  | Amplify | multiplier (1.2) | Spell damage × amount (caster staves grant +10% to +35% spell power) |
  | Pierce | fraction (0.3) | Weapon attacks ignore 30% of the target's defense |
  | Burn / Freeze / Stun | chance (≤1 = fraction, >1 = percent) | Rolled on each weapon hit → `eff_hp_burn_1` / `eff_freeze_1` / `eff_stun_1` |

**Enemy** (`EnemyData`)
- **Attack** = `attack_damage` · **Defense** = `defense` · **Speed** = `speed` · **Accuracy** = `85 + floor(speed / 2)` · **Evasion** = `floor(speed / 2)`
- **Level is the difficulty dial.** Sheet stats (`Data/Enemies.csv` → `.tres`) are **level-1** stats. At battle start `CombatMath.apply_enemy_level` grows them to `base_level` (in `CombatManager._build_enemy_combatant`): per level above 1, HP +20%, attack and `magic_power` +15%, defense +10%, speed / initiative +4%, mana +10%, XP / gold +30% (`CombatMath.ENEMY_*_GROWTH`). Blob bosses grow their own copies with the same rates and set `level_scaling_applied`, so nothing is scaled twice. **Boss attack tuning** (`BossEnemy` exports): `boss_attack_multiplier` / `minion_attack_multiplier` scale attack without touching HP, and `boss_hit_cap` / `boss_party_hit_cap` limit one hit to a fraction of the target's max HP (halved again by DEFEND, `CombatMath.cap_enemy_hit`). 0 = no cap. A placed enemy can override its level (`level` on the WorldEnemy node, 0 = the sheet's).
- `weakness_element`: hits of that type do ×1.5 (MAGIC = every spell)
- `magic_resist`: fraction of spell damage ignored (magic defense)
- `attack_element`: its physical attack type (BLADE/BASH/RANGED)

Buffs/debuffs apply on top: flat first, then percent.

### Physical attack & 2nd Strike
```
hit_chance = clamp((attacker_accuracy − defender_evasion) / 100, 0.35, 0.98)

damage = max(1, max(ATK × 0.25, ATK − DEF × (1 − pierce))) × power_multiplier
       × row multiplier from weapon reach (`CombatMath.reach_row_multiplier`):
           S  short melee        0.5 if attacker is in back, 0.5 if defender is in back (0.25 for both)
           M  lances, staves     0.5 only back row to back row
           L  ranged, foci       always 1.0
       × 0.5 if the defender is Guarding
       × 1.5 if the attack type matches the defender's weakness
       × (1 − defender's resist to that type)
→ shields absorb → HP
```
- **Minimum damage floor (`25%` of raw ATK):** ensures light hits and 2nd strikes stay useful against armored foes while high-ATK 2H weapons still excel vs high DEF.
- **Without `sk_second_strike` (2nd Strike):** holding an off-hand weapon in `LEFT_HAND` grants its passive stats (`defense_bonus`, `speed_bonus`, `evasion_bonus`, resists, granted statuses) only — it does not add its `attack_bonus` into the main-hand swing.
- **With `sk_second_strike` (2nd Strike, passive skill):**
  - **2H weapon (`BOTH_HANDS`):** performs a follow-up swing at **75% power** (`power_multiplier = 0.75`), keeping its 2H ATK and inherent armor pierce.
  - **Dual-wield (1H `RIGHT_HAND` + non-ammo `LEFT_HAND` weapon):** performs a follow-up **off-hand strike** using `DEX + offhand_weapon_attack`, its own accuracy/evasion check, a **DEX-scaled crit roll** (`5% + 1.5% × DEX`, capped at 45%, `×1.5` damage), its own on-hit status procs, and its own swing animation (`dagger_swing` or `swing_anim`).
- Unarmed attacks (no weapon / out of ammo) drop the weapon's attack bonus and pierce.

### Spell
```
damage = power × 1.5 if weak to MAGIC × (1 − magic resist)  → magic shield / shield absorb → HP
```
Spells ignore physical defense, rows and guard.

### Physical skill
```
power  = (effect_amount + bonus) × ability rank
         bonus: melee 0.5 × effective ATK; ranged 0.5 × DEX + 0.5 × weapon ATK; none for MAGIC-element skills
damage = power × row (same reach rule) × guard × weakness × (1 − resist)
```
(Skills ignore the target's DEF.)

---

## 6. Battle end

`_check_battle_state()` runs after every action and every DoT tick.

1. All enemies dead → **victory**. All party dead → **defeat**. Successful RUN → **fled** (counts as `victory = false`).
2. `_finish_battle()` sets `is_transitioning_out` (meters, queue and in-flight actions stop immediately).
3. Victory only: rewards are collected (XP/gold per dead enemy, loot rolled into the inventory, gold added), then it waits `victory_linger` (1 s) for death animations.
4. State is reset, **`combat_ended(victory)` is emitted once**, the game saves, and on victory the `BATTLE_VICTORY` popup opens.

Listeners: the HUD hides, EnemyVisualManager clears models, world enemies/bosses despawn on victory or reset on false, player movement unlocks.

⚠️ **Defeat and fleeing both send `victory = false`.** A wipe also emits `SignalBus.party_defeated`, which opens the Game Over screen (`Scripts/UI/GameOverScreen.gd`), and is not saved.

---

## 7. Visual feedback: what fires when

| Moment | Signal | Who reacts |
|---|---|---|
| Player attack starts | `weapon_swing_requested` (`sword_swing` / `katana_swing` / `claw_swing` / `lance_swing` / `lute_swing` / `staff_bash` / `bow_shot` / `potion_throw`) | WeaponAnimator |
| Enemy attack/spell starts | `enemy_attack_started` | EnemyVisualManager (attack anim, blob lunge) |
| Spell cast starts | `spell_vfx_requested` with animation, element, enemy caster/target IDs and windup | AudioManager handles sound. VFXManager owns spell visuals and projects enemy spells from their caster even when animation is NONE. |
| Party member takes a physical hit | `screen_slice_requested` + shake 0.85 + chevrons red | BattleHUD slice shader |
| Party member takes a spell hit | shake 0.65 + chevrons red | |
| Enemy takes a BLADE hit (any hit vs water enemies) | `screen_slice_requested` | BattleHUD slice shader |
| Enemy takes a weapon hit | attack sound, shake by type, weapon/skill `attack_vfx`, `enemy_damaged_visual` | EnemyVisualManager hit shake |
| Enemy HP 0 | `enemy_health_changed(…, 0)` | EnemyVisualManager death sink / death anim |

The slice only plays for physical hits on the party, and BLADE hits on enemies (plus every hit in water fights). Each new slice restarts the shader cleanly.

**FP weapon clip vs hit spark:** `ItemData.swing_anim` (CSV `swing_anim`, e.g. `katana_swing`) overrides the type-default swing when that weapon is equipped. `ItemData.attack_vfx` stays a `SpriteFrames` path for on-hit target sparks — do not put anim names there.

---

### Opening jump scare

Some fights open with one enemy leaping at the camera: its face fills the screen and twists 10 to 20
degrees from side to side for about a second, then it drops back into formation
(`Scripts/3D/EnemyJumpScare.gd`, started by `EnemyVisualManager._maybe_jump_scare()`).

| Where | Torch lit | No torch lit |
|---|---|---|
| Outdoors, day | never | never |
| Outdoors, night | 15% | 50% |
| Cave or dungeon, any hour | 45% | 65% |

- Odds and timing are the constants at the top of `EnemyJumpScare.gd`.
- Who can do it: the `jump_scare` column in `Data/Enemies.csv` (`EnemyData.jump_scare_distance`). Empty = never,
  1 = right up close, higher = the face stays further back (long snouts, small head bones).
- `jump_scare_face_drop` (same sheet) aims lower on the head, in head heights. Only the ghost uses it: its jaw
  hangs far below its head bone.
- Fights with a boss (`combat_is_boss`) never open this way.
- Turn meters stay frozen until the enemy is back (`CombatManager.hold_opening`), so nobody loses a turn.
- To see it: debug menu (backtick) > BATTLE > JUMP SCARE NEXT FIGHT.

### Enemy hit reaction

When `enemy_damaged_visual` fires, `EnemyVisualManager._play_hit_reaction()` decides how the model reacts:

- Models with a `VisualJuice` node (blobs, tentacle boss, lake monster, Slime Lord, Beast King) keep their own `play_hit_shake()`.
- Every other model flashes white once (`Scripts/3D/EnemyHitReaction.gd`), then plays its own hurt/hit clip if it has one (aliases in `ANIM_MAPPINGS[&"damage"]`), otherwise it is shaken in code. A model with no hurt clip never falls back to another clip (the Minotaur used to play its attack; the Kenny rigs used to play `interact-left` because that name was on the damage list).
- Per-enemy override: `EnemyData.hit_reaction` = `AUTO` (default) / `CLIP` / `SHAKE`, or the exact clip name to play. Same optional last column `hit_reaction` in `Data/Enemies.csv`. Kenny enemies use `holding-both-shoot`. `SHAKE` forces the code shake even when a clip exists.

Flash colour/time and shake strength/time are constants at the top of `EnemyHitReaction.gd`.

---

## 8. Tuning knobs (CombatManager autoload inspector)

| Setting | Default | Effect |
|---|---|---|
| `base_tick_rate` | 25 | Overall battle tempo |
| `player_attack_windup` | 0.25 s | Swing → hit delay |
| `enemy_attack_windup` | 0.45 s | Enemy anim → hit delay (blob lunge peaks ~0.54 s) |
| `spell_windup` | 0.35 s | Spell VFX → effect delay |
| `action_recovery` | 0.55 s | Pause after each action |
| `victory_linger` | 1.0 s | Hold after the last kill |
| `player_base_defense` | 2 | Defense before armor |
| `weakness_multiplier` | 1.5 | Weakness bonus |
| `enemy_spell_chance` | 0.5 | How often casters cast |

The battle log (`GameLogger.combat`) prints every combatant's final ATK / DEF / SPD / HP / magic resist when the battle starts, so you can verify gear is being counted.

---

## 9. Known gaps (not implemented yet)

- Rows live on each cat as `CatCharacter.is_front_row` (default true). The roster sets slots 0–2 front and 3–5 back when it builds a party; the character sheet changes it later.
- Spells ignore physical DEF and rows by design (`CombatMath.ability_damage`).

## Pure helpers (`Scripts/Combat/`)

CombatManager keeps battle state, timing, signals and logging. Everything that is just math lives in small
static, typed classes that need no scene tree, so they can be read and unit-tested on their own:

| File | What |
|---|---|
| `Combatant.gd` / `ActiveEffect.gd` | Battle snapshot of a fighter + buffs; effective stats (flat then %), shields |
| `CombatMath.gd` | `physical_damage`, `ability_power`, `ability_damage`, `ability_duration`, `flee_chance`, `next_meter`, `average_speed`, element/attack-type maps, `as_fraction`, `cat_attribute`, `modifier_stat_name` |
| `CombatTargeting.gd` | `resolve_ability_targets`, `pick_opponent`, `find_by_id` / `find_by_slot`, `living` |
| `AbilityInfo.gd` | `category`, `display_name`, `id`, `status_id`, `hit_verb` |

State the helpers need (guard state, `weakness_multiplier`, `base_tick_rate`, the combatant list) is passed in
by CombatManager's thin wrappers (`_calculate_physical_damage`, `_calculate_ability_damage`, `_is_guarding`,
`_resolve_ability_targets`, `_pick_opponent`, …).

Tests: `tests/combat/` (GUT, fixtures in `combat_fixtures.gd`):
`godot --path . --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit`

### Initial damage checks

Mean damage across 100 matched seeds (0–99) at each personal XP budget. These are single-target checks, using Tabby, birth face 3, regular starter gear, automatic stat growth only, no spent points or dice, a front-row target with DEF 5 and no weakness, and no incoming attacks. The two physical classes make basic attacks. Both casters repeat rank-one Plasma Dart. The calculations use the combat damage, accuracy, critical and signature helpers. They do not model ATB speed or complete encounters.

| Personal XP | Ronin, 2 hits attempted | Spartan, 2 | Ronin, 10 | Spartan, 10 | Archanist, 6 casts | Wizard, 6 |
|---:|---:|---:|---:|---:|---:|---:|
| 5,492 | 63.49 | 52.17 | 263.06 | 306.79 | 179.06 | 165.79 |
| 33,246 | 74.18 | 61.80 | 309.42 | 362.54 | 211.42 | 180.49 |
| 187,053 | 102.25 | 85.58 | 422.05 | 506.24 | 268.21 | 224.16 |

Ronin leads over the opening two actions and Spartan leads over ten. Archanist deals more damage at the cost of up to five extra energy across the six casts. Full encounter tests still need to cover boss control, multi-target groups and duplicate classes in six-member parties.
