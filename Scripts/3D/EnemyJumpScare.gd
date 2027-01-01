# res://Scripts/3D/EnemyJumpScare.gd
class_name EnemyJumpScare
extends Node
## Battle-opening jump scare: one enemy leaps at the camera, its face fills the screen and twists
## quickly from side to side, then it drops back to its place in the formation.
##
## EnemyVisualManager rolls for it when a battle opens (roll / chance_for below) and owns this node.
## Which enemies can do it: `jump_scare` in Data/Enemies.csv (EnemyData.jump_scare_distance).
## When: outdoors only at night; in caves and dungeons at any hour. No lit torch, or being
## underground, makes it much more likely. Tune the odds with the CHANCE_* constants.
## DebugMenu (`) > BATTLE > JUMP SCARE NEXT FIGHT forces one.

signal finished

# --- Odds that a battle opens with a scare (0-1) ---
const CHANCE_NIGHT_TORCH: float = 0.15
const CHANCE_NIGHT_DARK: float = 0.5
const CHANCE_UNDERGROUND_TORCH: float = 0.45
const CHANCE_UNDERGROUND_DARK: float = 0.65

# --- Timing (seconds) ---
## The enemy just stands there for a random moment first, so the leap can't be predicted.
const WAIT_MIN: float = 0.3
const WAIT_MAX: float = 0.8
const LEAP_TIME: float = 0.11
const HOLD_TIME: float = 0.95
const RETREAT_TIME: float = 0.3

# --- The face ---
const TWIST_MIN_DEGREES: float = 10.0
const TWIST_MAX_DEGREES: float = 20.0
## Seconds for one twist to one side.
const TWIST_TIME: float = 0.09
## Share of each twist that also tilts the head sideways.
const TILT_SHARE: float = 0.6
## Head size as a share of the model's height, used when the model has no head to measure.
const FALLBACK_HEAD_SHARE: float = 0.2
## Middle of the face, from the neck (0) to the crown (1). Low, because snouts hang down.
const FACE_HEIGHT_SHARE: float = 0.42
## A snout or beak this many head heights long still stays in front of the lens.
const SNOUT_ROOM: float = 0.75
## Share of the screen height the head fills.
const SCREEN_FILL: float = 1.2
## The camera never sees the face closer than this (metres), so it can't clip through the lens.
const MIN_FACE_DISTANCE: float = 0.38

const LIGHT_COLOR: Color = Color(1.0, 0.82, 0.7)
const LIGHT_ENERGY: float = 0.9
## A lit torch already lights a face this close.
const LIGHT_ENERGY_TORCH: float = 0.15

## Debug menu: the next battle opens with a scare whatever the time of day.
static var force_next: bool = false

var _enemy: Node3D = null
var _camera: Camera3D = null
var _home: Transform3D = Transform3D.IDENTITY
## What carries the head: a skeleton bone, or a separate "head" mesh on the blocky models.
var _skeleton: Skeleton3D = null
var _head_bone: int = -1
var _head_mesh: MeshInstance3D = null
## Face seen from its carrier: origin = middle of the face, Z = the way it looks, Y = up.
var _face_on_carrier: Transform3D = Transform3D.IDENTITY
## In the enemy's own space, before its scale.
var _head_height: float = 0.3
var _distance_factor: float = 1.0
var _time: float = 0.0
var _wait: float = 0.0
var _has_leapt: bool = false
var _twist_index: int = -1
var _twist_from: float = 0.0
var _twist_to: float = 0.0
var _light: OmniLight3D = null
var _on_leap: Callable = Callable()


# ==============================================================================
# ODDS
# ==============================================================================
static func chance_for(is_night: bool, is_underground: bool, torch_lit: bool) -> float:
	if is_underground:
		return CHANCE_UNDERGROUND_TORCH if torch_lit else CHANCE_UNDERGROUND_DARK
	if not is_night:
		return 0.0
	return CHANCE_NIGHT_TORCH if torch_lit else CHANCE_NIGHT_DARK


## Index into [param enemies] of the one that leaps, or -1 for a normal opening.
## Boss fights are left alone: they have their own entrances.
static func roll(enemies: Array[Resource], chance: float) -> int:
	var forced: bool = force_next
	force_next = false
	if not forced and randf() >= chance:
		return -1
	var able: Array[int] = []
	for i: int in enemies.size():
		var enemy: EnemyData = enemies[i] as EnemyData
		if enemy == null:
			continue
		if bool(enemy.get_meta(CombatFormation.BOSS_META, false)):
			return -1
		if enemy.jump_scare_distance > 0.0:
			able.append(i)
	return -1 if able.is_empty() else able.pick_random() as int


