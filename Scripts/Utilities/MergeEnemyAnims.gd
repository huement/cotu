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
## Hips may end this far from where they began (share of hip height) and still count as in place.
const IN_PLACE_DRIFT: float = 0.03
## Walk and run clips that start further than this from the rest pose (share of hip height) get centred.
const OFF_CENTER_LIMIT: float = 0.3

## Ordered longest/most-specific first so "special_attack" matches before "attack"
## and "fight_idle" matches before "idle".
const CLIP_PREFIX_RULES: Array[Array] = [
	[&"fight_idle", ["fight_idle", "combat_idle", "battle_idle", "fightidle", "combatidle", "battleidle"]],
	[&"special_attack", ["special_attack", "specialattack", "skill", "cast"]],
	[&"attack", ["attack", "basic_attack", "slash", "smash", "punch"]],
	# Not plain "eat": it would also catch "Great_Sword_Run".
	[&"feed", ["feed", "biting", "bite", "eating"]],
	[&"battlecry", ["battlecry", "taunt", "roar"]],
	[&"scream", ["scream", "shriek", "howl"]],
	[&"damage", ["damage", "hurt", "hit", "get_hit"]],
	[&"death", ["death", "die", "dead"]],
	[&"stand", ["stand", "crawl_up", "emerge"]],
	[&"run", ["run", "sprint", "charge"]],
	[&"walk", ["walk"]],
	[&"idle", ["idle"]],
]

## Mixamo's auto-rigger builds its own `mixamorig:*` skeleton instead of keeping the Meshy one.
## Bones not listed here share a name once the prefix is stripped (Hips, LeftArm, RightFoot, ...).
## Meshy counts its spine downwards: Spine02 is the bone just above the hips.
const MIXAMO_BONE_PREFIX: String = "mixamorig"
const MIXAMO_TO_BASE_BONES: Dictionary[String, String] = {
	"Spine": "Spine02",
	"Spine1": "Spine01",
	"Spine2": "Spine",
	"Neck": "neck",
}
const RETARGET_FPS: float = 30.0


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


## [param max_texture_size] shrinks bigger textures to that many pixels (0 = keep them as they are).
static func merge_enemy_folder(folder: String, slug: String, max_texture_size: int = 0) -> String:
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
			var extracted: Animation = _extract_primary_clip(dir + fname, root)
			if is_instance_valid(extracted):
				_put_clip(lib, clip_key, extracted, skel_rel_path)

	var hips: int = skel.find_bone("Hips")
	if hips >= 0:
		for clip: StringName in LOCOMOTION_CLIPS:
			if lib.has_animation(clip):
				_center_on_rest(lib.get_animation(clip), skel.get_bone_rest(hips).origin)

	# Replace all libraries on AnimationPlayer with the single clean default library.
	var existing_libs: Array[StringName] = []
	for ln: StringName in ap.get_animation_library_list():
		existing_libs.append(ln)
	for ln: StringName in existing_libs:
		ap.remove_animation_library(ln)
	ap.add_animation_library(&"", lib)

	if max_texture_size > 0:
		_shrink_textures(root, max_texture_size)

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
	# A static export without bones cannot carry clips, so a clip GLB supplies mesh and rig instead.
	if ResourceLoader.exists(target_glb) and _has_skeleton(target_glb):
		return target_glb
	for fallback: String in ["Fight_Idle.glb", "fight_idle.glb", "Idle.glb", "idle.glb"]:
		if ResourceLoader.exists(dir + fallback):
			return dir + fallback
	return ""


static func _has_skeleton(glb_path: String) -> bool:
	var packed: PackedScene = load(glb_path) as PackedScene
	if packed == null:
		return false
	var inst: Node = packed.instantiate()
	var found: bool = is_instance_valid(inst.find_child("Skeleton3D", true, false))
	inst.free()
	return found


