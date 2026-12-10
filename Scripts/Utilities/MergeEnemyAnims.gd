# res://Scripts/Utilities/MergeEnemyAnims.gd
@tool
extends EditorScript
class_name MergeEnemyAnims
## Consolidates an enemy's base rigged mesh + textures + per-clip Mixamo GLBs (and any legacy
## `battle_anims.res`) into ONE self-contained multi-animation `.glb`:
##   res://resources/Enemies/<slug>/<slug>.glb
##
## Usage for future enemies:
##   1. Create `res://resources/Enemies/<slug>/`
##   2. Drop Mixamo clip GLBs (`Fight_Idle.glb`, `Run.glb`, `Attack.glb`, `Death.glb`, etc.) in it
##      (optionally alongside `res://resources/Enemies/generated/<slug>_pixel.glb` as the PBR base)
##   3. Run `godot --path . --headless -s res://Scripts/Utilities/BuildEnemyModels.gd`
##   4. Delete the extra clip GLBs once `<slug>/<slug>.glb` is written.

const ENEMIES_DIR: String = "res://resources/Enemies/"
const GENERATED_DIR: String = "res://resources/Enemies/generated/"
const LEGACY_BAKED_FILE: String = "battle_anims.res"

const LOOPING_CLIPS: Array[StringName] = [&"idle", &"fight_idle", &"walk", &"run"]
const LOCOMOTION_CLIPS: Array[StringName] = [&"walk", &"run"]

## Ordered longest/most-specific first so "special_attack" matches before "attack"
## and "fight_idle" matches before "idle".
const CLIP_PREFIX_RULES: Array[Array] = [
	[&"fight_idle", ["fight_idle", "combat_idle"]],
	[&"special_attack", ["special_attack", "skill", "cast"]],
	[&"attack", ["attack", "basic_attack", "slash", "smash", "punch"]],
	[&"battlecry", ["battlecry", "taunt", "roar"]],
	[&"scream", ["scream", "shriek", "howl"]],
	[&"damage", ["damage", "hurt", "hit", "get_hit"]],
	[&"death", ["death", "die", "dead"]],
	[&"stand", ["stand", "crawl_up", "emerge"]],
	[&"run", ["run", "sprint", "charge"]],
	[&"walk", ["walk"]],
	[&"idle", ["idle"]],
]


func _run() -> void:
	merge_all()


static func merge_all() -> int:
	var da: DirAccess = DirAccess.open(ENEMIES_DIR)
	if da == null:
		push_error("MergeEnemyAnims: cannot open %s" % ENEMIES_DIR)
		return 0

	var merged_count: int = 0
	for subdir: String in da.get_directories():
		if subdir in ["generated", "Kenny"] or subdir.begins_with("."):
			continue
		var folder: String = ENEMIES_DIR + subdir + "/"
		if not _has_mergeable_sources(folder, subdir):
			continue
		var out_path: String = merge_enemy_folder(folder, subdir)
		if not out_path.is_empty():
			merged_count += 1
	print("MergeEnemyAnims: merged %d enemy model(s)." % merged_count)
	return merged_count


static func _has_mergeable_sources(folder: String, slug: String) -> bool:
	var da: DirAccess = DirAccess.open(folder)
	if da == null:
		return false
	for fname: String in da.get_files():
		var low: String = fname.to_lower()
		if low == LEGACY_BAKED_FILE:
			return true
		if low.ends_with(".glb") and low != (slug.to_lower() + ".glb"):
			return true
	return false


