# Shader VFX (`res://vfx/`, `res://Shaders/vfx/`)

Procedural attack and magic effects: shaders do the drawing, with `GPUParticles2D` sparks on top
(converted to CPU particles on web, or when `shards/vfx/cpu_particles` is on). Everything is GL
Compatibility safe. `vfx/demo/capture_contact_sheet.gd` renders all effects under `opengl3`.

![contact sheet](demo/contact_sheet.png)

VFXManager handles spell visuals for both sides. BattleHUD does not play a second animation. Player spells use their assigned sequences, with registry effects as the fallback.

## Effects

| id | Look | Used for |
|---|---|---|
| `enemy_cast` | Pixel rings, sparks and travelling projectile adapted from Binbun Vol. 2 RetroMagicFX | Ordinary and charged enemy spells |
| `witch_hex` | Binbun Vol. 2 RetroMagicFX projectile, hit, pixel ring and ground wave adapted for the pooled canvas shader | Evershaw witch’s frost shards and poison spiral |
| `fire_burst` | Noise-distorted fireball that hollows out, plus embers | FIRE spells |
| `ice_burst` | Crystal shards, a frost ring and falling ice chips | WATER / ICE spells |
| `arcane_burst` | Rune ring, a hexagram and motes | DARK / AIR / LIFE / SMOKE / unknown spells |
| `lightning_burst` | Jagged bolts that re-strike, with a shock ring | BOLT spells |
| `slash_arc` | UV-scrolling crescent with an alpha dissolve and a hit flash | Blade impacts (also adds a hit-stop) |
| `charge_circle` | Casting circle that fills, with sparks drawn inward | Spell charge-up |
| `shockwave` | Radial ring that refracts the screen | EARTH spells, blunt and ranged impacts |
| `screen_pulse` | Full-screen chromatic aberration, a barrel punch and a vignette | Spell landings, heavy hits |

Each id has a screen scene (`effects/<id>.tscn`, a Node2D with a ColorRect quad) and a world scene
(`effects/<id>_3d.tscn`, a camera-facing quad). `screen_pulse` is screen only. Noise comes from
`noise/vfx_noise.tres`, a seamless FastNoiseLite `NoiseTexture2D`, mixed with procedural value
noise through `noise_tex_mix`.

## Triggering effects

`VFXManager` is an autoload. From any system:

```gdscript
VFXManager.play(&"fire_burst", Vector2(640, 300))                    # screen px
VFXManager.play_screen(&"ice_burst", Vector2(0.5, 0.42))             # normalised viewport
VFXManager.play(&"lightning_burst", enemy_node_3d, {"color": Color.GOLD})  # world, at a Node3D
VFXManager.pulse(0.8)                                                # chromatic pulse
VFXManager.hit_stop(0.06)                                            # real-time freeze
SignalBus.vfx_requested.emit(&"shockwave", null, {"scale": 1.4})     # decoupled
```

`params` keys: `duration`, `delay`, `color`, `secondary_color`, `intensity`, `scale`, `size`, `seed`,
`shader` (raw uniform overrides), `space`, `offset`, `parent`, `attach`, `normalized` (see
`VFXParams.gd`).

Combat signals drive the shader layer alongside the SpriteFrames VFX.

- `spell_vfx_requested(anim, element, enemy_caster, enemy_target, windup)` keeps player charge circles and ability sequences. A nonempty caster ID launches `enemy_cast` from the projected model centre toward the party or an allied monster. The elemental burst lands at the end of the windup. Blank and NONE animations use the element, with an arcane fallback. Evershaw’s witch retains her two dedicated hexes.
- `weapon_swing_requested`, then the hit landing (`enemy_damaged_visual`), plays `slash_arc` with a
  hit-stop for blades (sword, katana, claws...), `shockwave` with a hit-stop and pulse for blunt
  weapons, and a small `shockwave` for ranged weapons. Misses play nothing. Every enemy hit by one
  ALL_ENEMY swing gets its own effect, spread across the row.
- `combat_ended` clears every effect and ends any hit-stop.

Switches: the `enabled` and `listen_to_signal_bus` exports, `set_enabled(false)`, the project setting
`shards/vfx/shader_vfx_enabled`, and `shards/vfx/screen_distortion` (off uses an additive ring and a
vignette instead of reading the screen). Tuning exports: `hit_stop_sec`, `hit_stop_time_scale`,
`chromatic_pulse`, `spell_charge_time`, `enemy_anchor`, `caster_anchor`, `max_concurrent`.

## Skill and spell templates (`VFXSequence`)

A template is a `.tres` in `vfx/sequences/<id>.tres`: a list of timed `VFXStep`s. The `shader`
column of `Data/Skills.csv` / `Data/Spells.csv` holds the template id (or `NONE`). The compilers load
it with `VFXSequence.load_by_id(id)` and store it on `SkillData.vfx_sequence` /
`SpellData.vfx_sequence`, so battles never parse anything.

Each step sets:

