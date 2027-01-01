# res://Scripts/3D/EnemyHitReaction.gd
extends RefCounted
## Code-driven "enemy got hit" feedback for any 3D model: one white flash, plus a short shake.
## Used by EnemyVisualManager for every battle model that has no VisualJuice node of its own
## (blobs / tentacles / lake monster already flash and shake themselves).
##
##   flash(node)  - white overlay on every mesh, fading out once.
##   shake(node)  - quick sideways jitter that settles back exactly where it started.
##   collapse(node) - death for models with no death clip: flash, squash flat, sink.
##
## Both are safe to call again mid-reaction (the old one is replaced) and safe against the
## battle layout moving the model while it shakes (the shake only adds / removes its own offset).

const _COMBAT_FX_SHADER_PATH: String = "res://Shaders/enemy_combat_fx.gdshader"
const FLASH_COLOR: Color = Color(1.0, 1.0, 1.0, 0.85)
const FLASH_TIME: float = 0.22
const SHAKE_TIME: float = 0.3
## Sideways travel in metres (models are ~0.4 scale, a few metres from the camera).
const SHAKE_STRENGTH: float = 0.09
const SHAKE_STEPS: int = 6

## Code death for models with no death clip: B&W strobe flash, then shrink and sink.
const DEATH_TIME: float = 0.55
const DEATH_SINK: float = 0.35

const _META_FLASH_TWEEN: StringName = &"_hit_flash_tween"
const _META_FLASH_MESHES: StringName = &"_hit_flash_meshes"
const _META_CHARGING: StringName = &"_combat_fx_charging"
const _META_SHAKE_TWEEN: StringName = &"_hit_shake_tween"
const _META_SHAKE_OFFSET: StringName = &"_hit_shake_offset"

static var _cached_shader: Shader = null


static func _get_fx_shader() -> Shader:
	if _cached_shader == null and ResourceLoader.exists(_COMBAT_FX_SHADER_PATH):
		_cached_shader = load(_COMBAT_FX_SHADER_PATH) as Shader
	return _cached_shader


static func _make_fx_material(mode: int, intensity: float, color: Color = Color.WHITE, pulse_speed: float = 7.5) -> Material:
	var sh: Shader = _get_fx_shader()
	if sh != null:
		var smat := ShaderMaterial.new()
		smat.shader = sh
		smat.set_shader_parameter(&"fx_mode", mode)
		smat.set_shader_parameter(&"intensity", intensity)
		smat.set_shader_parameter(&"fx_color", color)
		smat.set_shader_parameter(&"pulse_speed", pulse_speed)
		return smat
	var fallback := StandardMaterial3D.new()
	fallback.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fallback.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fallback.albedo_color = Color(color.r, color.g, color.b, intensity)
	return fallback


