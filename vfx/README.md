# Shader VFX (`res://vfx/`, `res://Shaders/vfx/`)

Procedural attack and magic effects: shaders do the drawing, with `GPUParticles2D` sparks on top
(converted to CPU particles on web, or when `shards/vfx/cpu_particles` is on). Everything is GL
Compatibility safe. `vfx/demo/capture_contact_sheet.gd` renders all effects under `opengl3`.

![contact sheet](demo/contact_sheet.png)

## Effects

| id | Look | Used for |
|---|---|---|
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

In combat the manager also listens to the existing signals without changing them, and adds the
shader layer on top of the SpriteFrames VFX:

- `spell_vfx_requested(anim, element)` plays `charge_circle` at the caster, then the element burst
  on the enemy row, then a `screen_pulse`. Heals (LIFE) land on the party side and skip the pulse.
- `weapon_swing_requested`, then the hit landing (`enemy_damaged_visual`), plays `slash_arc` with a
  hit-stop for blades (sword, katana, claws...), `shockwave` with a hit-stop and pulse for blunt
  weapons, and a small `shockwave` for ranged weapons. Misses play nothing. Every enemy hit by one
  ALL_ENEMY swing gets its own effect, spread across the row.
- `combat_ended` clears every effect and ends any hit-stop.

Switches: the `enabled` and `listen_to_signal_bus` exports, `set_enabled(false)`, the project setting
`shards/vfx/shader_vfx_enabled`, and `shards/vfx/screen_distortion` (off uses an additive ring and a
vignette instead of reading the screen). Tuning exports: `hit_stop_sec`, `hit_stop_time_scale`,
`chromatic_pulse`, `spell_charge_time`, `enemy_anchor`, `caster_anchor`, `max_concurrent`.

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
