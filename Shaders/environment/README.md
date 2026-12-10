# Pixel ground shader (`res://Shaders/environment/`)

Turns the EXISTING ground textures/materials into pixel art (no redrawn textures): UVs
quantised to a texel grid (`floor(uv * pixel_density) / pixel_density`), subtle ordered
(Bayer) dither, colours snapped to a restricted retro palette (posterize and/or palette LUT). Lighting stays normal (result goes to `ALBEDO`). GL Compatibility
safe (GLSL ES 3.0 only, float-only Bayer math). Checked by rendering under `opengl3` (Mesa llvmpipe).

| File | What |
|---|---|
| `pixel_ground.gdshader` | Opaque spatial shader (floor tiles, paths) |
| `pixel_ground_cutout.gdshader` | Same plus alpha scissor (texel-snapped alpha), for decal quads with transparent edges |
| `pixel_ground.gdshaderinc` | Shared code; every uniform is documented there |
| `presets/PG_GrassGreen.tres`, `PG_GrassMid.tres`, `PG_GrassWorn.tres` | **Mesh UV** snapping. Drop-in replacements for `Materials/M_GrassGreen/Mid/Worn.tres`, using the same `resources/Textures/grass_*.png` |
| `presets/PG_KGrassMid.tres`, `PG_KGrassWorn.tres` | World XZ grass with the mid / worn textures, for per-level `surface_overrides` (GloomReach and CastleHollow use mid, BrokenBoneMarsh uses worn) |
| `pixel_grass.gdshader` | Billboard pixel-art grass sprites for `GrassScatter` (see "Grass sprites" below) |
| `presets/PG_KGrass.tres`, `PG_Path.tres`, `PG_PathDark.tres` | **World XZ** snapping. For the Kenney `grass` / `dirt` / `dirtDark` surfaces (live FloorMap tiles and `path_wood*.glb`). The README section on alignment explains why these cannot use UV snapping |
| `palettes/forest_20.png` | 20 x 1 palette strip (greens, olives, browns, two neutrals). Imported lossless, no mipmaps, `detect_3d` off |
| `pixel_ground_applier.gd`, `PixelGroundApplier.tscn` | Drop-in node that swaps the materials at runtime |
| `preview/PixelGroundPreview.tscn` | Test scene. The left half uses the original materials and the right half uses the presets. |
| `preview.png`, `preview_fp.png` | Renders of the test scene: top-down view and view from eye height |
| `tools/*.gd` | Headless scripts that regenerate the presets, the preview scene and the renders |

## What the ground actually is (inspection)

- **Live maps (GreenGrove, VeroWood, StoneTrail…)**: the `FloorMap` GridMap uses
  `resources/mesh_library/knature_mesh_library.tres` (Kenney nature kit), **not**
  `forest_mesh_tiles.tres`. GridMap `cell_size` is the default 2 m, `cell_scale = 2`,
  `cell_center_y = false`. Each item mesh is 1 x 1 kit units, so it covers 2 x 2 m in the world.
  Item 1 is `ground_grass`. Items 0 and 2–14 are `ground_path*` pieces. Their materials are
  **embedded** StandardMaterial3Ds named `grass`, `dirt`, `dirtDark` and `water`, with flat
  `albedo_color`, no texture and `metallic = 1`. The path dirt is real geometry: the inset is
  about 0.1 m deep with small bank walls, not an alpha decal.
- Kenney UVs are a planar projection in inch-like units (about ±19.7 per half tile) with
  different offsets per piece. They do not run 0..1 per tile.
- `Scenes/Objects/WoodPath.tscn` (`wood_path.gd`) toggles `path_wood.glb`,
  `path_woodCorner.glb` and `path_woodEnd.glb`. These are 1 x 1 kit meshes using the same `dirt`
  and `dirtDark` materials, with no texture and no alpha. The `WoodPaths` nodes in GreenGrove and
  VeroWood are currently empty.
- **`forest_mesh_tiles.tres`** (built from `Scenes/Tiles/ForestTileSet.tscn`): 3 PlaneMesh items
  using `Materials/M_Grass*.tres`. Each StandardMaterial3D uses `resources/Textures/grass_*.png`
  (256 x 256, VRAM compressed, mipmapped, nearest filter). The library PlaneMesh is 2 x 2 m and its
  UVs run 0..1, so one texture covers one tile. Note that the `ForestTileSet.tscn` PlaneMeshes
  are 1 x 1. **No scene uses this library today.**
- The grass textures have very low contrast (per-channel standard deviation of about 3–6 out of
  255). If you only quantise them, each tile becomes one flat colour. `detail_contrast` therefore
  stretches each texel away from the texture's average colour, taken from the last mip.
- `grass_scatter.gd` places MultiMesh tufts on FloorMap items `[1, 8]`. It is unaffected because
  the tufts have their own mesh material.

## Alignment: UV snapping (default) vs World XZ

