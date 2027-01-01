# res://Scripts/3D/EnemyVisualManager.gd
class_name EnemyVisualManager
extends Node3D

## Spawns, positions, and animates 3D enemy models in front of the Player Camera3D
## during combat encounters.

const _Formation = preload("res://Scripts/3D/CombatFormation.gd")
const _HitReaction = preload("res://Scripts/3D/EnemyHitReaction.gd")
const _AnimPack = preload("res://Scripts/3D/EnemyAnimPackLoader.gd")

# ==============================================================================
# 1. EXPORTED CONFIGURATION & POSITION TUNING
# ==============================================================================
@export var camera_node: Camera3D

## Distance in front of camera (-Z vector) for formation slot 1 (front center).
@export var forward_distance: float = 3.4

## Fallback when an enemy has no authored vertical_offset. Almost every enemy
## uses this same value; see _planted_height for how it becomes a floor height.
@export var vertical_offset: float = -0.85

## Authored offset shared by the standing roster (savage, stalker, minotaur, …).
const SHARED_BATTLE_OFFSET: float = -0.85
## Rig origins sit at the soles, but the toe bones rest a few centimetres above
## that during fight-idle. This drop tucks those toes onto the walk plane.
const FEET_PLANT: float = 0.12

## Yells of enemies with the full sound set: chance per hit taken, the enemy's own turns before it
## can yell again, and seconds after the hit (so the hurt sound is heard first).
const YELL_CHANCE: float = 0.3
const YELL_COOLDOWN_TURNS: int = 2
const YELL_DELAY: float = 0.6

## Closest a spawned mesh is allowed to sit to the camera after layout.
@export var min_camera_clearance: float = 1.8

## Uniform scale multiplier for 3D enemy models.
@export var model_scale: Vector3 = Vector3(0.4, 0.4, 0.4)

## Lateral gap between front-row slot centers (CombatFormation slots 2 / 1 / 3).
@export var formation_spacing: float = 1.8

## How much farther from the camera the back row (slots 4 / 5) sits.
@export var back_row_pull: float = 0.75

## Legacy export kept for scenes that still reference it; formation_spacing is used instead.
@export var horizontal_spacing: float = 1.2


# ==============================================================================
# 2. RUNTIME STATE & ANIMATION MAPPINGS
# ==============================================================================
var _spawned_enemies: Dictionary = {}
var _adopted_world_models: Dictionary = {}
## Per-enemy battlecry state: enemy_id -> { "cooldown": int, "low_hp_done": bool, "hp": int, "max_hp": int }
var _battlecry_state: Dictionary = {}
## Number of enemy death animations currently playing (CombatManager waits until 0 before Victory popup).
var _active_deaths: int = 0
signal all_deaths_finished

func has_active_deaths() -> bool:
	return _active_deaths > 0

## Fallback animation candidate aliases for various 3D model formats (including Mixamo battle packs)
const ANIM_MAPPINGS: Dictionary = {
	&"idle": [&"mixamo_pack/fight_idle", &"Fight_Idle", &"fight_idle", &"IDLE", &"Idle", &"idle", &"Armature|idle", &"idle_loop", &"Idle_Loop", &"ArmatureAction", &"Armature|ArmatureAction"],
	&"walk": [&"WALK", &"Walk", &"walk", &"Armature|Walk", &"walk_loop", &"Walk_Loop", &"run", &"Run"],
	&"attack": [&"mixamo_pack/attack", &"ATTACK_1", &"Attack", &"attack", &"Armature|Attack", &"CastSpell", &"attack-melee-left", &"Cast", &"cast", &"ArmatureAction", &"Armature|ArmatureAction"],
	&"attack_special": [&"mixamo_pack/special_attack", &"Special_Attack", &"special_attack", &"ATTACK_SPECIAL", &"Armature|Attack Double", &"Attack Double", &"attack_double", &"SpecialAttack"],
	&"attack_jump": [&"ATTACK_JUMP", &"Armature|Jump", &"Jump", &"jump", &"JumpAttack"],
	&"damage": [&"mixamo_pack/damage", &"Damage", &"damage", &"TakeDamage", &"Hit", &"hit", &"GetHit", &"hurt", &"Hurt", &"HURT"],
	&"die": [&"mixamo_pack/death", &"Death", &"death", &"DEATH", &"Die", &"die", &"Armature|Death", &"Dead", &"dead"],
	&"battlecry": [&"mixamo_pack/battlecry", &"Battlecry", &"battlecry", &"scream", &"Scream", &"Taunt", &"taunt"]
}

var enemy_group: Array[Resource]
## Formation slot (1–5) per enemy_group index for the current fight.
var _back_row_advanced: bool = false
var _formation_slots: PackedInt32Array = PackedInt32Array()
## Avoid spamming layout logs across deferred / timed relayouts of the same fight.
var _logged_layout: bool = false
## The jump scare playing at the start of this fight, or null.
var _jump_scare: EnemyJumpScare = null

# ==============================================================================
# 3. LIFECYCLE & INITIALIZATION
# ==============================================================================
func _ready() -> void:
	add_to_group(&"enemy_visual_manager")
	visible = false
	_connect_to_signal_bus()