static func _shrink_textures(root: Node, max_size: int) -> void:
	var done: Dictionary[Texture2D, Texture2D] = {}
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for surface: int in range(mesh.get_surface_count()):
			var mat: BaseMaterial3D = mesh.surface_get_material(surface) as BaseMaterial3D
			if mat == null:
				continue
			for param: int in range(BaseMaterial3D.TEXTURE_MAX):
				var tex: Texture2D = mat.get_texture(param)
				if tex == null or maxi(tex.get_width(), tex.get_height()) <= max_size:
					continue
				if not done.has(tex):
					var image: Image = tex.get_image()
					if image.is_compressed():
						image.decompress()
					image.clear_mipmaps()
					var ratio: float = float(max_size) / float(maxi(image.get_width(), image.get_height()))
					image.resize(roundi(image.get_width() * ratio), roundi(image.get_height() * ratio), Image.INTERPOLATE_LANCZOS)
					var small: ImageTexture = ImageTexture.create_from_image(image)
					small.resource_name = tex.resource_name
					done[tex] = small
				mat.set_texture(param, done[tex])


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
		# Already in place: the hips end where they began. Their sway keeps the feet planted.
		var drift: Vector3 = (anim.track_get_key_value(t, key_count - 1) as Vector3) - anchor
		if Vector2(drift.x, drift.z).length() < absf(anchor.y) * IN_PLACE_DRIFT:
			continue
		for k: int in range(key_count):
			var pos: Vector3 = anim.track_get_key_value(t, k)
			anim.track_set_key_value(t, k, Vector3(anchor.x, pos.y, anchor.z))


## Some clips play well away from the model's own centre (the savage's run was 1 m ahead of it). The body then
## jumps when the clip starts and swings sideways on every turn, so slide those back over the rest pose.
static func _center_on_rest(anim: Animation, rest_hips: Vector3) -> void:
	for t: int in range(anim.get_track_count()):
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D or not ("Hips" in str(anim.track_get_path(t))):
			continue
		if anim.track_get_key_count(t) == 0:
			continue
		var first: Vector3 = anim.track_get_key_value(t, 0)
		var shift := Vector3(rest_hips.x - first.x, 0.0, rest_hips.z - first.z)
		if shift.length() < absf(rest_hips.y) * OFF_CENTER_LIMIT:
			continue
		for k: int in range(anim.track_get_key_count(t)):
			anim.track_set_key_value(t, k, (anim.track_get_key_value(t, k) as Vector3) + shift)


static func _extract_primary_clip(glb_path: String, base_root: Node3D) -> Animation:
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
	var result: Animation = null
	if is_instance_valid(chosen):
		result = _retarget_mixamo_clip(chosen, inst, base_root) if _is_mixamo_rig(inst) and not _is_mixamo_rig(base_root) else chosen.duplicate(true) as Animation
	inst.free()
	return result


static func _is_mixamo_rig(root: Node) -> bool:
	var skel: Skeleton3D = root.find_child("Skeleton3D", true, false) as Skeleton3D
	if not is_instance_valid(skel):
		return false
	for i: int in range(skel.get_bone_count()):
		if skel.get_bone_name(i).begins_with(MIXAMO_BONE_PREFIX):
			return true
	return false