**Mesh UV (`snap_space = 0`, default).** This is the art spec. The shader computes
`texel = floor(uv * uv_scale * texels_per_tile)` and samples at the centre of that texel
(`(texel + 0.5) / texels_per_tile`). Sampling the texel corner exactly would land on a
source-pixel boundary of the nearest-filtered texture and flicker, so the centre is used. Here
`texels_per_tile` is the `pixel_density` per UV unit (scale it with `uv_scale` if one tile is not
0..1 in UV).

- Any pieces that share a UV layout stay on exactly the same UV texel grid, path pieces included.
- The `forest_mesh_tiles` PlaneMesh UVs run 0..1 per 2 m tile, so the `PG_Grass*` presets swapped
  in for `M_Grass*` keep the original texture layout and quantise it in place.
- The texture rotates with the GridMap cell orientation, as it did before.

**World XZ (`snap_space = 1`).** The shader computes
`texel = floor((world.xz - world_anchor) / tile_size_m * texels_per_tile)`.

- Use this mode for meshes whose UVs do not share a layout. That is the Kenney
  `knature_mesh_library` tiles used by every live map's FloorMap, and `path_wood*.glb`.
- Their UVs are a planar projection in inch-like units, with a **different scale per surface**.
  Measured: `grass` and `dirt` are about 39.4 UV units per kit unit, `dirtDark` about 43.7, and
  the v offset differs per piece. A UV grid would therefore put dirt, dark edge and grass on three
  different, drifting grids. In world space every surface, rotation and scale reads the same function.
- GridMap cells start at multiples of 2 m. With `world_anchor = (0,0)`, `tile_size_m = 2` and a
  whole-number `texels_per_tile`, every tile edge lands on a texel edge. The 0..1 UV grid of a
  forest tile coincides with the world grid too: the preview shows UV-mode forest tiles next to
  world-mode Kenney grass with no seam.
- Steep faces such as path banks are projected on XY or ZY (`side_projection`).

In both modes the Bayer threshold is indexed by the integer texel coordinate. The dither is fixed
to the surface and never moves with the camera.

**Rule:** every ground material in a scene must use the same `texels_per_tile`. The presets use
32 per tile, which is 16 per metre. In World XZ mode they must also share `tile_size_m` and
`world_anchor`. All values come from `tools/build_presets.gd`.

## Hand-painted grass textures

`resources/Textures/grass_green.png`, `grass_mid.png` and `grass_worn.png` are now real pixel art
painted by `tools/pixel_grass/paint_grass.py` (seamless, 64 x 64 art pixels on the forest_20
palette, stored x4 at 256 px, imported lossless). The grass presets use
`texture_repeats_per_tile = 0.5`, so one texture spans 2 x 2 tiles and every painted pixel maps to
exactly one of the 32 shader texels per tile; `detail_contrast = 1` and `texel_noise = 0` because
the art no longer needs stretching. The old photo-like textures had a per-channel standard
deviation of 3–6 / 255, which is why the shader originally needed the contrast boost.

## Grass sprites (`pixel_grass.gdshader` + `Scripts/Environment/grass_scatter.gd`)

`GrassScatter` (in every overworld level) used to repeat one low-poly tuft mesh everywhere. It now
defaults to `style = PIXEL_SPRITES`: one MultiMesh of camera-facing QuadMesh sprites drawing from
`resources/grass/pixel_grass_atlas.png` (8 cells of 32 x 32 px: short, medium and long grass,
yellow-flower and white/violet-flower tufts, clover, dry grass, fern) through
`resources/grass/M_PixelGrass.tres`.

- Kinds are mixed by `kind_weights`; FastNoiseLite patches push long grass and ferns into clumps,
  flowers into small meadows, and thin out some tiles (`patchiness`, `patch_size_m`,
  `sparse_amount`). Layout is seeded from the scene path, so a level looks the same each visit.
- The shader billboards around Y, lights with an up normal (shaded like the ground), sways in
  whole pixels at `wind_fps` (stop-motion), and fades far sprites out with a Bayer dither.
- 1 m per 32 px cell (`sprite_size_m`), i.e. 32 px/m, twice the ground's 16 px/m.
- `style = LEGACY_MESH` + `grass_mesh` restores the old behaviour.
- Regenerate the art: `python3 tools/pixel_grass/paint_grass.py` (Pillow). Render a level before /
  after: `tools/pixel_grass/capture_level.gd` (usage in its header).

## Applying it

### A. Recommended: runtime swap, no library or scene data edited

**Status:** instanced in GreenGrove, VeroWood, StoneTrail, FeroShaw, GloomReach, CastleHollow and
BrokenBoneMarsh. Use `surface_overrides` on the instance to restyle one surface per level (e.g.
`"grass"` → `PG_KGrassWorn`) without copying the whole `material_map`.

Instance `res://Shaders/environment/PixelGroundApplier.tscn` as a child of the level root
(GreenGrove.tscn, VeroWood.tscn, StoneTrail.tscn…).

- If `grid_maps` is left empty, the node finds the level's `%FloorMap`. All three of those maps
  have `unique_name_in_owner` set on FloorMap.
- Optionally add `WoodPaths` (or any Node3D) to `mesh_roots`. Matching surfaces under it get
  surface override materials.