func _connect_to_signal_bus() -> void:
	var sb: Node = SignalBus
	if not is_instance_valid(sb):
		push_error("EnemyVisualManager requires the SignalBus singleton.")
		return

	sb.enemy_back_row_advanced.connect(_advance_back_row)
	if not sb.combat_started.is_connected(_on_combat_started):
		sb.combat_started.connect(_on_combat_started)
	if not sb.combat_ended.is_connected(_on_combat_ended):
		sb.combat_ended.connect(_on_combat_ended)
	if not sb.enemy_attack_started.is_connected(_on_enemy_attack_started):
		sb.enemy_attack_started.connect(_on_enemy_attack_started)
	if sb.has_signal(&"enemy_special_attack_started") and not sb.enemy_special_attack_started.is_connected(_on_enemy_special_attack_started):
		sb.enemy_special_attack_started.connect(_on_enemy_special_attack_started)
	if not sb.enemy_damaged_visual.is_connected(_on_enemy_damaged):
		sb.enemy_damaged_visual.connect(_on_enemy_damaged)
	if sb.has_signal(&"enemy_charging_changed") and not sb.enemy_charging_changed.is_connected(_on_enemy_charging_changed):
		sb.enemy_charging_changed.connect(_on_enemy_charging_changed)
	if not sb.enemy_health_changed.is_connected(_on_enemy_health_changed):
		sb.enemy_health_changed.connect(_on_enemy_health_changed)
	if not sb.target_vfx_requested.is_connected(play_target_vfx):
		sb.target_vfx_requested.connect(play_target_vfx)


# ==============================================================================
# 4. SPAWNING & RESOLUTION
# ==============================================================================
func _resolve_enemy_resources(payload: Variant) -> Array[Resource]:
	var result: Array[Resource] = []

	if payload is Array:
		for item in (payload as Array):
			if item is Resource:
				result.append(item as Resource)
			elif is_instance_valid(item) and "enemy_group" in item:
				var group_array: Variant = item.get("enemy_group")
				if group_array is Array:
					for sub_item in (group_array as Array):
						if sub_item is Resource:
							result.append(sub_item as Resource)

	elif is_instance_valid(payload):
		if "enemy_group" in payload:
			var group_val: Variant = payload.get("enemy_group")
			if group_val is Array and not (group_val as Array).is_empty():
				for item in (group_val as Array):
					if item is Resource:
						result.append(item as Resource)

		if result.is_empty() and "members" in payload:
			var members_val: Variant = payload.get("members")
			if members_val is Array and not (members_val as Array).is_empty():
				for item in (members_val as Array):
					if item is Resource:
						result.append(item as Resource)

		if result.is_empty() and payload is Resource:
			var target_res: Resource = payload as Resource
			var best_node: Node3D = _find_nearest_world_enemy(target_res)

			if is_instance_valid(best_node) and ("enemy_group" in best_node):
				var grp: Variant = best_node.get("enemy_group")
				if grp is Array and not (grp as Array).is_empty():
					for item in (grp as Array):
						if item is Resource:
							result.append(item as Resource)

			if result.is_empty():
				var count: int = 1
				if is_instance_valid(best_node) and "pack_size" in best_node:
					count = max(1, int(best_node.get("pack_size")))
				elif "pack_size" in payload:
					count = max(1, int(payload.get("pack_size")))
				for i in range(count):
					result.append(target_res.duplicate(true) if count > 1 else target_res)

	return result


func _find_nearest_world_enemy(target_res: Resource) -> Node3D:
	var overworld_enemies: Array[Node] = get_tree().get_nodes_in_group(&"world_enemies")
	if overworld_enemies.is_empty():
		overworld_enemies = get_tree().root.find_children("*", "WorldEnemy", true, false)
		overworld_enemies.append_array(get_tree().root.find_children("*", "OutdoorEnemy", true, false))
		overworld_enemies.append_array(get_tree().root.find_children("*", "TentacleEnemyController", true, false))

	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var player_pos: Vector3 = player.global_position if is_instance_valid(player) else Vector3.ZERO
	var player_cell: Vector2i = player.current_grid_pos if is_instance_valid(player) and ("current_grid_pos" in player) else Vector2i(-9999, -9999)

	var best_node: Node3D = null
	var min_dist: float = INF

	for node in overworld_enemies:
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var enemy_node: Node3D = node as Node3D
		if not enemy_node.visible and not ("_is_in_active_combat" in enemy_node and bool(enemy_node.get("_is_in_active_combat"))):
			continue

		var grp: Variant = enemy_node.get("enemy_group") if "enemy_group" in enemy_node else null
		var n_data: Variant = enemy_node.get("data") if "data" in enemy_node else null
		var n_edata: Variant = enemy_node.get("enemy_data") if "enemy_data" in enemy_node else null

		var matches: bool = n_data == target_res or n_edata == target_res
		if not matches and grp is Array:
			matches = (grp as Array).has(target_res)

		if not matches:
			continue

		var dist: float = enemy_node.global_position.distance_to(player_pos)
		if enemy_node.has_method("get_grid_pos") and player_cell != Vector2i(-9999, -9999):
			var n_cell: Vector2i = enemy_node.get_grid_pos()
			dist = float(absi(n_cell.x - player_cell.x) + absi(n_cell.y - player_cell.y))

		if dist < min_dist:
			min_dist = dist
			best_node = enemy_node

	return best_node


func _ensure_camera() -> bool:
	if is_instance_valid(camera_node):
		return true

	camera_node = get_viewport().get_camera_3d()
	if not is_instance_valid(camera_node):
		var player_node: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
		if is_instance_valid(player_node):
			camera_node = player_node.find_child("Camera3D", true, false) as Camera3D

	if not is_instance_valid(camera_node):
		push_error("[EnemyVisualManager] ERROR: Could not find an active Camera3D in Scene Tree.")
		return false
	return true


