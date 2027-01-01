# res://Scripts/3D/EnemyAnimPackLoader.gd
class_name EnemyAnimPackLoader
extends RefCounted

## Reusable loader for Mixamo multi-GLB battle animation packs.
## Drop a folder containing:
##   Fight_Idle.glb, Attack.glb, Special_Attack.glb, Damage.glb, Death.glb, Battlecry.glb
## and point EnemyData.battle_anim_dir (Enemies.csv column `battle_anim_dir`) at that folder.
##
## Texture / VRAM optimization:
##   Only Fight_Idle.glb is kept as the live skinned mesh (1 shared texture set in VRAM).
##   The other 5 GLBs are instantiated once to harvest their Animation tracks into a cached
##   AnimationLibrary and immediately freed, so duplicate materials/textures are never kept.

const CLIP_FILES: Dictionary = {
	&"fight_idle": ["Fight_Idle.glb", "fight_idle.glb", "Idle.glb", "idle.glb"],
	&"run": ["Run.glb", "run.glb", "Sprint.glb", "sprint.glb"],
	&"attack": ["Attack.glb", "attack.glb", "Basic_Attack.glb", "basic_attack.glb"],
	&"special_attack": ["Special_Attack.glb", "special_attack.glb", "Skill.glb", "skill.glb", "Cast.glb", "cast.glb"],
	&"damage": ["Damage.glb", "damage.glb", "Hit.glb", "hit.glb", "Hurt.glb", "hurt.glb"],
	&"death": ["Death.glb", "death.glb", "Die.glb", "die.glb"],
	&"battlecry": ["Battlecry.glb", "battlecry.glb", "Taunt.glb", "taunt.glb"],
	## Optional one-shot entrance clip (e.g. crawling / standing up out of the ground).
	&"stand": ["Stand.glb", "stand.glb", "Stand_Up.glb", "stand_up.glb"],
}

const LOOPING_CLIPS: Array[StringName] = [&"fight_idle", &"run"]

const LIB_NAME: StringName = &"mixamo_pack"
const BAKED_LIB_FILE: String = "battle_anims.res"
## How far past the rest pose the cull box reaches, as a share of body height.
const CULL_REACH: float = 0.5

## Cache: normalized dir path -> AnimationLibrary (built once per enemy type per session)
static var _library_cache: Dictionary = {}
## Cache: normalized dir path -> PackedScene (base Fight_Idle scene)
static var _base_scene_cache: Dictionary = {}


static func has_pack(anim_dir: String) -> bool:
	var dir: String = _normalize_dir(anim_dir)
	if dir.is_empty():
		return false
	return not _find_clip_path(dir, &"fight_idle").is_empty()


## Instantiates the base Fight_Idle model and attaches the unified AnimationLibrary
## containing fight_idle, attack, special_attack, damage, death, and battlecry.
static func instantiate_battle_model(anim_dir: String) -> Node3D:
	var dir: String = _normalize_dir(anim_dir)
	if dir.is_empty():
		return null

	var base_scene: PackedScene = _get_base_scene(dir)
	if base_scene == null:
		return null

	var root: Node3D = base_scene.instantiate() as Node3D
	if not is_instance_valid(root):
		return null

	var anim_player: AnimationPlayer = root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not is_instance_valid(anim_player):
		anim_player = AnimationPlayer.new()
		anim_player.name = "AnimationPlayer"
		root.add_child(anim_player)

	var lib: AnimationLibrary = _get_or_build_library(dir)
	if lib != null:
		if anim_player.has_animation_library(LIB_NAME):
			anim_player.remove_animation_library(LIB_NAME)
		anim_player.add_animation_library(LIB_NAME, lib)

	_normalize_mixamo_scale(root)
	return root


## Mixamo FBX->GLB exports often leave RootNode at scale (1,1,1) while the Skeleton3D
## bone rest poses and animations are in centimeters (100x too large -> enemy renders 170m tall
## above the camera). Detect cm-scale skeletons automatically and scale RootNode to 0.01,
## matching the Meshy pixel GLBs (Armature.scale = 0.01), while preserving frustum culling bounds.
static func _normalize_mixamo_scale(root: Node3D) -> void:
	var skel: Skeleton3D = root.find_child("Skeleton3D", true, false) as Skeleton3D
	if not is_instance_valid(skel) or skel.get_bone_count() <= 0:
		return

	var max_bone_y: float = 0.0
	for i: int in range(skel.get_bone_count()):
		max_bone_y = maxf(max_bone_y, absf(skel.get_bone_global_rest(i).origin.y))

	# Check effective world scale already applied to the skeleton
	var parent_n: Node3D = skel.get_parent() as Node3D
	var existing_scale: float = parent_n.scale.y if is_instance_valid(parent_n) else 1.0
	var effective_height: float = max_bone_y * existing_scale * skel.scale.y

	if effective_height > 15.0:
		var target_node: Node3D = parent_n if is_instance_valid(parent_n) and parent_n != root else skel
		target_node.scale *= 0.01

	ensure_skinned_cull_bounds(root)