# ==============================================================================
# PLAYBACK
# ==============================================================================
## Starts the scare. [param on_leap] runs the moment the enemy jumps (scream, shake, flash).
func play(enemy: Node3D, camera: Camera3D, data: EnemyData, on_leap: Callable) -> void:
	_enemy = enemy
	_camera = camera
	_on_leap = on_leap
	_home = enemy.global_transform
	_wait = randf_range(WAIT_MIN, WAIT_MAX)
	_distance_factor = data.jump_scare_distance
	_find_face(data.combat_yaw_offset_degrees, data.jump_scare_face_drop)


func total_time() -> float:
	return _wait + LEAP_TIME + HOLD_TIME + RETREAT_TIME


func is_scaring(enemy: Node3D) -> bool:
	return is_instance_valid(_enemy) and _enemy == enemy


## The battle layout moved this enemy's place in the formation while it was leaping.
func set_home(home: Transform3D) -> void:
	_home = home
	_apply()


func _process(delta: float) -> void:
	if not is_instance_valid(_enemy) or not is_instance_valid(_camera):
		_finish()
		return
	_time += delta
	if not _has_leapt and _time >= _wait:
		_has_leapt = true
		_add_light()
		if _on_leap.is_valid():
			_on_leap.call()
	if _time >= total_time():
		_enemy.global_transform = _home
		_finish()
		return
	_apply()


func _apply() -> void:
	var closeness: float = _closeness()
	if closeness <= 0.0:
		_enemy.global_transform = _home
		return
	var close_up: Transform3D = _close_up_transform(_twist_radians())
	# Same scale at both ends, so blend rotation and position only.
	var turn: Quaternion = _home.basis.get_rotation_quaternion().slerp(close_up.basis.get_rotation_quaternion(), closeness)
	_enemy.global_transform = Transform3D(
			Basis(turn).scaled_local(_home.basis.get_scale()), _home.origin.lerp(close_up.origin, closeness))
	if is_instance_valid(_light):
		_light.light_energy = closeness * (LIGHT_ENERGY_TORCH if GameState.is_torch_lit() else LIGHT_ENERGY)


## 0 = in formation, 1 = in the party's face.
func _closeness() -> float:
	var t: float = _time - _wait
	if t <= 0.0:
		return 0.0
	if t < LEAP_TIME:
		return ease(t / LEAP_TIME, 0.5)
	t -= LEAP_TIME + HOLD_TIME
	if t <= 0.0:
		return 1.0
	return 1.0 - smoothstep(0.0, 1.0, t / RETREAT_TIME)


## Snaps between random angles, always swapping sides.
func _twist_radians() -> float:
	var t: float = maxf(0.0, _time - _wait) / TWIST_TIME
	var index: int = int(t)
	if index != _twist_index:
		_twist_index = index
		_twist_from = _twist_to
		var side: float = 1.0 if index % 2 == 0 else -1.0
		_twist_to = side * deg_to_rad(randf_range(TWIST_MIN_DEGREES, TWIST_MAX_DEGREES))
	return lerpf(_twist_from, _twist_to, smoothstep(0.0, 1.0, t - float(index)))


## Where the enemy has to be for its face to look straight down the lens, turned by
## [param twist] around the middle of the face. The body goes wherever that puts it.
func _close_up_transform(twist: float) -> Transform3D:
	var cam: Transform3D = _camera.global_transform.orthonormalized()
	var face: Transform3D = _face_in_enemy()
	var wanted: Basis = Basis(cam.basis.z, twist * TILT_SHARE) * Basis(cam.basis.y, twist) * cam.basis
	var close_basis: Basis = (wanted * face.basis.inverse()).scaled_local(_home.basis.get_scale())
	var spot: Vector3 = cam.origin - cam.basis.z * _face_distance()
	return Transform3D(close_basis, spot - close_basis * face.origin)


func _face_distance() -> float:
	var height: float = _head_height * _home.basis.get_scale().y
	return maxf(MIN_FACE_DISTANCE, _distance_factor * (height / (2.0 * SCREEN_FILL * tan(deg_to_rad(_camera.fov) * 0.5)) + height * SNOUT_ROOM))


## Follows the head every frame, so the face stays centred while the body keeps animating.
func _face_in_enemy() -> Transform3D:
	var face: Transform3D = _carrier_in_enemy(false) * _face_on_carrier
	return Transform3D(face.basis.orthonormalized(), face.origin)