func _on_combat_started(enemy_payload: Variant, _player_party: Array, _enemy_facing: String) -> void:
	if visible and not _spawned_enemies.is_empty():
		return
	if not _ensure_camera():
		return

	_clear_all_enemies()
	visible = true
	_logged_layout = false

	enemy_group = _resolve_enemy_resources(enemy_payload)
	_formation_slots = _Formation.get_best_slots(enemy_group)

	for i in range(enemy_group.size()):
		var e_data: Resource = enemy_group[i] as Resource
		if _uses_world_combat_node(e_data):
			continue
		var enemy_id: String = "enemy_%d" % i
		var enemy_node: Node3D = _spawn_or_adopt_combat_model(e_data, enemy_id)
		if not is_instance_valid(enemy_node):
			continue
		_spawned_enemies[enemy_id] = enemy_node
		var init_max_hp: int = int(e_data.get("max_health")) if is_instance_valid(e_data) and "max_health" in e_data else 100
		var init_hp: int = int(e_data.get("current_health")) if is_instance_valid(e_data) and "current_health" in e_data else init_max_hp
		var init_type: String = str(e_data.get("enemy_type")).to_lower() if is_instance_valid(e_data) and "enemy_type" in e_data else ""
		_battlecry_state[enemy_id] = {"cooldown": 0, "low_hp_done": false, "hp": init_hp, "max_hp": maxi(1, init_max_hp), "enemy_type": init_type}
		enemy_node.set_meta(&"_enemy_id", enemy_id)
		if "hit_reaction" in e_data:
			enemy_node.set_meta(&"_hit_reaction", str(e_data.get("hit_reaction")))
		play_animation(enemy_node, &"idle", true)

	layout_combat_models()
	call_deferred("layout_combat_models")
	# Safety: lay out again once the camera has fully settled (party was mid-step or mid-turn).
	get_tree().create_timer(0.25).timeout.connect(_relayout_if_fighting, CONNECT_ONE_SHOT)
	get_tree().create_timer(0.6).timeout.connect(_relayout_if_fighting, CONNECT_ONE_SHOT)

	_maybe_jump_scare()

	if is_instance_valid(GameLogger):
		GameLogger.combat("EnemyVisualManager spawning %d combat model(s) slots=%s" % [
			_spawned_enemies.size(), str(_formation_slots)])


## Some fights open with an enemy leaping into the party's face (EnemyJumpScare has the odds).
func _maybe_jump_scare() -> void:
	var map_manager: MapManager = get_tree().root.find_child("MapManager", true, false) as MapManager
	var map: Node = map_manager.active_map_instance if map_manager != null else null
	var underground: bool = map is DungeonLevel or map is CaveLevel
	var chance: float = EnemyJumpScare.chance_for(
			DayNightCycle.is_night_at(GameState.world_time), underground, GameState.is_torch_lit())
	var index: int = EnemyJumpScare.roll(enemy_group, chance)
	var enemy_id: String = "enemy_%d" % index
	if index < 0 or not _spawned_enemies.has(enemy_id):
		return
	_jump_scare = EnemyJumpScare.new()
	add_child(_jump_scare)
	_jump_scare.play(_spawned_enemies[enemy_id] as Node3D, camera_node,
			enemy_group[index] as EnemyData, _on_jump_scare_leap.bind(enemy_id))
	# Nobody acts until the enemy is back in its place.
	CombatManager.hold_opening(_jump_scare.total_time())
	GameLogger.combat("Jump scare: %s" % enemy_id)


func _on_jump_scare_leap(enemy_id: String) -> void:
	var e_type: String = str(_battlecry_state.get(enemy_id, {}).get("enemy_type", ""))
	if e_type == "zombie":
		AudioManager.play_enemy_sound("zombie_scream")
	else:
		_play_battlecry_sfx(enemy_id)
	GhostScareFX.play(get_tree(), 1, 0.7, 0.05)
	SignalBus.camera_shake_requested.emit(0.8)


func _relayout_if_fighting() -> void:
	if visible and not _spawned_enemies.is_empty():
		layout_combat_models()


func _uses_world_combat_node(e_data: Resource) -> bool:
	if not is_instance_valid(e_data):
		return false
	if e_data.has_meta(&"use_world_combat_model"):
		return true
	return "combat_uses_world_node" in e_data and bool(e_data.get("combat_uses_world_node"))


func _spawn_or_adopt_combat_model(e_data: Resource, _enemy_id: String) -> Node3D:
	var enemy_node: Node3D = null
	# Prefer Mixamo battle animation pack when configured (uses 1 shared texture set + Fight_Idle base)
	if is_instance_valid(e_data) and "battle_anim_dir" in e_data:
		var anim_dir: String = str(e_data.get("battle_anim_dir")).strip_edges()
		if not anim_dir.is_empty() and _AnimPack.has_pack(anim_dir):
			enemy_node = _AnimPack.instantiate_battle_model(anim_dir)
			if is_instance_valid(enemy_node):
				_apply_material_to_model(enemy_node, e_data)

	if not is_instance_valid(enemy_node):
		var model_scene: PackedScene = null
		if is_instance_valid(e_data) and "model_scene" in e_data:
			model_scene = e_data.get("model_scene") as PackedScene

		if is_instance_valid(model_scene):
			enemy_node = model_scene.instantiate() as Node3D
			_AnimPack.ensure_skinned_cull_bounds(enemy_node)
			_apply_material_to_model(enemy_node, e_data)
		else:
			enemy_node = _create_debug_mesh()

	add_child(enemy_node)
	return enemy_node