## Rebuilds a clip made for Mixamo's own auto-rigged skeleton on the base model's skeleton.
## Both rigs must wrap the same mesh in the same rest pose (upload the unposed base to Mixamo).
## Each bone copies how far its Mixamo twin turned away from rest; only the hips also move.
static func _retarget_mixamo_clip(src_anim: Animation, src_root: Node, base_root: Node3D) -> Animation:
	var src_skel: Skeleton3D = src_root.find_child("Skeleton3D", true, false) as Skeleton3D
	var dst_skel: Skeleton3D = base_root.find_child("Skeleton3D", true, false) as Skeleton3D
	var src_bounds: AABB = _rest_mesh_bounds(src_root, src_skel)
	var dst_bounds: AABB = _rest_mesh_bounds(base_root, dst_skel)
	if src_bounds.size.y <= 0.0 or dst_bounds.size.y <= 0.0:
		push_error("MergeEnemyAnims: cannot retarget '%s', no skinned mesh to measure" % src_root.name)
		return null
	var unit_scale: float = dst_bounds.size.y / src_bounds.size.y

	# base bone index -> Mixamo bone index
	var twins: Dictionary[int, int] = {}
	for i: int in range(src_skel.get_bone_count()):
		var src_name: String = src_skel.get_bone_name(i)
		if not src_name.begins_with(MIXAMO_BONE_PREFIX) or "$AssimpFbx$" in src_name:
			continue
		var short_name: String = src_name.trim_prefix(MIXAMO_BONE_PREFIX).lstrip(":_")
		var dst_idx: int = dst_skel.find_bone(MIXAMO_TO_BASE_BONES.get(short_name, short_name))
		if dst_idx >= 0:
			twins[dst_idx] = i
	var hips: int = dst_skel.find_bone("Hips")
	if hips < 0 or not twins.has(hips):
		push_error("MergeEnemyAnims: cannot retarget '%s', no matching Hips bone" % src_root.name)
		return null

	# The two riggers place the hip joint at slightly different spots inside the same body.
	var hip_offset: Vector3 = (dst_skel.get_bone_global_rest(hips).origin - dst_bounds.get_center()) \
			- (src_skel.get_bone_global_rest(twins[hips]).origin - src_bounds.get_center()) * unit_scale

	var out := Animation.new()
	out.length = src_anim.length
	var skel_path: String = str(base_root.get_path_to(dst_skel))
	var rot_tracks: Dictionary[int, int] = {}
	for dst_idx: int in twins:
		var track: int = out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(track, NodePath(skel_path + ":" + dst_skel.get_bone_name(dst_idx)))
		rot_tracks[dst_idx] = track
	var pos_track: int = out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pos_track, NodePath(skel_path + ":Hips"))

	var frame_count: int = roundi(src_anim.length * RETARGET_FPS)
	for frame: int in range(frame_count + 1):
		var time: float = minf(float(frame) / RETARGET_FPS, src_anim.length)
		_pose_skeleton(src_skel, src_anim, time)
		var dst_globals: Dictionary[int, Quaternion] = {}
		for dst_idx: int in twins:
			var src_rest: Quaternion = src_skel.get_bone_global_rest(twins[dst_idx]).basis.get_rotation_quaternion()
			var src_pose: Quaternion = _global_pose(src_skel, twins[dst_idx]).basis.get_rotation_quaternion()
			var turned: Quaternion = src_pose * src_rest.inverse()
			dst_globals[dst_idx] = turned * dst_skel.get_bone_global_rest(dst_idx).basis.get_rotation_quaternion()
			if dst_idx == hips:
				var hips_pos: Vector3 = _global_pose(src_skel, twins[hips]).origin * unit_scale + turned * hip_offset
				out.position_track_insert_key(pos_track, time, hips_pos)
		for dst_idx: int in twins:
			var parent_rot: Quaternion = _base_global_rotation(dst_skel, dst_skel.get_bone_parent(dst_idx), dst_globals)
			out.rotation_track_insert_key(rot_tracks[dst_idx], time, (parent_rot.inverse() * dst_globals[dst_idx]).normalized())
	return out


## Skinned mesh bounds in skeleton space at rest, whatever axis or unit the mesh was stored in.
static func _rest_mesh_bounds(root: Node, skel: Skeleton3D) -> AABB:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst: MeshInstance3D = node as MeshInstance3D
		if mesh_inst.skin == null or mesh_inst.skin.get_bind_count() == 0:
			continue
		var bone: int = skel.find_bone(mesh_inst.skin.get_bind_name(0))
		if bone < 0:
			bone = mesh_inst.skin.get_bind_bone(0)
		if bone >= 0:
			return skel.get_bone_global_rest(bone) * mesh_inst.skin.get_bind_pose(0) * mesh_inst.get_aabb()
	return AABB()


static func _pose_skeleton(skel: Skeleton3D, anim: Animation, time: float) -> void:
	skel.reset_bone_poses()
	for t: int in range(anim.get_track_count()):
		var bone: int = skel.find_bone(anim.track_get_path(t).get_concatenated_subnames())
		if bone < 0:
			continue
		match anim.track_get_type(t):
			Animation.TYPE_POSITION_3D:
				skel.set_bone_pose_position(bone, anim.position_track_interpolate(t, time))
			Animation.TYPE_ROTATION_3D:
				skel.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(t, time))


## Skeleton3D only refreshes its cached global poses inside the scene tree, so walk the parents.
static func _global_pose(skel: Skeleton3D, bone: int) -> Transform3D:
	var pose: Transform3D = skel.get_bone_pose(bone)
	var parent: int = skel.get_bone_parent(bone)
	while parent >= 0:
		pose = skel.get_bone_pose(parent) * pose
		parent = skel.get_bone_parent(parent)
	return pose


## Bones without a Mixamo twin keep their rest rotation relative to their parent.
static func _base_global_rotation(skel: Skeleton3D, bone: int, solved: Dictionary[int, Quaternion]) -> Quaternion:
	if bone < 0:
		return Quaternion.IDENTITY
	if solved.has(bone):
		return solved[bone]
	return _base_global_rotation(skel, skel.get_bone_parent(bone), solved) * skel.get_bone_rest(bone).basis.get_rotation_quaternion()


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