| Field | Meaning |
|---|---|
| `phase` | `CAST` when the ability is used, or `HIT` each time its damage lands on an enemy (misses play nothing; ALL_ENEMY plays it per enemy, spread across the row) |
| `effect` | Any id from the table above |
| `time` | Seconds after the phase starts |
| `anchor` | `TARGET` (enemy row), `CASTER` (party side) or `SCREEN_CENTER` |
| `offset`, `rotation`, `scale` | Pixels at 720p, degrees, size multiplier |
| `color`, `intensity`, `duration`, `flip`, `shader` | Look overrides (alpha 0 colour = the effect's own) |
| `hit_stop`, `pulse` | Real-time freeze and chromatic pulse when the step fires (first enemy only) |

`replace_default = true` skips the ability's default shader effects (element burst, swing slash).
Heals and buffs never hit an enemy, so put their steps on `CAST` with the `CASTER` anchor.

Flow: CombatManager emits `SignalBus.ability_vfx_started(ability, caster_is_player, target_count)`
right before the cast animation. VFXManager plays the CAST steps, then the HIT steps on every
`enemy_damaged_visual` within `swing_window_sec`. Enemy casters are ignored. At combat start the
manager prewarms one instance of every effect so the first cast does not hitch.

Starter templates: `overdrive_strike` (three slashes, then three fire bursts on the cuts),
`shadow_flurry`, `blade_storm`, `fire_bolt`, `static_nova`, `purr_heal`. Regenerate them with
`godot --headless --path . -s res://vfx/tools/build_starter_sequences.gd`, or edit the `.tres` in
the Inspector. Preview a template with the demo bench (keys Z-N), or render one with
`vfx/tools/capture_template.gd -- <id> <seconds> <enemies>`.

To add one: duplicate a `.tres` in `vfx/sequences/`, set `id` to the file name, and edit the steps.

### Skill templates (`Data/Skills.csv` `shader` column)

| Skill | Template | Look |
|---|---|---|
| Overdrive Strike | `overdrive_strike` | Three slashes, then a fire burst on each cut |
| Kinetic Slam | `kinetic_slam` | Heavy shockwave with a freeze, two gold bursts and a stun spark |
| Shadow Flurry | `shadow_flurry` | Two crossing slashes, two violet bursts |
| Blade Storm | `blade_storm` | An X of slashes and a ring on every enemy |
| Seismic Palm | `seismic_palm` | Two palm shockwaves, then two ground bursts |
| Targeting Lock | `targeting_lock` | A red reticle locks onto the enemy, then streak, sparks and a ring |
| Plasma Spit | `plasma_spit` | Two acid splashes and a frost-fizz on every enemy |
| Feral Pounce | `feral_pounce` | Three parallel claw rakes, then two bursts |
| Purr Healing | `purr_heal` | Green casting circle and bloom over the party |
| Deadly Throw | `deadly_throw` | Two crossing steel cuts, then two steel bursts |
| Dual Flask | `dual_flask` | A fire flask and an alchemy flask shatter, then a ring |

Non-combat skills (ENVIRONMENT / INVENTORY) never run in battle, so they use `NONE`. The non-starter
templates are built by `vfx/tools/build_skill_sequences.gd`. After changing the CSV, recompile with
`godot --headless --path . -s res://Scripts/Utilities/BuildSkills.gd`. SkillCompiler reads every
column by its header name, so new columns can go anywhere.

### Spell templates

Every row of `Data/Spells.csv` has its own template, named after the spell (`plasma_dart`,
`cryo_explosion`, `revive_protocol`...; Static Nova uses the starter `static_nova`). They are built
by `vfx/tools/build_spell_sequences.gd` and follow these rules:

- Enemy damage: a charge circle at the caster on `CAST` (fills during CombatManager's 0.35 s
  `spell_windup`), then the bursts on `HIT`, once per enemy hit.
- Heals and buffs: everything on `CAST` at the `CASTER` anchor (they never hit an enemy).
- Debuffs (Feedback Glitch, Neural Distortion) apply no damage, so no `HIT` fires either: their
  bursts are `CAST` steps at the `TARGET` anchor, timed about 0.32 s in to land with the windup.

`tests/vfx/test_spell_vfx.gd` checks that each `shader` cell names a template that exists, that the
compiled `Data/Spells/*.tres` carry it, and that each template's phases fit its spell. After editing
the CSV, rerun `SpellCompiler.gd` (File > Run in the script editor).

## Adding an effect

1. Put the shader in `Shaders/vfx/include/<id>.gdshaderinc` (a function of `uv` driven by
   `progress` 0 to 1, with `tint`, `secondary`, `intensity` and `seed` uniforms), plus thin
   `<id>.gdshader` (canvas_item) and `<id>_3d.gdshader` (spatial) wrappers.
2. Copy an `effects/*.tscn` pair and point it at the new shaders.
3. Add a row to `VFXRegistry.EFFECTS`. The tests in `tests/vfx/` check that every registered scene exists and plays.

## Files

- `VFXManager.gd`: autoload. Handles placement, pooling, the concurrency cap, SignalBus listeners, hit-stop and pulse.
- `VFXRegistry.gd`: pure mappings for effect ids, spells, elements and swings (unit tested).
- `VFXEffect2D.gd` / `VFXEffect3D.gd`: self-playing effect roots that tween `progress`.
- `VFXParams.gd`, `VFXParticles.gd`: param readers and GPU/CPU particle helpers.
- `demo/VFXDemo.tscn`: interactive bench (F6). Keys 1-8 play effects; Q/W/E/R, A and S run the combat flows.