## Ensures cm-authored rigs under a 0.01-scaled Armature expand their MeshInstance3D cull bounds
## so Godot's frustum culler sees the full skinned body size instead of a 2cm unskinned AABB.
static func ensure_skinned_cull_bounds(root: Node3D) -> void:
	if not is_instance_valid(root):
		return
	var skel: Skeleton3D = root.find_child("Skeleton3D", true, false) as Skeleton3D
	if not is_instance_valid(skel) or skel.get_bone_count() <= 0:
		return
	var max_bone_y: float = 0.0
	for i: int in range(skel.get_bone_count()):
		max_bone_y = maxf(max_bone_y, absf(skel.get_bone_global_rest(i).origin.y))
	var parent_n: Node3D = skel.get_parent() as Node3D
	var parent_scale: float = parent_n.scale.y if is_instance_valid(parent_n) else 1.0
	if max_bone_y > 15.0 and parent_scale <= 0.05:
		for child: Node in skel.get_children():
			if child is MeshInstance3D:
				var mi: MeshInstance3D = child as MeshInstance3D
				var base_aabb: AABB = mi.get_aabb()
				if base_aabb.size != Vector3.ZERO and base_aabb.size.y < 10.0:
					var body: AABB = skinned_rest_aabb(mi, skel)
					if body.size == Vector3.ZERO:
						body = AABB(base_aabb.position * 100.0, base_aabb.size * 100.0)
					# Clips lunge and drop well outside the rest pose.
					mi.custom_aabb = body.grow(body.size.y * CULL_REACH)
				mi.extra_cull_margin = maxf(mi.extra_cull_margin, 4.0)


## Body bounds at rest, in skeleton space. A skinned mesh is placed by its bones, not by its own
## node, and may be stored lying down (Mixamo rigs) or in another unit.
static func skinned_rest_aabb(mesh_inst: MeshInstance3D, skel: Skeleton3D) -> AABB:
	if mesh_inst.skin == null or mesh_inst.skin.get_bind_count() == 0:
		return AABB()
	var bone: int = skel.find_bone(mesh_inst.skin.get_bind_name(0))
	if bone < 0:
		bone = mesh_inst.skin.get_bind_bone(0)
	if bone < 0:
		return AABB()
	return skel.get_bone_global_rest(bone) * mesh_inst.skin.get_bind_pose(0) * mesh_inst.get_aabb()


static func _get_base_scene(dir: String) -> PackedScene:
	if _base_scene_cache.has(dir):
		return _base_scene_cache[dir] as PackedScene
	var base_path: String = _find_clip_path(dir, &"fight_idle")
	if base_path.is_empty():
		return null
	var packed: PackedScene = load(base_path) as PackedScene
	if packed != null:
		_base_scene_cache[dir] = packed
	return packed


static func _get_or_build_library(dir: String) -> AnimationLibrary:
	if _library_cache.has(dir):
		return _library_cache[dir] as AnimationLibrary

	# Fast path: use pre-baked compressed AnimationLibrary (~140 KB) so the 5 extra GLBs aren't needed!
	var baked_path: String = dir + BAKED_LIB_FILE
	if ResourceLoader.exists(baked_path):
		var baked: AnimationLibrary = load(baked_path) as AnimationLibrary
		if baked != null:
			_library_cache[dir] = baked
			return baked

	var lib := AnimationLibrary.new()
	for clip_key: StringName in CLIP_FILES.keys():
		var clip_path: String = _find_clip_path(dir, clip_key)
		if clip_path.is_empty():
			continue
		var anim: Animation = _extract_primary_animation(clip_path)
		if anim == null:
			continue
		var dup: Animation = anim.duplicate(true) as Animation
		dup.loop_mode = Animation.LOOP_LINEAR if LOOPING_CLIPS.has(clip_key) else Animation.LOOP_NONE
		if clip_key == &"run":
			_strip_horizontal_root_motion(dup)
		lib.add_animation(clip_key, dup)

	_library_cache[dir] = lib
	return lib