func _carrier_in_enemy(at_rest: bool) -> Transform3D:
	var to_enemy: Transform3D = _enemy.global_transform.affine_inverse()
	if is_instance_valid(_skeleton):
		var bone: Transform3D = _skeleton.get_bone_global_rest(_head_bone) if at_rest else _skeleton.get_bone_global_pose(_head_bone)
		return to_enemy * _skeleton.global_transform * bone
	if is_instance_valid(_head_mesh):
		return to_enemy * _head_mesh.global_transform
	return Transform3D.IDENTITY


func _find_face(yaw_offset_degrees: float, face_drop: float = 0.0) -> void:
	# The battle layout points -Z at the camera, then turns the model by its yaw offset.
	var looks_along := Basis(Vector3.UP, PI - deg_to_rad(yaw_offset_degrees))
	var bounds: AABB = _bounds_in_enemy("*")
	_head_height = maxf(0.1, bounds.size.y) * FALLBACK_HEAD_SHARE
	var middle: Vector3 = Vector3(bounds.get_center().x, bounds.end.y - _head_height * 0.5, bounds.get_center().z)

	_head_mesh = _enemy.find_child("head", true, false) as MeshInstance3D
	if _head_mesh != null:
		var head_box: AABB = _bounds_in_enemy("head")
		_head_height = head_box.size.y
		middle = head_box.get_center()
	else:
		for node: Node in _enemy.find_children("*", "Skeleton3D", true, false):
			_head_bone = find_head_bone(node as Skeleton3D)
			if _head_bone >= 0:
				_skeleton = node as Skeleton3D
				break
	if _skeleton != null:
		# The bone sits at the neck. Its end bone marks the crown and "headfront" the nose.
		var neck: Vector3 = _carrier_in_enemy(true).origin
		_head_height = maxf(_rest_distance("head_end", neck), _rest_distance("headfront", neck) * 0.5)
		if _head_height <= 0.0:
			# Mixamo's own rig has no end bones. The top of the body at rest is the crown.
			_head_height = maxf(0.05, maxf(_skinned_top_in_enemy(), bounds.end.y) - neck.y)
		middle = neck + Vector3.UP * _head_height * FACE_HEIGHT_SHARE
	middle += Vector3.DOWN * _head_height * face_drop
	_face_on_carrier = _carrier_in_enemy(true).affine_inverse() * Transform3D(looks_along, middle)


## The bone that turns the head ("Head", "RigHead_06"), not its helper or end bones.
static func find_head_bone(skeleton: Skeleton3D) -> int:
	for i: int in skeleton.get_bone_count():
		var bone: String = skeleton.get_bone_name(i).to_lower()
		if "head" in bone and not ("end" in bone or "front" in bone or "top" in bone):
			return i
	return -1


func _rest_distance(bone_name: String, from: Vector3) -> float:
	var bone: int = _skeleton.find_bone(bone_name)
	if bone < 0:
		return 0.0
	var to_enemy: Transform3D = _enemy.global_transform.affine_inverse() * _skeleton.global_transform
	return (to_enemy * _skeleton.get_bone_global_rest(bone).origin).distance_to(from)


## Highest point of the body at rest. A skinned mesh is placed by its bones, not by its own node,
## and may be stored lying down or in another unit, so [method _bounds_in_enemy] can't measure it.
func _skinned_top_in_enemy() -> float:
	var top: float = -INF
	var to_enemy: Transform3D = _enemy.global_transform.affine_inverse() * _skeleton.global_transform
	for node: Node in _enemy.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = EnemyAnimPackLoader.skinned_rest_aabb(node as MeshInstance3D, _skeleton)
		if box.size != Vector3.ZERO:
			top = maxf(top, (to_enemy * box).end.y)
	return top


func _bounds_in_enemy(mesh_name: String) -> AABB:
	var merged: AABB = AABB()
	var has_any: bool = false
	var to_local: Transform3D = _enemy.global_transform.affine_inverse()
	for node: Node in _enemy.find_children(mesh_name, "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		var box: AABB = to_local * mesh.global_transform * mesh.get_aabb()
		merged = merged.merge(box) if has_any else box
		has_any = true
	return merged


## Light from below the chin, or the face would be a black shape at night.
func _add_light() -> void:
	_light = OmniLight3D.new()
	_light.light_color = LIGHT_COLOR
	_light.light_energy = 0.0
	_light.omni_range = 2.0
	_light.shadow_enabled = false
	_camera.add_child(_light)
	_light.position = Vector3(0.0, -0.3, 0.1)


func _finish() -> void:
	set_process(false)
	finished.emit()
	queue_free()


func _exit_tree() -> void:
	if is_instance_valid(_light):
		_light.queue_free()