## Places every combat model in front of the camera. Call this at battle start
## and any time the fight roster changes.
func layout_combat_models() -> void:
	if not _ensure_camera():
		return
	if _formation_slots.size() != enemy_group.size():
		_formation_slots = _Formation.get_best_slots(enemy_group)

	var ids: Array = _spawned_enemies.keys()
	ids.sort()
	for i in range(ids.size()):
		var enemy_id: String = str(ids[i])
		var enemy_node: Node3D = _spawned_enemies[enemy_id] as Node3D
		if not is_instance_valid(enemy_node):
			continue
		var pack_index: int = int(enemy_id.trim_prefix("enemy_"))
		var e_data: Resource = null
		if pack_index >= 0 and pack_index < enemy_group.size():
			e_data = enemy_group[pack_index]
		if _uses_world_combat_node(e_data):
			continue
		var form_slot: int = 1
		if pack_index >= 0 and pack_index < _formation_slots.size():
			form_slot = int(_formation_slots[pack_index])
		_position_enemy(enemy_node, form_slot, e_data, enemy_id)
		if is_instance_valid(_jump_scare) and _jump_scare.is_scaring(enemy_node):
			_jump_scare.set_home(enemy_node.global_transform)

	if not _logged_layout and is_instance_valid(GameLogger) and not _spawned_enemies.is_empty():
		_logged_layout = true
		_log_formation_layout()


func _advance_back_row() -> void:
	# Keep each survivor's lateral position and enemy ID across camera relayouts.
	_back_row_advanced = true
	layout_combat_models()


func _position_enemy(enemy_node: Node3D, form_slot: int, e_data: Resource = null, enemy_id: String = "") -> void:
	if not is_instance_valid(camera_node) or not is_instance_valid(enemy_node):
		return

	var is_world_model: bool = is_instance_valid(e_data) and e_data.has_meta(&"use_world_combat_model")
	var offset: Vector2 = _Formation.slot_offset(form_slot, formation_spacing, back_row_pull)
	var lateral: float = offset.x
	var depth_delta: float = 0.0 if _back_row_advanced else offset.y

	var data_offset: float = vertical_offset
	if is_instance_valid(e_data) and "vertical_offset" in e_data:
		data_offset = float(e_data.get("vertical_offset"))

	if not is_world_model:
		var target_scale: Vector3 = model_scale
		if is_instance_valid(e_data) and "model_scale" in e_data and e_data.get("model_scale") != Vector3.ZERO:
			target_scale = e_data.get("model_scale") as Vector3
		enemy_node.scale = target_scale

	# Per-enemy combat_forward_distance > 0 replaces the base distance; formation depth still applies.
	var cam_distance: float = forward_distance + depth_delta
	if is_instance_valid(e_data) and "combat_forward_distance" in e_data:
		var custom_dist: float = float(e_data.get("combat_forward_distance"))
		if custom_dist > 0.0:
			cam_distance = custom_dist + depth_delta

	var cam_transform: Transform3D = camera_node.global_transform
	var spawn_pos: Vector3 = cam_transform.origin \
			- (cam_transform.basis.z * cam_distance) \
			+ (cam_transform.basis.x * lateral)
	spawn_pos.y = _planted_height(data_offset)

	enemy_node.global_position = spawn_pos

	var target_look_at: Vector3 = Vector3(cam_transform.origin.x, enemy_node.global_position.y, cam_transform.origin.z)
	if enemy_node.global_position.distance_squared_to(target_look_at) > 0.0001:
		enemy_node.look_at(target_look_at, Vector3.UP)

	var yaw_offset_deg: float = 0.0 if is_world_model else 180.0
	if is_instance_valid(e_data) and "combat_yaw_offset_degrees" in e_data:
		yaw_offset_deg = float(e_data.get("combat_yaw_offset_degrees"))
	if not is_zero_approx(yaw_offset_deg):
		enemy_node.rotate_object_local(Vector3.UP, deg_to_rad(yaw_offset_deg))

	var allow_pushback: bool = true
	if is_instance_valid(e_data) and "combat_camera_pushback" in e_data:
		allow_pushback = bool(e_data.get("combat_camera_pushback"))
	if allow_pushback:
		_push_back_from_camera(enemy_node)

	if enemy_id.is_empty():
		return
	# Stash for the one-shot layout log (read after push-back).
	enemy_node.set_meta(&"_formation_slot", form_slot)
	enemy_node.set_meta(&"_formation_lateral", lateral)
	enemy_node.set_meta(&"_formation_cam_dist", cam_distance)


func _log_formation_layout() -> void:
	var ids: Array = _spawned_enemies.keys()
	ids.sort()
	for enemy_id_v: Variant in ids:
		var enemy_id: String = str(enemy_id_v)
		var enemy_node: Node3D = _spawned_enemies[enemy_id] as Node3D
		if not is_instance_valid(enemy_node):
			continue
		var pack_index: int = int(enemy_id.trim_prefix("enemy_"))
		var e_data: Resource = null
		if pack_index >= 0 and pack_index < enemy_group.size():
			e_data = enemy_group[pack_index]
		var name_str: String = str(e_data.get("enemy_name")) if is_instance_valid(e_data) and "enemy_name" in e_data else enemy_id
		var data_scale: Vector3 = e_data.get("model_scale") as Vector3 if is_instance_valid(e_data) and "model_scale" in e_data else Vector3.ZERO
		var form_slot: int = int(enemy_node.get_meta(&"_formation_slot", 0))
		var lateral: float = float(enemy_node.get_meta(&"_formation_lateral", 0.0))
		var cam_dist: float = float(enemy_node.get_meta(&"_formation_cam_dist", 0.0))
		var pos: Vector3 = enemy_node.global_position
		var gscale: Vector3 = enemy_node.scale
		GameLogger.combat(
			"Formation %s '%s' slot=%d data_scale=(%.2f,%.2f,%.2f) node_scale=(%.2f,%.2f,%.2f) lateral=%.2f cam_dist=%.2f pos=(%.2f,%.2f,%.2f)" % [
				enemy_id, name_str, form_slot,
				data_scale.x, data_scale.y, data_scale.z,
				gscale.x, gscale.y, gscale.z,
				lateral, cam_dist,
				pos.x, pos.y, pos.z,
			])