static func flash(node: Node3D, color: Color = FLASH_COLOR, duration: float = FLASH_TIME) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	_end_flash(node, false)

	var meshes: Array[GeometryInstance3D] = []
	_collect_meshes(node, meshes)
	if meshes.is_empty():
		return

	var mat: Material = _make_fx_material(0, 1.0, color)
	for mesh: GeometryInstance3D in meshes:
		mesh.material_overlay = mat
	node.set_meta(_META_FLASH_MESHES, meshes)

	var tween: Tween = node.create_tween()
	if mat is ShaderMaterial:
		var smat: ShaderMaterial = mat as ShaderMaterial
		tween.tween_method(func(v: float) -> void: smat.set_shader_parameter(&"intensity", v), 1.0, 0.0, duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		tween.tween_property(mat, "albedo_color:a", 0.0, duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.finished.connect(func() -> void:
		if is_instance_valid(node):
			if bool(node.get_meta(_META_CHARGING, false)):
				_apply_charging_overlay(node)
			else:
				_clear_flash_meshes(node))
	node.set_meta(_META_FLASH_TWEEN, tween)


## Toggles the pulsing red charge-telegraph shader on all meshes of this enemy model.
static func set_charging(node: Node3D, charging: bool) -> void:
	if not is_instance_valid(node):
		return
	node.set_meta(_META_CHARGING, charging)
	if charging:
		_apply_charging_overlay(node)
	else:
		_end_flash(node, true)


static func _apply_charging_overlay(node: Node3D) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var meshes: Array[GeometryInstance3D] = []
	_collect_meshes(node, meshes)
	if meshes.is_empty():
		return
	var mat: Material = _make_fx_material(1, 0.95, Color(1.0, 0.14, 0.10, 1.0), 7.5)
	for mesh: GeometryInstance3D in meshes:
		mesh.material_overlay = mat
	node.set_meta(_META_FLASH_MESHES, meshes)


## Black-and-white high-contrast strobe flash played when an enemy dies.
static func death_flash(node: Node3D, duration: float = DEATH_TIME) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	node.set_meta(_META_CHARGING, false)
	_end_flash(node, false)

	var meshes: Array[GeometryInstance3D] = []
	_collect_meshes(node, meshes)
	if meshes.is_empty():
		return

	var mat: Material = _make_fx_material(2, 1.0, Color.WHITE, 32.0)
	for mesh: GeometryInstance3D in meshes:
		mesh.material_overlay = mat
	node.set_meta(_META_FLASH_MESHES, meshes)

	var tween: Tween = node.create_tween()
	if mat is ShaderMaterial:
		var smat: ShaderMaterial = mat as ShaderMaterial
		tween.tween_method(func(v: float) -> void: smat.set_shader_parameter(&"intensity", v), 1.0, 0.0, duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.finished.connect(func() -> void:
		if is_instance_valid(node):
			_clear_flash_meshes(node))
	node.set_meta(_META_FLASH_TWEEN, tween)


static func shake(node: Node3D, strength: float = SHAKE_STRENGTH, duration: float = SHAKE_TIME) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var old: Tween = node.get_meta(_META_SHAKE_TWEEN) as Tween if node.has_meta(_META_SHAKE_TWEEN) else null
	if old != null and old.is_valid():
		old.kill()
	_set_shake_offset(Vector3.ZERO, node)

	# Shake across the screen: the model faces the camera, so its local X is screen-sideways.
	var side: Vector3 = node.transform.basis.x.normalized()
	var tween: Tween = node.create_tween()
	var step_time: float = duration / float(SHAKE_STEPS + 1)
	var apply: Callable = func(offset: Vector3) -> void: _set_shake_offset(offset, node)
	var prev: Vector3 = Vector3.ZERO
	for i: int in SHAKE_STEPS:
		var falloff: float = 1.0 - float(i) / float(SHAKE_STEPS)
		var dir: float = 1.0 if i % 2 == 0 else -1.0
		var target: Vector3 = side * strength * falloff * dir + Vector3.UP * randf_range(-0.15, 0.15) * strength * falloff
		tween.tween_method(apply, prev, target, step_time)
		prev = target
	tween.tween_method(apply, prev, Vector3.ZERO, step_time)
	node.set_meta(_META_SHAKE_TWEEN, tween)


## Death for a model with no death clip: B&W strobe flash, then it shrinks into the floor over
## DEATH_TIME. The caller frees / hides the node afterwards.
static func collapse(node: Node3D, duration: float = DEATH_TIME) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var old: Tween = node.get_meta(_META_SHAKE_TWEEN) as Tween if node.has_meta(_META_SHAKE_TWEEN) else null
	if old != null and old.is_valid():
		old.kill()
	death_flash(node, duration * 0.85)
	var tween: Tween = node.create_tween().set_parallel(true)
	tween.tween_property(node, "scale", node.scale * Vector3(1.25, 0.02, 1.25), duration) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(node, "position:y", node.position.y - DEATH_SINK, duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# ------------------------------------------------------------------------------
# internals
# ------------------------------------------------------------------------------
## Moves the node by the difference between the new offset and the one already applied, so
## anything else that repositions the node mid-shake (battle layout) is left intact.
static func _set_shake_offset(offset: Vector3, node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	var applied: Vector3 = node.get_meta(_META_SHAKE_OFFSET, Vector3.ZERO) as Vector3
	node.position += offset - applied
	node.set_meta(_META_SHAKE_OFFSET, offset)


static func _end_flash(node: Node3D, clear_meshes: bool = true) -> void:
	var old: Tween = node.get_meta(_META_FLASH_TWEEN) as Tween if node.has_meta(_META_FLASH_TWEEN) else null
	if old != null and old.is_valid():
		old.kill()
	if clear_meshes:
		_clear_flash_meshes(node)


static func _clear_flash_meshes(node: Node3D) -> void:
	var meshes: Array = node.get_meta(_META_FLASH_MESHES, []) as Array
	for mesh: Variant in meshes:
		if is_instance_valid(mesh):
			(mesh as GeometryInstance3D).material_overlay = null
	if node.has_meta(_META_FLASH_MESHES):
		node.remove_meta(_META_FLASH_MESHES)


static func _collect_meshes(node: Node, out: Array[GeometryInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as GeometryInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out)