static func merge_enemy_folder(folder: String, slug: String) -> String:
	var dir: String = folder if folder.ends_with("/") else (folder + "/")
	var target_glb: String = dir + slug + ".glb"
	var base_path: String = _pick_base_model_path(dir, slug, target_glb)
	if base_path.is_empty():
		push_error("MergeEnemyAnims: no base GLB found for '%s' in %s" % [slug, dir])
		return ""

	var base_packed: PackedScene = load(base_path) as PackedScene
	if base_packed == null:
		push_error("MergeEnemyAnims: failed to load base scene %s" % base_path)
		return ""

	var root: Node3D = base_packed.instantiate() as Node3D
	if not is_instance_valid(root):
		return ""
	root.name = slug.to_pascal_case()

	_normalize_cm_rig_if_needed(root)

	var skel: Skeleton3D = root.find_child("Skeleton3D", true, false) as Skeleton3D
	if not is_instance_valid(skel):
		root.free()
		push_error("MergeEnemyAnims: no Skeleton3D in %s" % base_path)
		return ""

	var ap: AnimationPlayer = root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not is_instance_valid(ap):
		ap = AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		root.add_child(ap)

	var ap_root: Node = ap.get_node_or_null(ap.root_node)
	if not is_instance_valid(ap_root):
		ap_root = root
		ap.root_node = ap.get_path_to(root)
	var skel_rel_path: String = str(ap_root.get_path_to(skel))

	var lib := AnimationLibrary.new()

	# 1. Seed from base GLB's own embedded animations (Idle, Walk, Attack, or previously merged clips).
	for lib_name: StringName in ap.get_animation_library_list():
		var src_lib: AnimationLibrary = ap.get_animation_library(lib_name)
		if src_lib == null:
			continue
		for raw_name: StringName in src_lib.get_animation_list():
			var s_name: String = str(raw_name)
			if s_name == "RESET" or "mixamo" in s_name.to_lower():
				continue
			var canonical: StringName = _classify_clip_name(s_name)
			if canonical.is_empty():
				continue
			var src_anim: Animation = src_lib.get_animation(raw_name)
			if is_instance_valid(src_anim):
				_put_clip(lib, canonical, src_anim, skel_rel_path)

	# 2. Merge clips from legacy `battle_anims.res` if present.
	var legacy_res_path: String = dir + LEGACY_BAKED_FILE
	if ResourceLoader.exists(legacy_res_path):
		var baked: AnimationLibrary = load(legacy_res_path) as AnimationLibrary
		if baked != null:
			for b_name: StringName in baked.get_animation_list():
				var b_anim: Animation = baked.get_animation(b_name)
				if is_instance_valid(b_anim):
					_put_clip(lib, b_name, b_anim, skel_rel_path)

	# 3. Merge clips from every source `.glb` in the folder (freshest files win).
	var da: DirAccess = DirAccess.open(dir)
	if da != null:
		var files: PackedStringArray = da.get_files()
		files.sort()
		for fname: String in files:
			if not fname.to_lower().ends_with(".glb"):
				continue
			if fname.to_lower() == (slug.to_lower() + ".glb"):
				continue
			var clip_key: StringName = _classify_clip_name(fname.get_basename())
			if clip_key.is_empty():
				continue
			var extracted: Animation = _extract_primary_clip(dir + fname)
			if is_instance_valid(extracted):
				_put_clip(lib, clip_key, extracted, skel_rel_path)

	# Replace all libraries on AnimationPlayer with the single clean default library.
	var existing_libs: Array[StringName] = []
	for ln: StringName in ap.get_animation_library_list():
		existing_libs.append(ln)
	for ln: StringName in existing_libs:
		ap.remove_animation_library(ln)
	ap.add_animation_library(&"", lib)

	var doc := GLTFDocument.new()
	doc.image_format = "PNG"
	var state := GLTFState.new()
	var append_err: Error = doc.append_from_scene(root, state)
	if append_err != OK:
		root.free()
		push_error("MergeEnemyAnims: GLTFDocument.append_from_scene failed (%d) for %s" % [append_err, slug])
		return ""

	var buffer: PackedByteArray = doc.generate_buffer(state)
	root.free()
	if buffer.is_empty():
		push_error("MergeEnemyAnims: empty GLB buffer generated for %s" % slug)
		return ""

	var out_file: FileAccess = FileAccess.open(target_glb, FileAccess.WRITE)
	if out_file == null:
		push_error("MergeEnemyAnims: cannot open %s for writing" % target_glb)
		return ""
	out_file.store_buffer(buffer)
	out_file.close()
	_ensure_embedded_vram_import_setting(target_glb + ".import")

	var mb: float = float(buffer.size()) / (1024.0 * 1024.0)
	print("MergeEnemyAnims: wrote %s (%.2f MB) with %d clips: %s" % [
		target_glb, mb, lib.get_animation_list().size(), str(lib.get_animation_list())
	])
	return target_glb