## World Y of the model origin. The shared roster stands on the party's feet.
## Hand-tuned offsets (ghost −2.3, slime drone −1) keep the height they were
## authored at, when eye height plus the map's battle_vertical_offset equals 1.
func _planted_height(data_offset: float) -> float:
	var feet_y: float = camera_node.global_position.y - camera_node.position.y
	if is_equal_approx(data_offset, SHARED_BATTLE_OFFSET):
		return feet_y - FEET_PLANT
	return feet_y + 1.0 + data_offset


func _push_back_from_camera(enemy_node: Node3D) -> void:
	if not is_instance_valid(camera_node) or not is_instance_valid(enemy_node):
		return

	var aabb: AABB = _get_visual_aabb(enemy_node)
	if aabb.size == Vector3.ZERO:
		return

	var cam_origin: Vector3 = camera_node.global_position
	var forward: Vector3 = -camera_node.global_transform.basis.z
	var min_depth: float = INF
	var corners: Array[Vector3] = [
		aabb.position,
		aabb.position + Vector3(aabb.size.x, 0.0, 0.0),
		aabb.position + Vector3(0.0, aabb.size.y, 0.0),
		aabb.position + Vector3(0.0, 0.0, aabb.size.z),
		aabb.position + Vector3(aabb.size.x, aabb.size.y, 0.0),
		aabb.position + Vector3(aabb.size.x, 0.0, aabb.size.z),
		aabb.position + Vector3(0.0, aabb.size.y, aabb.size.z),
		aabb.position + aabb.size,
	]
	for corner: Vector3 in corners:
		min_depth = minf(min_depth, (corner - cam_origin).dot(forward))

	if min_depth < min_camera_clearance:
		enemy_node.global_position += forward * (min_camera_clearance - min_depth)


## Project the model centre, since rig origins range from soles to floating pivots.
func spell_anchor(enemy_id: String, fallback: Vector2) -> Vector2:
	var model: Node3D = _spawned_enemies.get(enemy_id) as Node3D
	if not is_instance_valid(model) or not is_instance_valid(camera_node):
		return fallback
	var bounds: AABB = _get_visual_aabb(model)
	var point: Vector3 = bounds.get_center() if bounds.size != Vector3.ZERO else model.global_position
	if camera_node.is_position_behind(point):
		return fallback
	var uv: Vector2 = camera_node.unproject_position(point) / get_viewport().get_visible_rect().size
	return uv.clamp(Vector2(0.12, 0.18), Vector2(0.88, 0.74))


func _get_visual_aabb(node: Node3D) -> AABB:
	var merged: AABB = AABB()
	var has_any: bool = false
	var visuals: Array[Node] = node.find_children("*", "VisualInstance3D", true, false)
	if node is VisualInstance3D:
		visuals.append(node)

	for child in visuals:
		var vis: VisualInstance3D = child as VisualInstance3D
		if not is_instance_valid(vis) or vis is Light3D: # a glow is not part of the body
			continue
		var local_aabb: AABB = vis.get_aabb()
		if local_aabb.size == Vector3.ZERO:
			continue
		var world_aabb: AABB = vis.global_transform * local_aabb
		if not has_any:
			merged = world_aabb
			has_any = true
		else:
			merged = merged.merge(world_aabb)

	return merged if has_any else AABB()


func _apply_material_to_model(model_node: Node3D, e_data: Resource) -> void:
	if not is_instance_valid(model_node) or not is_instance_valid(e_data):
		return

	var mat: Material = null

	if "custom_material" in e_data and is_instance_valid(e_data.get("custom_material")):
		mat = e_data.get("custom_material") as Material

	if mat == null and "texture_path" in e_data and not str(e_data.get("texture_path")).is_empty():
		var tex_path: String = str(e_data.get("texture_path"))
		var tres_path: String = tex_path.replace(".png", ".tres")
		if ResourceLoader.exists(tres_path):
			mat = load(tres_path) as Material
		elif ResourceLoader.exists(tex_path):
			var tex: Texture2D = load(tex_path) as Texture2D
			if is_instance_valid(tex):
				var std_mat := StandardMaterial3D.new()
				std_mat.albedo_texture = tex
				std_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				std_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				mat = std_mat

	if mat == null and "model_scene" in e_data and is_instance_valid(e_data.get("model_scene")):
		var model_scene: PackedScene = e_data.get("model_scene") as PackedScene
		var path: String = model_scene.resource_path
		var dir: String = path.get_base_dir()
		var base_file: String = path.get_file().get_basename()
		var tex_name: String = base_file.replace("character-", "texture-")

		var candidates: Array[String] = [
			dir + "/" + tex_name + ".tres",
			dir + "/" + tex_name + ".png",
			dir + "/texture-l.tres",
			dir + "/texture-l.png",
			dir + "/texture-d.png"
		]

		for cand in candidates:
			if ResourceLoader.exists(cand):
				if cand.ends_with(".tres"):
					mat = load(cand) as Material
					break
				elif cand.ends_with(".png"):
					var tex: Texture2D = load(cand) as Texture2D
					if is_instance_valid(tex):
						var std_mat := StandardMaterial3D.new()
						std_mat.albedo_texture = tex
						std_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
						std_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
						mat = std_mat
						break

	if is_instance_valid(mat):
		_apply_material_override_recursive(model_node, mat)


