# Mixamo Enemy Animation Workflow

How we take a rigged enemy mesh + Mixamo animation clips and merge them into a single self-contained `.glb` (`res://resources/Enemies/<slug>/<slug>.glb`) — the pipeline used by `marsh_stalker`, `minotaur`, `savage`, and `oculat_striker`.

---

## Why we do this

- **One `.glb` per enemy**: Keeps VRAM low (one shared texture set instead of 7+ duplicate copies) and avoids loose `*_Material_0_*` PNGs cluttering the repo.
- **In-place locomotion**: Checking **In Place** on Mixamo for `Run` (plus automatic Hips X/Z root-motion stripping in `MergeEnemyAnims.gd`) lets gameplay code control exact movement speed/distance without the animation drifting and snapping back on loop.
- **Standardized clip names**: Both world enemies (`world_enemy.gd`, `enemy.gd`, `RushEnemyController.gd`) and battle visuals (`EnemyVisualManager.gd`) automatically resolve the canonical clip names merged into `<slug>.glb`.

---

## Scripts overview

| Script | Status | Purpose |
|---|---|---|
| `Scripts/Utilities/MergeEnemyAnims.gd` (+ headless runner `Scripts/Utilities/BuildEnemyModels.gd`) | **Current (use this)** | Merges a base rigged mesh + per-clip Mixamo `.glb`s into `res://resources/Enemies/<slug>/<slug>.glb`. |
| `Scripts/Utilities/BakeEnemyAnimPacks.gd` (+ `Scripts/3D/EnemyAnimPackLoader.gd`) | Legacy | Older workflow (`Fight_Idle.glb` + `battle_anims.res` + `battle_anim_dir`). Still supported at runtime and as a merge input, but superseded by single merged `.glb`s. |
| `Scripts/Utilities/model_animation_importer.gd` | Legacy | `EditorScenePostImport` for older Blender single-GLB exports (`Armature|idle`, `Armature|Walk`, etc.). **Not used** for Mixamo packs. |

---

## Preparing Mixamo clips

1. Export each animation from Mixamo (convert `.fbx` → `.glb` in Blender if needed).
2. For **`Run`** (and **`Walk`** if from Mixamo), enable **In Place** on Mixamo before downloading so movement stays aligned with gameplay speed. (`MergeEnemyAnims.gd` also strips horizontal X/Z translation on `Hips` for `walk` and `run` as a safety net.)
3. Create a lowercase `snake_case` folder: `res://resources/Enemies/<slug>/`.
4. Drop the `.glb` clips into that folder using the **Recommended filename** below:

| Recommended filename | Canonical clip name in `<slug>.glb` | Accepted filename keywords | Loops? | Root motion stripped? | Where it plays |
|---|---|---|---|---|---|
| `Fight_Idle.glb` | `fight_idle` | `fight_idle`, `combat_idle`, `battle_idle` (also without `_`) | Yes | No | Primary idle in battle & world |
| `Idle.glb` | `idle` | `idle` | Yes | No | Fallback idle (often already on the Meshy base) |
| `Walk.glb` | `walk` | `walk` | Yes | Yes (Hips X/Z) | World patrol walk (often already on the Meshy base) |
| `Run.glb` | `run` | `run`, `sprint`, `charge` | Yes | Yes (Hips X/Z) | World chase / sprint (use **In Place** on Mixamo) |
| `Attack.glb` | `attack` | `attack`, `basic_attack`, `slash`, `smash`, `punch` | No | No | Battle basic attack & rush attack |
| `Special_Attack.glb` | `special_attack` | `special_attack`, `specialattack`, `skill`, `cast` | No | No | Battle skill/spell attack (falls back to `attack`) |
| `Damage.glb` | `damage` | `damage`, `hurt`, `hit`, `get_hit` | No | No | Battle hit reaction |
| `Death.glb` | `death` | `death`, `die`, `dead` | No | No | Battle death (Victory popup waits for it) |
| `Biting.glb` | `feed` | `feed`, `bite`, `biting`, `eating` | No | No | World only: feeding on the ground between strolls (`enable_feed_wander` on `world_enemy.gd`) |
| `Battlecry.glb` | `battlecry` | `battlecry`, `taunt`, `roar` | No | No | World aggro roar, battle low-HP/taunt, rush taunt |
| `Scream.glb` | `scream` | `scream`, `shriek`, `howl` | No | No | Optional fallback roar if `battlecry` is absent |
| `Stand.glb` | `stand` | `stand`, `crawl_up`, `emerge` | No | No | Optional ground-emerge / stand-up clip (`RushEnemyController`) |