- On `_ready` the node copies the GridMap's MeshLibrary and meshes, then swaps surfaces by
  material. It matches `resource_path` first, then `resource_name`:

  | original | preset |
  |---|---|
  | `grass` (knature) | `PG_KGrass` (world XZ) |
  | `dirt` (knature, path_wood*) | `PG_Path` |
  | `dirtDark` | `PG_PathDark` |
  | `res://Materials/M_GrassGreen.tres` | `PG_GrassGreen` |
  | `res://Materials/M_GrassMid.tres` | `PG_GrassMid` |
  | `res://Materials/M_GrassWorn.tres` | `PG_GrassWorn` |

  `water` is left alone. The `.tres` file on disk is not modified, so maps without the node keep
  the old look. Untick `enabled` to compare.
- For VeroWood, applying the node swaps 88 surfaces. This was checked headless.

### B. Permanent swap in forest_mesh_tiles / ForestTileSet

Edit the three `ext_resource` material lines so they point at the presets. The `id`s stay the
same, so nothing else changes. Remove the `uid="…"` attribute, or use the uid Godot assigns on save.

- `resources/mesh_library/forest_mesh_tiles.tres` lines 3–5:
  - `res://Materials/M_GrassGreen.tres` → `res://Shaders/environment/presets/PG_GrassGreen.tres`
  - `res://Materials/M_GrassMid.tres` → `res://Shaders/environment/presets/PG_GrassMid.tres`
  - `res://Materials/M_GrassWorn.tres` → `res://Shaders/environment/presets/PG_GrassWorn.tres`
- `Scenes/Tiles/ForestTileSet.tscn` lines 3–5 need the same three changes. Re-export the
  MeshLibrary from it if you rebuild the library this way.

In the editor you can also drag the preset onto the PlaneMesh `material` slot. The knature
library's materials are embedded and duplicated on every mesh (~88 sub-resources). Use option A
for it rather than editing by hand.

## Recommended settings

- `texels_per_tile` 32 (chunky, reads well at the 1 m eye height); 16 is very retro. Use a power
  of two with `prefilter = Mip box`, which gives an exact box average of 8 x 8 source pixels per
  art texel in one tap. For other values use `Supersample` with 2 taps.
- `bayer_size` 4x4 for ground. 8x8 gives smoother gradients but shows as a cross-hatch at 32 texels.
- `dither_strength` 0.5, which is subtle; this is the default and the presets' value. Go up to
  0.8 for a stronger pattern, or 0 for flat bands.
- `palette_mode` has four options:
  - Palette texture (LUT strip `forest_20.png`). This is the presets' setting.
  - Posterize (per-channel `color_steps` in sRGB). This is the cheapest mode.
  - Palette colours (up to 8 inline colours).
  - Posterize + palette: coarse steps first, then snapped and dithered onto the palette.

  With another palette texture, set `palette_size` to its width. Each fragment loops over the
  palette twice, so keep it at 32 colours or fewer for mobile. For Posterize, 5–8 `color_steps`
  work well.
- `metallic` 0 (default). The Kenney originals use `metallic = 1`, which darkens and desaturates
  them. With the presets the ground is lit as plain diffuse, so it is noticeably brighter and
  greener than the old teal Kenney grass. Use `brightness` per preset to tone it down.
- Per tile type: GrassGreen and KGrass use contrast 2.0. Mid and Worn use contrast 2.0 / 2.5 and saturation
  1.25 / 1.3; without the extra saturation they quantise to greys. Path presets use flat colour
  with `texel_noise` of about 0.12–0.14.
- The grass texture repeats once per 2 m tile, which matches M_Grass* exactly. That repetition is
  visible over large fields. If it bothers you, try `texture_repeats_per_tile = 0.5` (one texture
  per 2 x 2 tiles). The texel grid is unaffected.

## Regenerate / verify

```
godot --headless --path . -s res://Shaders/environment/tools/build_presets.gd
godot --headless --path . -s res://Shaders/environment/tools/build_preview.gd
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
  --resolution 1280x720 -s res://Shaders/environment/tools/capture_preview.gd
```

Known: in the preview, thin blue slivers show at the open ends of path pieces that have no
neighbour. This is the Kenney mesh topology (open bank faces at tile edges, `cull_back` like the
originals). It is not a shader gap.

## Vending machine screens (`vending_screen.gdshader`)

Additive, unshaded glow for the keypad planes on `resources/Objects/rusted_vending.glb`
(Blender objects `KeypadTop` / `KeypadBottom`). `Scripts/Environment/VendingScreenGlow.gd`
(node `ScreenGlow` in `Scenes/Objects/VendingMachine.tscn`) finds the planes by name, gives each
its own material copy and drives `power` + the `KeypadLight` OmniLight3D with one flicker curve
(hum, stutters, rare blackouts). Tune colour/brightness on the ShaderMaterial and flicker timing on
`ScreenGlow` in the Inspector. Untick `powered` for a dead machine. If you rename the planes in
Blender, update `screen_node_names`.