func _apply_material_override_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mesh_inst: MeshInstance3D = node as MeshInstance3D
		# If the mesh has multiple material surfaces (like a mouth + body), 
		# do not stomp them with a single global material_override.
		if mesh_inst.mesh and mesh_inst.mesh.get_surface_count() > 1:
			return
		mesh_inst.material_override = mat

	for child: Node in node.get_children():
		_apply_material_override_recursive(child, mat)


# ==============================================================================
# 5. ANIMATION & FX
# ==============================================================================
func play_animation(enemy_node: Node3D, action_key: StringName, loop: bool = true) -> void:
	if not is_instance_valid(enemy_node):
		return

	# 1. Models with a VisualJuice node (blobs, tentacles...) are animated procedurally.
	#    Never play their GLB animations: e.g. blobby.glb's only clip rotates the body
	#    bone 90 degrees and tips the blob onto its side.
	var juice: Node = enemy_node.find_child("VisualJuice", true, false)
	if is_instance_valid(juice):
		if action_key == &"damage" and juice.has_method("play_hit_shake"):
			juice.call("play_hit_shake")
		return

	if action_key == &"damage":
		_play_hit_reaction(enemy_node)
		return

	# 2. Locate AnimationPlayer
	var anim_player: AnimationPlayer = enemy_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not is_instance_valid(anim_player):
		return

	# 3. Resolve animation name against ANIM_MAPPINGS
	var resolved_anim: StringName = _resolve_animation_name(anim_player, action_key)
	if resolved_anim.is_empty():
		return

	# 4. Do not restart if already looping the requested animation
	if loop and anim_player.current_animation == resolved_anim and anim_player.is_playing():
		return

	# 5. Enforce loop mode on the Animation resource in Godot 4
	var anim: Animation = anim_player.get_animation(resolved_anim)
	if is_instance_valid(anim):
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE

	anim_player.play(resolved_anim)

	# 6. Automatically return to idle once a one-shot attack or interaction finishes
	if not loop and action_key != &"die":
		anim_player.animation_finished.connect(
			func(_finished_anim: StringName) -> void:
				if is_instance_valid(enemy_node):
					play_animation(enemy_node, &"idle", true),
			CONNECT_ONE_SHOT
		)


func _resolve_animation_name(anim_player: AnimationPlayer, action_key: StringName) -> StringName:
	if not is_instance_valid(anim_player):
		return &""

	var candidates: Array = ANIM_MAPPINGS.get(action_key, [action_key])

	for candidate in candidates:
		var cand_name := StringName(str(candidate))
		if anim_player.has_animation(cand_name):
			return cand_name

	var available: PackedStringArray = anim_player.get_animation_list()
	for candidate in candidates:
		var cand_str: String = str(candidate).to_lower()
		for anim_name in available:
			if cand_str in anim_name.to_lower():
				return StringName(anim_name)

	# A model with no hurt / hit clip must not fall back to a random one: the first clip is
	# usually the attack (e.g. the Minotaur), which looked like the enemy striking back.
	# Same for death: the slime's only clip is its looping idle, so it never "finished dying".
	if action_key == &"damage" or action_key == &"die" or action_key == &"battlecry":
		return &""

	if available.size() > 0:
		return StringName(available[0])

	return &""


## Plays one enemy's death and returns when it is over (the caller then removes the model).
## Models with a real death clip play it; the rest collapse in code (flash, shrink, sink).
## Waits on a timer, never on animation_finished: clips are shared between copies of a model,
## so another enemy re-looping the same clip would leave this one standing for the whole fight.
func _play_death(enemy_node: Node3D) -> void:
	_HitReaction.set_charging(enemy_node, false)
	var wait: float = _HitReaction.DEATH_TIME
	var anim_player: AnimationPlayer = enemy_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clip: StringName = &""
	if is_instance_valid(anim_player):
		clip = _resolve_animation_name(anim_player, &"die")

	if clip.is_empty():
		_HitReaction.collapse(enemy_node)
	else:
		var anim: Animation = anim_player.get_animation(clip)
		if is_instance_valid(anim):
			anim.loop_mode = Animation.LOOP_NONE
			wait = anim.length / maxf(0.05, absf(anim_player.speed_scale))
		_HitReaction.death_flash(enemy_node, minf(wait, 0.75))
		anim_player.play(clip)
	await get_tree().create_timer(wait).timeout


func _on_enemy_charging_changed(enemy_id: String, is_charging: bool, _attack_label: String) -> void:
	var enemy_node: Node3D = _spawned_enemies.get(enemy_id, null) as Node3D
	if not is_instance_valid(enemy_node):
		return
	_HitReaction.set_charging(enemy_node, is_charging)