static func _pick_base_model_path(dir: String, slug: String, target_glb: String) -> String:
	var pixel_candidate: String = GENERATED_DIR + slug + "_pixel.glb"
	if ResourceLoader.exists(pixel_candidate):
		return pixel_candidate
	if ResourceLoader.exists(target_glb):
		return target_glb
	for fallback: String in ["Fight_Idle.glb", "fight_idle.glb", "Idle.glb", "idle.glb"]:
		if ResourceLoader.exists(dir + fallback):
			return dir + fallback
	return ""


static func _normalize_cm_rig_if_needed(root: Node3D) -> void:
	var skel: Skeleton3D = root.find_child("Skeleton3D", true, false) as Skeleton3D
	if not is_instance_valid(skel) or skel.get_bone_count() <= 0:
		return
	var max_bone_y: float = 0.0
	for i: int in range(skel.get_bone_count()):
		max_bone_y = maxf(max_bone_y, absf(skel.get_bone_global_rest(i).origin.y))
	var parent_n: Node3D = skel.get_parent() as Node3D
	var existing_scale: float = parent_n.scale.y if is_instance_valid(parent_n) else 1.0
	if max_bone_y * existing_scale * skel.scale.y > 15.0:
		var target_node: Node3D = parent_n if is_instance_valid(parent_n) and parent_n != root else skel
		target_node.scale *= 0.01


static func _classify_clip_name(raw: String) -> StringName:
	var clean: String = raw.strip_edges().to_lower().replace(" ", "_").replace("-", "_")
	for entry: Array in CLIP_PREFIX_RULES:
		var key: StringName = entry[0] as StringName
		var tokens: Array = entry[1] as Array
		for tok_var: Variant in tokens:
			var tok: String = str(tok_var)
			if clean == tok or clean.begins_with(tok) or ("_" + tok) in clean or (tok + "_") in clean:
				return key
	return &""


static func _put_clip(lib: AnimationLibrary, clip_key: StringName, anim: Animation, skel_rel_path: String) -> void:
	var dup: Animation = anim.duplicate(true) as Animation
	_remap_skeleton_tracks(dup, skel_rel_path)
	dup.loop_mode = Animation.LOOP_LINEAR if LOOPING_CLIPS.has(clip_key) else Animation.LOOP_NONE
	if LOCOMOTION_CLIPS.has(clip_key):
		_strip_horizontal_root_motion(dup)
	if lib.has_animation(clip_key):
		lib.remove_animation(clip_key)
	lib.add_animation(clip_key, dup)


static func _remap_skeleton_tracks(anim: Animation, skel_rel_path: String) -> void:
	for t: int in range(anim.get_track_count()):
		var np: NodePath = anim.track_get_path(t)
		var sub: String = np.get_concatenated_subnames()
		if sub.is_empty():
			continue
		var node_part: String = np.get_concatenated_names()
		if node_part.ends_with("Skeleton3D") and node_part != skel_rel_path:
			anim.track_set_path(t, NodePath(skel_rel_path + ":" + sub))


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


static func _extract_primary_clip(glb_path: String) -> Animation:
	var packed: PackedScene = load(glb_path) as PackedScene
	if packed == null:
		return null
	var inst: Node = packed.instantiate()
	if not is_instance_valid(inst):
		return null

	var chosen: Animation = null
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if is_instance_valid(ap):
		var names: PackedStringArray = ap.get_animation_list()
		for n: String in names:
			if "mixamo" in n.to_lower():
				chosen = ap.get_animation(n)
				break
		if chosen == null:
			var best_len: float = -1.0
			for n: String in names:
				if n == "RESET":
					continue
				var a: Animation = ap.get_animation(n)
				if is_instance_valid(a) and a.length > best_len:
					best_len = a.length
					chosen = a
	var result: Animation = chosen.duplicate(true) as Animation if is_instance_valid(chosen) else null
	inst.free()
	return result


## Sets `gltf/embedded_image_handling=3` (Embed as BasisU/VRAM) on existing .import sidecars
## so Godot does not extract duplicate loose .png files next to the merged .glb.
static func _ensure_embedded_vram_import_setting(import_path: String) -> void:
	if not FileAccess.file_exists(import_path):
		return
	var text: String = FileAccess.get_file_as_string(import_path)
	if "gltf/embedded_image_handling=1" in text:
		text = text.replace("gltf/embedded_image_handling=1", "gltf/embedded_image_handling=3")
		var f: FileAccess = FileAccess.open(import_path, FileAccess.WRITE)
		if f != null:
			f.store_string(text)
			f.close()