### Core vs. optional clips

- **Core Mixamo clips**: `Fight_Idle.glb`, `Run.glb`, `Attack.glb`, `Special_Attack.glb`, `Damage.glb`, `Death.glb`, `Battlecry.glb`.
- **Optional clips**: `Idle.glb` and `Walk.glb` (Meshy base GLBs like `savage_pixel.glb` usually already embed `Idle` and a walk clip, which `MergeEnemyAnims.gd` seeds automatically), `Stand.glb` (nice to have for ground-emerge / ambush enemies via `RushEnemyController`), `Biting.glb` (roaming enemies that stop to feed), and `Scream.glb`.

### How the base mesh is chosen

`MergeEnemyAnims.gd` picks the base model (mesh + textures + skeleton) in this priority order:

1. `res://resources/Enemies/generated/<slug>_pixel.glb` (if it exists — any non-Mixamo clips embedded on it like `Idle` or `Walk` are seeded first, then overwritten by any matching clip `.glb` in the enemy folder).
2. Existing `res://resources/Enemies/<slug>/<slug>.glb` (lets you drop a single fixed/new clip into an existing enemy folder and re-merge). Skipped when it has no skeleton, such as a plain export of the unrigged mesh; the clip `.glb` below then supplies mesh and rig.
3. Fallback inside the folder: `Fight_Idle.glb`, `fight_idle.glb`, `Idle.glb`, or `idle.glb`.

### Automatic processing during merge

- **Case-insensitive matching**: Spaces and hyphens (`-`) are normalized to `_`. More specific rules match first (`Fight_Idle.glb` → `fight_idle` before `idle`; `Special_Attack.glb` → `special_attack` before `attack`).
- **Clip selection**: Prefers an animation whose name contains `mixamo` (e.g. `mixamo_com`), falling back to the longest non-`RESET` clip.
- **Scale normalization**: Automatically scales cm-authored Mixamo rigs (bone height > 15 m) by `0.01`.
- **Track remapping**: Remaps skeleton bone paths to the base model's `Skeleton3D`.
- **Mixamo auto-rig retargeting**: If you let Mixamo rig the mesh itself, its clips use `mixamorig:*` bones that the Meshy base does not have. The merger detects this and rebuilds each clip on the base skeleton (`_retarget_mixamo_clip`), correcting for size too. It needs the same mesh in the same rest pose in both files. Finger motion is dropped, because the base rig has no finger bones. When the base itself has the Mixamo rig (`dread_golem`), clips are copied as they are, fingers included.
- **Root motion**: Locks horizontal X/Z translation on `Hips` for `walk` and `run`, unless the clip already ends where it began. In-place clips keep their sway, or the feet would skate. A `walk` or `run` that plays well away from the model's centre is slid back over the rest pose.

---

## Step-by-step build & cleanup

1. **Drop your `.glb` clips** into `res://resources/Enemies/<slug>/` (and keep the textured base at `res://resources/Enemies/generated/<slug>_pixel.glb` if using one).
2. **Import the new `.glb`s in Godot** so `ResourceLoader` can read them:
   ```bash
   /Applications/Godot.app/Contents/MacOS/Godot --path . --headless --import
   ```
   *(Or open the Godot Editor and let it scan the folder.)*
3. **Run the merger**:
   ```bash
   /Applications/Godot.app/Contents/MacOS/Godot --path . --headless -s res://Scripts/Utilities/BuildEnemyModels.gd
   ```
   One enemy only, with textures shrunk to at most 512 px (use this when the source textures are 2048):
   ```bash
   /Applications/Godot.app/Contents/MacOS/Godot --path . --headless -s res://Scripts/Utilities/BuildEnemyModels.gd -- dread_golem 512
   ```
   *(Or open `Scripts/Utilities/MergeEnemyAnims.gd` in the Godot Script Editor and run **File → Run** / `Cmd+Shift+X`.)*