## How one enemy shows it got hit. Every model flashes white once; then:
##   AUTO  (default) - play the model's own hurt / hit clip if it has one, otherwise shake it.
##   CLIP  - same as AUTO (kept so data can say "this one has a clip").
##   SHAKE - always shake in code, even if the model has a hurt clip.
##   anything else - play that animation by name (Enemies.csv `hit_reaction`, e.g. holding-both-shoot).
## Set per enemy with EnemyData.hit_reaction (Enemies.csv column `hit_reaction`).
func _play_hit_reaction(enemy_node: Node3D) -> void:
	if enemy_node.has_method("on_take_hit"):
		enemy_node.call("on_take_hit")

	_HitReaction.flash(enemy_node)

	var raw: String = str(enemy_node.get_meta(&"_hit_reaction", "AUTO")).strip_edges()
	var mode: String = raw.to_upper()
	var anim_player: AnimationPlayer = enemy_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clip: StringName = &""
	if mode == "SHAKE" or not is_instance_valid(anim_player):
		clip = &""
	elif mode != "AUTO" and mode != "CLIP" and not raw.is_empty():
		clip = _find_named_clip(anim_player, raw)
		if clip.is_empty():
			push_warning("EnemyVisualManager: hit clip '%s' not on %s" % [raw, enemy_node.name])
			clip = _resolve_animation_name(anim_player, &"damage")
	else:
		clip = _resolve_animation_name(anim_player, &"damage")

	if clip.is_empty():
		_HitReaction.shake(enemy_node)
		return

	var anim: Animation = anim_player.get_animation(clip)
	if is_instance_valid(anim):
		anim.loop_mode = Animation.LOOP_NONE
	anim_player.play(clip)
	var enemy_id: String = str(enemy_node.get_meta(&"_enemy_id", ""))
	var should_battlecry: bool = _should_trigger_battlecry(enemy_node, enemy_id)
	anim_player.animation_finished.connect(
		func(_finished_anim: StringName) -> void:
			if not is_instance_valid(enemy_node):
				return
			if should_battlecry and _is_enemy_still_alive(enemy_id):
				_play_battlecry_sfx(enemy_id)
				play_animation(enemy_node, &"battlecry", false)
			else:
				play_animation(enemy_node, &"idle", true),
		CONNECT_ONE_SHOT
	)


func _is_enemy_still_alive(enemy_id: String) -> bool:
	if not _battlecry_state.has(enemy_id):
		return true
	return int(_battlecry_state[enemy_id].get("hp", 1)) > 0


func _should_trigger_battlecry(enemy_node: Node3D, enemy_id: String) -> bool:
	if enemy_id.is_empty() or not _battlecry_state.has(enemy_id):
		return false
	var anim_player: AnimationPlayer = enemy_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not is_instance_valid(anim_player) or _resolve_animation_name(anim_player, &"battlecry").is_empty():
		return false

	var st: Dictionary = _battlecry_state[enemy_id]
	var hp: int = int(st.get("hp", 1))
	var max_hp: int = maxi(1, int(st.get("max_hp", 1)))
	if hp <= 0:
		return false

	var hp_ratio: float = float(hp) / float(max_hp)
	# Guaranteed battlecry at <= 10% HP if not already triggered at low HP
	if hp_ratio <= 0.10 and not bool(st.get("low_hp_done", false)):
		st["low_hp_done"] = true
		st["cooldown"] = 4
		return true

	# Occasional battlecry after taking damage, capped to at most once every 4 turns
	if int(st.get("cooldown", 0)) <= 0 and randf() < 0.30:
		st["cooldown"] = 4
		return true

	return false


func _tick_battlecry_cooldown(enemy_id: String) -> void:
	if _battlecry_state.has(enemy_id):
		var st: Dictionary = _battlecry_state[enemy_id]
		st["cooldown"] = maxi(0, int(st.get("cooldown", 0)) - 1)


func _play_battlecry_sfx(enemy_id: String = "") -> void:
	if not is_instance_valid(AudioManager) or not AudioManager.has_method("play_audio_path"):
		return
	var e_type: String = str(_battlecry_state.get(enemy_id, {}).get("enemy_type", "")).to_lower()
	var sfx_path: String = "res://Audio/Enemies/marsh_yell.mp3"
	if "minotaur" in e_type:
		sfx_path = "res://Audio/Enemies/minotaur_growl.mp3"
	elif "beast" in e_type:
		sfx_path = "res://Audio/Enemies/beast_attack.mp3"
	elif "ghost" in e_type:
		sfx_path = "res://Audio/Enemies/ghost_scream.mp3"
	elif "azurian" in e_type:
		sfx_path = "res://Audio/Enemies/azure_yell.mp3"
	elif "flesh" in e_type:
		sfx_path = "res://Audio/Enemies/flesh_yell.mp3"
	if ResourceLoader.exists(sfx_path):
		AudioManager.play_audio_path(sfx_path)


## Exact clip name, then a case-insensitive match. Does not accept a partial name.
func _find_named_clip(anim_player: AnimationPlayer, clip_name: String) -> StringName:
	if anim_player.has_animation(clip_name):
		return StringName(clip_name)
	var wanted: String = clip_name.to_lower()
	for anim_name: String in anim_player.get_animation_list():
		if anim_name.to_lower() == wanted:
			return StringName(anim_name)
	return &""