## Bakes all Mixamo GLBs in `anim_dir` into a single compressed `battle_anims.res` AnimationLibrary.
## Merges with any existing `battle_anims.res` so adding a new clip (like Run.glb) preserves
## already-baked clips even after their source GLBs have been deleted!
static func bake_pack(anim_dir: String) -> String:
	var dir: String = _normalize_dir(anim_dir)
	if dir.is_empty():
		return ""
	_library_cache.erase(dir)
	var out_path: String = dir + BAKED_LIB_FILE
	var lib := AnimationLibrary.new()
	if ResourceLoader.exists(out_path):
		var existing: AnimationLibrary = ResourceLoader.load(out_path, "", ResourceLoader.CACHE_MODE_REPLACE) as AnimationLibrary
		if existing != null:
			for existing_name: StringName in existing.get_animation_list():
				var ea: Animation = existing.get_animation(existing_name)
				if is_instance_valid(ea):
					var edup: Animation = ea.duplicate(true) as Animation
					edup.loop_mode = Animation.LOOP_LINEAR if LOOPING_CLIPS.has(existing_name) else Animation.LOOP_NONE
					if existing_name == &"run":
						_strip_horizontal_root_motion(edup)
					lib.add_animation(existing_name, edup)
	for clip_key: StringName in CLIP_FILES.keys():
		var clip_path: String = _find_clip_path(dir, clip_key)
		if clip_path.is_empty():
			continue
		var anim: Animation = _extract_primary_animation(clip_path)
		if anim == null:
			continue
		var dup: Animation = anim.duplicate(true) as Animation
		dup.loop_mode = Animation.LOOP_LINEAR if LOOPING_CLIPS.has(clip_key) else Animation.LOOP_NONE
		if clip_key == &"run":
			_strip_horizontal_root_motion(dup)
		if lib.has_animation(clip_key):
			lib.remove_animation(clip_key)
		lib.add_animation(clip_key, dup)
	var err: Error = ResourceSaver.save(lib, out_path, ResourceSaver.FLAG_COMPRESS)
	if err == OK:
		_library_cache[dir] = lib
		return out_path
	push_error("EnemyAnimPackLoader: failed to save %s (err %d)" % [out_path, err])
	return ""


## Locks horizontal X/Z translation on the Hips bone for locomotion clips (e.g. Run)
## so non-in-place Mixamo exports don't drift ahead of the world node and snap back on loop.
static func _strip_horizontal_root_motion(anim: Animation) -> void:
	for t: int in range(anim.get_track_count()):
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		if not ("Hips" in str(anim.track_get_path(t))):
			continue
		var key_count: int = anim.track_get_key_count(t)
		if key_count <= 0:
			continue
		var anchor: Vector3 = anim.track_get_key_value(t, 0)
		for k: int in range(key_count):
			var pos: Vector3 = anim.track_get_key_value(t, k)
			anim.track_set_key_value(t, k, Vector3(anchor.x, pos.y, anchor.z))


static func _extract_primary_animation(glb_path: String) -> Animation:
	var packed: PackedScene = load(glb_path) as PackedScene
	if packed == null:
		return null
	var temp: Node = packed.instantiate()
	if not is_instance_valid(temp):
		return null

	var result: Animation = null
	var ap: AnimationPlayer = temp.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if is_instance_valid(ap):
		var names: PackedStringArray = ap.get_animation_list()
		# 1. Prefer Mixamo's exported clip ("mixamo_com") so leftover Idle clips in the GLB aren't picked
		for n: String in names:
			if "mixamo" in n.to_lower():
				result = ap.get_animation(n)
				break
		# 2. Fallback: longest non-RESET clip
		if result == null:
			var best_len: float = -1.0
			for n: String in names:
				if n == "RESET":
					continue
				var a: Animation = ap.get_animation(n)
				if is_instance_valid(a) and a.length > best_len:
					best_len = a.length
					result = a
		if result == null and names.size() > 0:
			result = ap.get_animation(names[0])

	temp.free()
	return result


static func _find_clip_path(dir: String, clip_key: StringName) -> String:
	var candidates: Array = CLIP_FILES.get(clip_key, [])
	for fname in candidates:
		var full: String = dir + str(fname)
		if ResourceLoader.exists(full):
			return full
	return ""


static func _normalize_dir(anim_dir: String) -> String:
	var s: String = anim_dir.strip_edges()
	if s.is_empty():
		return ""
	return s if s.ends_with("/") else s + "/"