4. **Verify the console output**, e.g.:
   ```text
   MergeEnemyAnims: wrote res://resources/Enemies/savage/savage.glb (3.34 MB) with 10 clips: [&"attack", &"battlecry", &"damage", &"death", &"fight_idle", &"idle", &"run", &"special_attack", &"stand", &"walk"]
   ```
5. **Clean up temporary files** in `res://resources/Enemies/<slug>/`:
   - Delete the individual source clip `.glb`s and their `.glb.import` sidecars.
   - Delete any loose `*_Material_0_*` textures (`.png`/`.jpg` + `.import`) Godot extracted when importing those clip `.glb`s.
   - Only `<slug>.glb` should remain.
6. **Import `<slug>.glb` cleanly without loose PNGs**:
   - Run `--headless --import` (or let the editor import `<slug>.glb`).
   - Check `<slug>.glb.import`: if `gltf/embedded_image_handling=1`, change it to `gltf/embedded_image_handling=2`, delete any loose `<slug>_*.png` + `.import` files that were extracted, and re-run `--headless --import`.
   - Final folder should contain **only** `<slug>.glb` and `<slug>.glb.import`.
7. **Wire up the enemy data**:
   - In `Data/Enemies.csv`, set `model_path` to `res://resources/Enemies/<slug>/<slug>.glb` and leave `battle_anim_dir` **blank**.
   - Standard Mixamo battle settings: `hit_reaction=AUTO`, `vertical_offset=-0.85`, `combat_yaw_offset_degrees=180`, `model_scale=1.15–1.5`.
   - Update any matching `.tres` in `Data/Enemies/` (or run `Scripts/Utilities/EnemyCompiler.gd`) and any world enemy `.tscn` in `Scenes/Enemies/`.

### Redoing / fixing a clip later

If you mislabel a clip or want to swap/add one:
- Drop the corrected `.glb` clip(s) into `res://resources/Enemies/<slug>/` (either alongside the existing `<slug>.glb`, or by removing `<slug>.glb` first for a full clean rebuild from `generated/<slug>_pixel.glb` + all clips).
- Repeat steps 2–6 above.

---

## Reference examples in the repo

| Enemy | File | Embedded clips |
|---|---|---|
| `marsh_stalker` | `res://resources/Enemies/marsh_stalker/marsh_stalker.glb` | `attack`, `battlecry`, `damage`, `death`, `fight_idle`, `idle`, `run`, `scream`, `special_attack`, `stand`, `walk` (11) |
| `minotaur` | `res://resources/Enemies/minotaur/minotaur.glb` | `attack`, `battlecry`, `damage`, `death`, `fight_idle`, `idle`, `run`, `special_attack`, `walk` (9) |
| `savage` | `res://resources/Enemies/savage/savage.glb` | `attack`, `battlecry`, `damage`, `death`, `fight_idle`, `idle`, `run`, `special_attack`, `stand`, `walk` (10) |
| `oculat_striker` | `res://resources/Enemies/oculat_striker/oculat_striker.glb` | `attack`, `battlecry`, `damage`, `death`, `fight_idle`, `idle`, `run`, `special_attack`, `stand`, `walk` (10). Clips retargeted from Mixamo's own rig; `walk` comes from the Meshy base |
| `dread_golem` | `res://resources/Enemies/dread_golem/dread_golem.glb` | `attack`, `battlecry`, `damage`, `death`, `feed`, `fight_idle`, `idle`, `run`, `special_attack`, `walk` (10). Mixamo's own rig, seven materials, 512 px textures |
| `cyber_lich` | `res://resources/Enemies/cyber_lich/cyber_lich.glb` | `attack`, `battlecry`, `damage`, `death`, `fight_idle`, `idle`, `run`, `special_attack`, `walk` (9). Mixamo's own rig, 1024 px textures; the metal/roughness map lost in the FBX trip was put back after merging. The green **Arc Lich** is this same file with `custom_material` `resources/Enemies/Kenny/Materials/en_arc_lich_mat.tres` (`arc_lich_*` textures beside the glb) |