## Lets a world-placed combat node (e.g. BlobBossController and its minions)
## receive hit shakes and death sinks. Adopted nodes are hidden on death, never freed,
## because their owner manages their lifetime.
func register_world_combat_model(enemy_id: String, node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	_spawned_enemies[enemy_id] = node
	_adopted_world_models[enemy_id] = true


func _on_enemy_attack_started(enemy_id: String) -> void:
	_tick_battlecry_cooldown(enemy_id)
	if not _spawned_enemies.has(enemy_id):
		return
	var enemy_node: Node3D = _spawned_enemies[enemy_id] as Node3D
	if not is_instance_valid(enemy_node):
		return
	# Models without an AnimationPlayer attack (e.g. blobs) use their VisualJuice lunge
	var juice: Node = enemy_node.find_child("VisualJuice", true, false)
	if is_instance_valid(juice) and juice.has_method("play_attack_animation"):
		juice.call("play_attack_animation")
		return
	play_animation(enemy_node, &"attack", false)


func _on_enemy_special_attack_started(enemy_id: String) -> void:
	_tick_battlecry_cooldown(enemy_id)
	if not _spawned_enemies.has(enemy_id):
		return
	var enemy_node: Node3D = _spawned_enemies[enemy_id] as Node3D
	if not is_instance_valid(enemy_node):
		return
	var juice: Node = enemy_node.find_child("VisualJuice", true, false)
	if is_instance_valid(juice) and juice.has_method("play_attack_animation"):
		juice.call("play_attack_animation")
		return
	var anim_player: AnimationPlayer = enemy_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if is_instance_valid(anim_player) and not _resolve_animation_name(anim_player, &"attack_special").is_empty():
		play_animation(enemy_node, &"attack_special", false)
	else:
		play_animation(enemy_node, &"attack", false)


func _on_enemy_damaged(enemy_id: String, damage: int) -> void:
	var lethal: bool = false
	if _battlecry_state.has(enemy_id):
		var cur: int = int(_battlecry_state[enemy_id].get("hp", 0))
		var post_hp: int = maxi(0, cur - maxi(0, damage))
		_battlecry_state[enemy_id]["hp"] = post_hp
		lethal = post_hp <= 0
	if _spawned_enemies.has(enemy_id):
		if lethal:
			# Lethal hit: flash white once, but don't start the hurt clip so it can't stomp the death animation.
			_HitReaction.flash(_spawned_enemies[enemy_id])
			return
		play_animation(_spawned_enemies[enemy_id], &"damage", false)
		_maybe_yell(enemy_id)


## Now and then a hurt enemy with the full sound set (EnemyBodySounds) yells back. Most of those
## models have no battlecry clip, so this is sound only. Shares the battlecry cooldown.
func _maybe_yell(enemy_id: String) -> void:
	var st: Dictionary = _battlecry_state.get(enemy_id, {}) as Dictionary
	if not EnemyBodySounds.has_voice(str(st.get("enemy_type", ""))):
		return
	if int(st.get("cooldown", 0)) > 0 or randf() >= YELL_CHANCE:
		return
	st["cooldown"] = YELL_COOLDOWN_TURNS
	await get_tree().create_timer(YELL_DELAY).timeout
	if _spawned_enemies.has(enemy_id) and _is_enemy_still_alive(enemy_id):
		_play_battlecry_sfx(enemy_id)


func _on_enemy_health_changed(enemy_id: String, current_hp: int, max_hp: int) -> void:
	if _battlecry_state.has(enemy_id):
		_battlecry_state[enemy_id]["hp"] = current_hp
		_battlecry_state[enemy_id]["max_hp"] = maxi(1, max_hp)
	if current_hp <= 0 and _spawned_enemies.has(enemy_id):
		var enemy_node: Node3D = _spawned_enemies[enemy_id]
		if not is_instance_valid(enemy_node) or enemy_node.get_meta(&"_is_dying", false):
			return
		enemy_node.set_meta(&"_is_dying", true)
		_active_deaths += 1
		
		# Check for procedural sink first
		var juice: Node = enemy_node.find_child("VisualJuice", true, false)
		if is_instance_valid(juice) and juice.has_method("play_death_sink"):
			juice.call("play_death_sink")
			var sink_depth: Variant = juice.get("sink_depth")
			var sink_speed: Variant = juice.get("sink_speed")
			var sink_time: float = 1.2
			if sink_depth != null and sink_speed != null:
				sink_time = float(sink_depth) / maxf(0.1, float(sink_speed))
			await get_tree().create_timer(sink_time).timeout
		else:
			await _play_death(enemy_node)

		if is_instance_valid(enemy_node):
			if _adopted_world_models.has(enemy_id):
				enemy_node.visible = false
			else:
				enemy_node.queue_free()
		_spawned_enemies.erase(enemy_id)
		_adopted_world_models.erase(enemy_id)
		_active_deaths = maxi(0, _active_deaths - 1)
		if _active_deaths == 0:
			all_deaths_finished.emit()


func _create_debug_mesh() -> Node3D:
	var container := Node3D.new()
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.6, 1.0)
	mesh_inst.mesh = box

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.RED
	mesh_inst.material_override = mat
	container.add_child(mesh_inst)
	return container


func _on_combat_ended(_victory: bool) -> void:
	_clear_all_enemies()
	visible = false


func _clear_all_enemies() -> void:
	if is_instance_valid(_jump_scare):
		_jump_scare.queue_free()
	_jump_scare = null
	for enemy_id in _spawned_enemies:
		if _adopted_world_models.has(enemy_id):
			continue
		if is_instance_valid(_spawned_enemies[enemy_id]):
			_spawned_enemies[enemy_id].queue_free()
	_spawned_enemies.clear()
	_adopted_world_models.clear()
	_battlecry_state.clear()
	_active_deaths = 0
	_back_row_advanced = false
	_formation_slots = PackedInt32Array()
	_logged_layout = false


func play_target_vfx(enemy_id: String, vfx_frames: SpriteFrames, trauma_amount: float = 0.3) -> void:
	if not _spawned_enemies.has(enemy_id) or vfx_frames == null:
		return

	var enemy_node: Node3D = _spawned_enemies[enemy_id] as Node3D
	if not is_instance_valid(enemy_node):
		return

	var vfx_sprite := AnimatedSprite3D.new()
	vfx_sprite.sprite_frames = vfx_frames
	vfx_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	vfx_sprite.no_depth_test = true
	vfx_sprite.position = Vector3(0.0, 0.8, 0.2)

	enemy_node.add_child(vfx_sprite)

	var anim_names: PackedStringArray = vfx_frames.get_animation_names()
	if anim_names.size() > 0:
		vfx_sprite.play(anim_names[0])
		vfx_sprite.animation_finished.connect(vfx_sprite.queue_free, CONNECT_ONE_SHOT)
	else:
		vfx_sprite.queue_free()

	var sb: Node = SignalBus
	if is_instance_valid(sb) and sb.has_signal(&"camera_shake_requested"):
		sb.camera_shake_requested.emit(trauma_amount)
