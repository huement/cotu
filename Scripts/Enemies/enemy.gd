# res://Scripts/Enemies/enemy.gd
class_name WorldEnemy
extends Node3D

## Manages 3D dungeon overworld representation, grid alignment, and multi-enemy combat initiation.

# ==============================================================================
# 1. EXPORTED CONFIGURATION
# ==============================================================================
## Primary enemy resource template
@export var data: Resource

## Explicit list of enemies in this encounter. If populated, overrides 'pack_size'.
@export var enemy_group: Array[Resource] = []

## Number of enemies to spawn when building a pack from 'data'
@export_range(1, 6) var pack_size: int = 2

## Target GridMap cell for initial positioning (Leave at Vector2i.ZERO to auto-detect from 3D Editor placement)
@export var initial_cell: Vector2i = Vector2i.ZERO

## Overworld scale multiplier for the lead enemy model
@export var model_scale: Vector3 = Vector3(0.6, 0.6, 0.6)

## Vertical Y-offset down from cell center (-0.5 grounds feet onto cell floor)
@export var vertical_offset: float = -0.5

@export var enemy_data: EnemyData

@export var enemy_type: String = ""

@export var hasSpottedPlayer: bool = false

@export_group("Horror Aggro")
## When true, spotting the player triggers an alert yell and high-speed sprint chase.
@export var enable_horror_aggro: bool = true
## Minimum grid vision range (tiles) when looking toward the player.
@export_range(2, 14) var spot_vision_range: int = 6
## Extra tiles of vision range when the player's torch is lit.
@export_range(0, 8) var torch_vision_bonus: int = 2
## Close-range hearing radius (tiles, 360 degrees with line of sight).
@export_range(1, 5) var hearing_radius_tiles: int = 2
## Multiplier on movement_speed interval while chasing (lower = faster sprint).
@export_range(0.15, 1.0, 0.05) var chase_speed_multiplier: float = 0.35
## Fastest allowed seconds between tiles during a sprint chase.
@export_range(0.18, 0.8, 0.02) var min_chase_step_interval: float = 0.30
## Seconds to keep chasing after losing line of sight before returning to patrol.
@export_range(1.0, 20.0, 0.5) var aggro_memory_seconds: float = 6.0
## Brief terror beat (snap-turn + yell) before charging at the player.
@export_range(0.0, 1.5, 0.05) var alert_stagger_seconds: float = 0.32
## Probability (0.0-1.0) to play battlecry on spot, giving the player a head start.
@export_range(0.0, 1.0, 0.05) var battlecry_chance: float = 0.35
## Seconds paused during battlecry before chasing.
@export_range(0.0, 4.0, 0.1) var battlecry_stagger_seconds: float = 1.4
## Manhattan grid distance before losing aggro and returning to starting tile.
@export_range(4, 30, 1) var lose_aggro_tiles: int = 10
## Optional custom alert/spot sound. Auto-selected by enemy_type if left empty.
@export var alert_sound: AudioStream = null

@export_group("Respawn")
## In-game hours after defeat before this enemy respawns on map load (0 = never respawns).
@export_range(0.0, 72.0, 1.0) var respawn_after_hours: float = 12.0
## Optional stable persistence ID override for respawn tracking.
@export var persistence_id: String = ""

## Difficulty dial for THIS enemy only (the shared .tres data is never changed).
## 1.0 = as authored. 0.6 = a softer version for early areas, 1.8 = a tougher "boss" version.
## Scales health, attack, magic power, mana and XP/gold rewards. Defense only moves a quarter
## as much, because damage is (attack - defense) and a big defense makes an enemy unhittable.
@export_range(0.1, 5.0, 0.05) var stat_multiplier: float = 1.0
## Level of THIS placement (the whole pack). 0 = the enemy data's own level (Data/Enemies.csv).
## Level is the main difficulty dial: every level adds +20% HP, +15% attack, +10% defense,
## +4% speed and +30% XP / gold over the level-1 sheet stats (CombatMath.ENEMY_*_GROWTH).
@export_range(0, 99, 1) var level: int = 0

# ==============================================================================
# 2. NODE REFERENCES & STATE
# ==============================================================================
@onready var model_holder: Node3D = $ModelHolder as Node3D
@onready var activation_area: Area3D = $ActivationArea as Area3D

const ANIM_MAPPINGS: Dictionary = {
	&"idle": [&"mixamo_pack/fight_idle", &"fight_idle", &"Fight_Idle", &"Idle", &"idle", &"IDLE", &"idle_loop", &"Idle_Loop"],
	&"walk": [&"Walk", &"walk", &"WALK", &"walking", &"Walking", &"walk_loop", &"Walk_Loop", &"mixamo_pack/run", &"Run", &"run"],
	&"sprint": [&"mixamo_pack/run", &"Sprint", &"sprint", &"Run", &"run", &"Walk", &"walk", &"WALK", &"walk_loop", &"Walk_Loop"],
	&"battlecry": [&"mixamo_pack/battlecry", &"Battlecry", &"battlecry", &"scream", &"Scream", &"Taunt", &"taunt", &"Roar", &"roar"]
}

const ALERT_SFX_BY_TYPE: Dictionary = {
	"ghost": "res://Audio/Enemies/ghost_alert.mp3",
	"minotaur": "res://Audio/Enemies/minotaur_growl.mp3",
	"beast": "res://Audio/Enemies/beast_attack.mp3",
	"azurian": "res://Audio/Enemies/azure_yell.mp3",
	"marsh": "res://Audio/Enemies/marsh_yell.mp3",
	"stalker": "res://Audio/Enemies/marsh_yell.mp3",
	"flesh": "res://Audio/Enemies/flesh_yell.mp3",
}
const DEFAULT_ALERT_SFX: String = "res://Audio/Enemies/zombie_scream.mp3"

## Seconds the old lunge took on top of the wait between tiles. Kept so a chase covers ground as fast as before.
const SPRINT_STEP_OVERHEAD: float = 0.16
## Ground speed (m/s) at which the run clips plant their feet, for a model at scale 1.
const RUN_CLIP_SPEED: float = 3.8
## How fast the body swings around while sprinting (radians/sec). A corner takes about 0.25 s.
const SPRINT_TURN_SPEED: float = 7.0
const ANIM_BLEND_SECONDS: float = 0.15

const PATROL_OFFSETS: Array[Vector2i] = [
	Vector2i(0, -1), # North
	Vector2i(1, 0),  # East
	Vector2i(0, 1),  # South
	Vector2i(-1, 0)  # West
]

var _grid_position: Vector2i = Vector2i.ZERO
var _is_in_active_combat: bool = false
var _move_timer: float = 0.0
var _ai: EnemyAI = EnemyAI.new()
var _is_moving: bool = false
var _is_initialized: bool = false
var _saved_editor_pos: Vector3 = Vector3.ZERO
var _patrol_index: int = 0
var _current_facing: Facing = Facing.SOUTH
var _sense_timer: float = 0.0
var _aggro_memory_timer: float = 0.0
var _alert_pause_timer: float = 0.0
var _alert_audio: AudioStreamPlayer3D = null
var _is_sprinting: bool = false
var _sprint_cell: Vector2i = Vector2i.ZERO


# Cardinal direction state tracking for retro grid exploration.
enum Facing {
	NORTH,
	EAST,
	SOUTH,
	WEST,
}

# ==============================================================================
# 3. LIFECYCLE & SETUP
# ==============================================================================
func _ready() -> void:
	_saved_editor_pos = global_position
	if _should_stay_despawned():
		queue_free()
		return
	add_to_group(&"world_enemies")
	
	_resolve_enemy_data()
	_setup_enemy_group()
	_apply_stat_multiplier()
	_instantiate_world_model()
	_connect_trigger_signals()
	EnemyBodySounds.attach(self, enemy_type)
	
	call_deferred("_initialize_enemy")


func _initialize_enemy() -> void:
	_align_to_grid()
	if is_instance_valid(model_holder):
		model_holder.rotation_degrees.y = _facing_to_angle(_current_facing)
	_is_initialized = true


func get_grid_pos() -> Vector2i:
	return _grid_position


func _cell_to_world(cell: Vector2i) -> Vector3:
	var map_mgr: Node3D = get_tree().current_scene.find_child("MapManager", true, false) as Node3D
	if not is_instance_valid(map_mgr):
		map_mgr = get_tree().root.find_child("MapManager", true, false) as Node3D

	if is_instance_valid(map_mgr) and map_mgr.has_method("nav_cell_to_world") and is_instance_valid(map_mgr.get_nav_grid()):
		var global_pos: Vector3 = map_mgr.nav_cell_to_world(Vector3i(cell.x, 0, cell.y))
		return Vector3(global_pos.x, global_pos.y + vertical_offset, global_pos.z)
	
	return Vector3(cell.x * 2.0 + 1.0, vertical_offset, cell.y * 2.0 + 1.0)


func _resolve_enemy_data() -> void:
	if enemy_data == null and data is EnemyData:
		enemy_data = data as EnemyData
	elif data == null and enemy_data != null:
		data = enemy_data
	elif data == null and not enemy_group.is_empty() and enemy_group[0] is EnemyData:
		data = enemy_group[0]
		enemy_data = enemy_group[0] as EnemyData

	# If enemy_type is left empty in the Godot Inspector, pull from compiled CSV resource
	if enemy_type.is_empty() and is_instance_valid(enemy_data) and "enemy_type" in enemy_data:
		enemy_type = enemy_data.enemy_type


func _setup_enemy_group() -> void:
	var template: Resource = data
	if not is_instance_valid(template):
		template = enemy_data
	if not is_instance_valid(template) and not enemy_group.is_empty():
		template = enemy_group[0]

	if not is_instance_valid(template):
		if ResourceLoader.exists("res://Data/Enemies/EnZombieCat.tres"):
			template = load("res://Data/Enemies/EnZombieCat.tres") as Resource
		else:
			template = load("res://Data/Enemies/ZombieCat_Base.tres") as Resource
		data = template
		enemy_data = template as EnemyData

	if enemy_group.size() < pack_size or (enemy_group.size() == 1 and pack_size > 1):
		enemy_group.clear()
		for i: int in range(pack_size):
			if is_instance_valid(template):
				var dup: Resource = template.duplicate(true)
				# Don't copy resource_path onto the duplicate: the original already owns that path,
				# so Godot rejects it ("possible cyclic resource inclusion"). Enemies are identified
				# by enemy_id, not by path.
				if "model_scene" in template and template.get("model_scene") != null:
					dup.set("model_scene", template.get("model_scene"))
				if "custom_material" in template and template.get("custom_material") != null:
					dup.set("custom_material", template.get("custom_material"))
				if "texture_path" in template and not str(template.get("texture_path")).is_empty():
					dup.set("texture_path", template.get("texture_path"))
				# Combat scale comes from EnemyData / CSV only. World model_scale is overworld visual.

				enemy_group.append(dup)


## Gives every pack member its own scaled copy of its EnemyData (see stat_multiplier / level).
func _apply_stat_multiplier() -> void:
	var effective_level: int = level if level > 0 else CombatMath.resolve_map_enemy_level(get_tree(), enemy_type)
	if effective_level > 0:
		CombatMath.apply_level_override_to_group(enemy_group, effective_level)
	if is_equal_approx(stat_multiplier, 1.0):
		return
	var m: float = stat_multiplier
	var defense_m: float = 1.0 + (m - 1.0) * 0.25
	for i: int in range(enemy_group.size()):
		var src: EnemyData = enemy_group[i] as EnemyData
		if src == null:
			continue
		var d: EnemyData = src.duplicate(false) as EnemyData # shallow: keeps model/material refs
		d.max_health = maxi(1, roundi(float(src.max_health) * m))
		d.current_health = d.max_health
		d.attack_damage = maxi(1, roundi(float(src.attack_damage) * m))
		d.defense = maxi(0, roundi(float(src.defense) * defense_m))
		d.magic_power = roundi(float(src.magic_power) * m)
		d.max_mana = roundi(float(src.max_mana) * m)
		d.xp_value = maxi(1, roundi(float(src.xp_value) * m))
		d.gold_value = roundi(float(src.gold_value) * m)
		enemy_group[i] = d


func _align_to_grid() -> void:
	var map_mgr: Node3D = get_tree().current_scene.find_child("MapManager", true, false) as Node3D
	if not is_instance_valid(map_mgr):
		map_mgr = get_tree().root.find_child("MapManager", true, false) as Node3D

	var grid: GridMap = null
	if is_instance_valid(map_mgr) and map_mgr.has_method("get_nav_grid"):
		grid = map_mgr.get_nav_grid()

	if initial_cell != Vector2i.ZERO:
		_grid_position = initial_cell
	elif is_instance_valid(grid):
		var local_pos: Vector3 = grid.to_local(_saved_editor_pos)
		var map_cell: Vector3i = grid.local_to_map(local_pos)
		_grid_position = Vector2i(map_cell.x, map_cell.z)
		initial_cell = _grid_position
	elif is_instance_valid(map_mgr) and map_mgr.has_method("world_to_grid"):
		var map_cell: Vector3i = map_mgr.world_to_grid(_saved_editor_pos)
		_grid_position = Vector2i(map_cell.x, map_cell.z)
		initial_cell = _grid_position
	else:
		_grid_position = Vector2i(roundi((_saved_editor_pos.x - 1.0) / 2.0), roundi((_saved_editor_pos.z - 1.0) / 2.0))
		initial_cell = _grid_position

	global_position = _cell_to_world(_grid_position)


func _instantiate_world_model() -> void:
	if not is_instance_valid(model_holder):
		return

	var lead_resource: Resource = data
	if not is_instance_valid(lead_resource) and not enemy_group.is_empty() and is_instance_valid(enemy_group[0]):
		lead_resource = enemy_group[0]

	var model_inst: Node3D = null
	if is_instance_valid(lead_resource) and "battle_anim_dir" in lead_resource:
		var anim_dir: String = str(lead_resource.get("battle_anim_dir")).strip_edges()
		if not anim_dir.is_empty() and EnemyAnimPackLoader.has_pack(anim_dir):
			model_inst = EnemyAnimPackLoader.instantiate_battle_model(anim_dir)

	if not is_instance_valid(model_inst):
		var model_scene: PackedScene = null
		if is_instance_valid(lead_resource) and "model_scene" in lead_resource:
			model_scene = lead_resource.get("model_scene") as PackedScene
		if is_instance_valid(model_scene):
			model_inst = model_scene.instantiate() as Node3D
			EnemyAnimPackLoader.ensure_skinned_cull_bounds(model_inst)

	if is_instance_valid(model_inst):
		model_inst.scale = model_scale
		_apply_material_to_model(model_inst, lead_resource)
		model_holder.add_child(model_inst)
		_play_animation(&"idle", true)
	else:
		var mesh_inst := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.6, 1.2, 0.6)
		mesh_inst.mesh = box

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.RED
		mesh_inst.material_override = mat
		model_holder.add_child(mesh_inst)


func _apply_material_to_model(model_node: Node3D, e_data: Resource) -> void:
	if not is_instance_valid(model_node) or not is_instance_valid(e_data):
		return

	var mat: Material = null

	if "custom_material" in e_data and is_instance_valid(e_data.get("custom_material")):
		mat = e_data.get("custom_material") as Material

	if mat == null and "texture_path" in e_data and not str(e_data.get("texture_path")).is_empty():
		var tex_path: String = str(e_data.get("texture_path"))
		if ResourceLoader.exists(tex_path):
			var tex: Texture2D = load(tex_path) as Texture2D
			if is_instance_valid(tex):
				var std_mat := StandardMaterial3D.new()
				std_mat.albedo_texture = tex
				std_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				std_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				mat = std_mat

	if is_instance_valid(mat):
		_apply_material_override_recursive(model_node, mat)


func _apply_material_override_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat

	for child in node.get_children():
		_apply_material_override_recursive(child, mat)


# ==============================================================================
# 4. OVERWORLD MOVEMENT & PURSUIT
# ==============================================================================
func _process(delta: float) -> void:
	if not _is_initialized or _is_in_active_combat or enemy_data == null:
		return
	if _is_moving and not _is_sprinting:
		return
	# Hold still while any battle (or its victory screen) is on.
	if is_instance_valid(GameState) and GameState.has_method("is_battle_in_progress") and GameState.is_battle_in_progress():
		return

	var base_interval: float = maxf(0.5, enemy_data.movement_speed)
	if enable_horror_aggro:
		# Fast detection polling so enemies react the instant you step into view.
		_sense_timer += delta
		if _sense_timer >= 0.18:
			_sense_timer = 0.0
			_poll_player_detection()

		if _alert_pause_timer > 0.0:
			_alert_pause_timer -= delta
			return

		if hasSpottedPlayer:
			_aggro_memory_timer -= delta
			if _aggro_memory_timer <= 0.0:
				hasSpottedPlayer = false
				_set_anim_speed(1.0)

	if _is_sprinting or (enable_horror_aggro and hasSpottedPlayer):
		_process_sprint(delta, maxf(min_chase_step_interval, base_interval * chase_speed_multiplier))
		return

	var step_interval: float = base_interval
	_move_timer += delta

	if _move_timer >= step_interval:
		_move_timer = 0.0
		_check_pursuit_range()


## Runs tile after tile at one steady speed, so a chase never stops between tiles.
func _process_sprint(delta: float, step_interval: float) -> void:
	# Between tiles with nowhere to go (boxed in): look again at the normal pace.
	if not _is_sprinting:
		_move_timer -= delta
		if _move_timer > 0.0:
			return
		_move_timer = step_interval
		_check_pursuit_range()
		if not _is_sprinting:
			if not _is_moving and not _is_in_active_combat:
				_play_animation(&"idle", true)
			return

	var time_left: float = delta
	while _is_sprinting and time_left > 0.0:
		var target: Vector3 = _cell_to_world(_sprint_cell)
		var full_step: float = _cell_to_world(_grid_position).distance_to(target)
		var speed: float = maxf(0.1, full_step / (step_interval + SPRINT_STEP_OVERHEAD))
		var distance: float = global_position.distance_to(target)
		_set_anim_speed(clampf(speed / (RUN_CLIP_SPEED * maxf(0.1, model_scale.y)), 0.6, 1.8))
		if distance > speed * time_left:
			global_position = global_position.move_toward(target, speed * time_left)
			break
		time_left -= distance / speed
		global_position = target
		_finish_sprint_step()

	if is_instance_valid(model_holder):
		model_holder.rotation.y = rotate_toward(model_holder.rotation.y,
				deg_to_rad(_facing_to_angle(_current_facing)), SPRINT_TURN_SPEED * delta)


## On a new tile: fight if the party is next to it, otherwise pick the next tile right away.
func _finish_sprint_step() -> void:
	_grid_position = _sprint_cell
	_is_sprinting = false
	_is_moving = false
	if _is_player_adjacent():
		trigger_combat_encounter()
	elif enable_horror_aggro and hasSpottedPlayer:
		_check_pursuit_range()
	if not _is_moving and not _is_in_active_combat:
		_set_anim_speed(1.0)
		_play_animation(&"idle", true)


func _poll_player_detection() -> void:
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if not is_instance_valid(player) or not ("current_grid_pos" in player):
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if is_instance_valid(gs) and gs.has_method(&"is_position_in_campfire_safe_zone") and bool(gs.call(&"is_position_in_campfire_safe_zone", player.global_position)):
		if hasSpottedPlayer:
			hasSpottedPlayer = false
			_set_anim_speed(1.0)
		return
	var player_cell: Vector2i = player.current_grid_pos
	var dist_to_player: int = absi(_grid_position.x - player_cell.x) + absi(_grid_position.y - player_cell.y)
	if dist_to_player <= 1:
		trigger_combat_encounter()
		return
	if hasSpottedPlayer and dist_to_player > lose_aggro_tiles:
		hasSpottedPlayer = false
		_set_anim_speed(1.0)
		return
	if _can_see_player(player_cell):
		_aggro_memory_timer = aggro_memory_seconds
		if not hasSpottedPlayer:
			_on_player_spotted(player_cell)


func _on_player_spotted(player_cell: Vector2i) -> void:
	hasSpottedPlayer = true
	_aggro_memory_timer = aggro_memory_seconds
	_move_timer = 0.0

	var face_dir: Vector2i = _ai.get_step_vector(_grid_position, player_cell)
	if face_dir != Vector2i.ZERO:
		_turn_to_facing(_vec_to_facing(face_dir))

	_play_alert_sound()
	if is_instance_valid(SignalBus) and SignalBus.has_signal(&"camera_shake_requested"):
		SignalBus.camera_shake_requested.emit(0.18)

	var anim_player: AnimationPlayer = model_holder.find_child("AnimationPlayer", true, false) as AnimationPlayer if is_instance_valid(model_holder) else null
	var can_battlecry: bool = is_instance_valid(anim_player) and not _resolve_animation_name(anim_player, &"battlecry").is_empty()
	if can_battlecry and battlecry_chance > 0.0 and randf() < battlecry_chance:
		_alert_pause_timer = maxf(battlecry_stagger_seconds, alert_stagger_seconds)
		_set_anim_speed(1.0)
		_play_animation(&"battlecry", false)
	else:
		_alert_pause_timer = alert_stagger_seconds


func _play_alert_sound() -> void:
	var stream: AudioStream = alert_sound
	if stream == null:
		var path: String = DEFAULT_ALERT_SFX
		var key: String = enemy_type.to_lower()
		for k in ALERT_SFX_BY_TYPE.keys():
			if String(k) in key:
				path = str(ALERT_SFX_BY_TYPE[k])
				break
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
	if stream == null:
		return

	if not is_instance_valid(_alert_audio):
		_alert_audio = AudioStreamPlayer3D.new()
		_alert_audio.unit_size = 8.0
		_alert_audio.max_db = 4.0
		_alert_audio.bus = &"SFX" if AudioServer.get_bus_index("SFX") != -1 else &"Master"
		add_child(_alert_audio)

	_alert_audio.stream = stream
	_alert_audio.play()


func _set_anim_speed(scale_val: float) -> void:
	if not is_instance_valid(model_holder):
		return
	var anim_player: AnimationPlayer = model_holder.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if is_instance_valid(anim_player):
		anim_player.speed_scale = scale_val


func _check_pursuit_range() -> void:
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var player_cell: Vector2i = player.current_grid_pos if is_instance_valid(player) and ("current_grid_pos" in player) else Vector2i(-9999, -9999)

	var dist_to_player: int = absi(_grid_position.x - player_cell.x) + absi(_grid_position.y - player_cell.y)

	if dist_to_player <= 1:
		trigger_combat_encounter()
		return

	var gs: Node = get_node_or_null("/root/GameState")
	var player_safe: bool = is_instance_valid(player) and is_instance_valid(gs) and gs.has_method(&"is_position_in_campfire_safe_zone") and bool(gs.call(&"is_position_in_campfire_safe_zone", player.global_position))

	if not hasSpottedPlayer and not player_safe and _can_see_player(player_cell):
		if enable_horror_aggro:
			_on_player_spotted(player_cell)
			return
		else:
			hasSpottedPlayer = true

	if hasSpottedPlayer:
		if player_safe or dist_to_player > lose_aggro_tiles:
			hasSpottedPlayer = false
			_set_anim_speed(1.0)
			if _grid_position != initial_cell:
				_step_toward_target(initial_cell)
			else:
				_step_patrol()
			return
		if enable_horror_aggro and _can_see_player(player_cell):
			_aggro_memory_timer = aggro_memory_seconds
		_step_toward_target(player_cell)
	elif _grid_position != initial_cell:
		_step_toward_target(initial_cell)
	else:
		_step_patrol()


func _step_patrol() -> void:
	var step_dir: Vector2i = PATROL_OFFSETS[_patrol_index]
	var target_grid_pos: Vector2i = _grid_position + step_dir

	var map_mgr: Node3D = get_tree().current_scene.find_child("MapManager", true, false) as Node3D
	if is_instance_valid(map_mgr) and map_mgr.has_method("is_tile_blocked"):
		var grid_3d := Vector3i(target_grid_pos.x, 0, target_grid_pos.y)
		if map_mgr.is_tile_blocked(grid_3d):
			_patrol_index = randi() % PATROL_OFFSETS.size()
			_turn_to_facing(_vec_to_facing(PATROL_OFFSETS[_patrol_index]))
			return

	if randf() < 0.3:
		_patrol_index = randi() % PATROL_OFFSETS.size()

	_move_to_cell(target_grid_pos)


func _step_toward_target(target_cell: Vector2i) -> void:
	var is_blocked := func(cell: Vector2i) -> bool:
		return _is_cell_blocked(cell)

	var step_dir: Vector2i = _ai.get_smart_step(_grid_position, target_cell, is_blocked)
	if enable_horror_aggro and hasSpottedPlayer:
		step_dir = _ai.keep_heading(_grid_position, target_cell, step_dir, _facing_to_vec(_current_facing), is_blocked)
	
	if step_dir != Vector2i.ZERO:
		_move_to_cell(_grid_position + step_dir)
	else:
		var face_dir: Vector2i = _ai.get_step_vector(_grid_position, target_cell)
		if face_dir != Vector2i.ZERO:
			var new_facing: Facing = _vec_to_facing(face_dir)
			if new_facing != _current_facing:
				_current_facing = new_facing
				var target_rot_y: float = _nearest_angle(_facing_to_angle(_current_facing))
				
				var tween: Tween = create_tween()
				tween.tween_property(model_holder, "rotation_degrees:y", target_rot_y, 0.2) \
					.set_trans(Tween.TRANS_SINE) \
					.set_ease(Tween.EASE_OUT)


func _is_cell_blocked(cell: Vector2i) -> bool:
	var gs: Node = get_node_or_null("/root/GameState")
	if hasSpottedPlayer and is_instance_valid(gs) and gs.has_method(&"is_position_in_campfire_safe_zone"):
		if bool(gs.call(&"is_position_in_campfire_safe_zone", _cell_to_world(cell), 0.5)):
			return true
	var map_mgr: Node3D = get_tree().current_scene.find_child("MapManager", true, false) as Node3D
	if is_instance_valid(map_mgr) and map_mgr.has_method("is_tile_blocked"):
		return map_mgr.is_tile_blocked(Vector3i(cell.x, 0, cell.y))
	return false


func _can_respawn() -> bool:
	return respawn_after_hours > 0.0 and not (self is BossEnemy)


func _get_respawn_state_id() -> String:
	if not persistence_id.is_empty():
		return persistence_id
	return "enemy_%s_%d_%d" % [name, roundi(_saved_editor_pos.x), roundi(_saved_editor_pos.z)]


func _should_stay_despawned() -> bool:
	if not _can_respawn():
		return false
	var gs: Node = get_node_or_null("/root/GameState")
	if not is_instance_valid(gs) or not gs.has_method(&"get_current_map_id") or not gs.has_method(&"get_object_state"):
		return false
	var map_id: String = str(gs.call(&"get_current_map_id"))
	if map_id.is_empty():
		return false
	var state_id: String = _get_respawn_state_id()
	var saved: Dictionary = gs.call(&"get_object_state", map_id, state_id) as Dictionary
	if not saved.has("killed_at_hours"):
		return false
	var killed_val: Variant = saved["killed_at_hours"]
	if killed_val == null:
		return false
	var killed_at: float = float(killed_val)
	if killed_at < 0.0:
		return false
	var now_hours: float = float(gs.get("total_world_hours"))
	if (now_hours - killed_at) < respawn_after_hours:
		return true
	if gs.has_method(&"set_object_state_flag"):
		gs.call(&"set_object_state_flag", map_id, state_id, "killed_at_hours", -1.0)
	return false


func _record_defeat_for_respawn() -> void:
	if not _can_respawn():
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if not is_instance_valid(gs) or not gs.has_method(&"get_current_map_id") or not gs.has_method(&"set_object_state_flag"):
		return
	var map_id: String = str(gs.call(&"get_current_map_id"))
	if map_id.is_empty():
		return
	gs.call(&"set_object_state_flag", map_id, _get_respawn_state_id(), "killed_at_hours", float(gs.get("total_world_hours")))


func _move_to_cell(target_grid_pos: Vector2i) -> void:
	var move_vec: Vector2i = target_grid_pos - _grid_position
	_current_facing = _vec_to_facing(move_vec)
	_is_moving = true

	if enable_horror_aggro and hasSpottedPlayer:
		# _process_sprint does the moving and turning.
		_sprint_cell = target_grid_pos
		_is_sprinting = true
		_play_animation(&"sprint", true)
		return

	var target_world_pos: Vector3 = _cell_to_world(target_grid_pos)
	var target_rot_y: float = _nearest_angle(_facing_to_angle(_current_facing))
	_play_animation(&"walk", true)
	_set_anim_speed(1.0)

	var move_dur: float = 0.25
	var turn_dur: float = 0.2
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(self, "global_position", target_world_pos, move_dur) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)
	
	tween.tween_property(model_holder, "rotation_degrees:y", target_rot_y, turn_dur) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT)

	tween.finished.connect(func() -> void:
		_grid_position = target_grid_pos
		_is_moving = false
		_play_animation(&"idle", true)
		if _is_player_adjacent():
			trigger_combat_encounter()
	, CONNECT_ONE_SHOT)


# ==============================================================================
# 6. DIRECTION & ROTATION HELPERS
# ==============================================================================
func _facing_to_angle(facing: Facing) -> float:
	match facing:
		Facing.NORTH: return 180.0
		Facing.EAST: return 90.0
		Facing.SOUTH: return 0.0
		Facing.WEST: return 270.0
	return 0.0


## The same heading, written so that a rotation tween from the current one takes the short way round.
func _nearest_angle(degrees: float) -> float:
	var current: float = model_holder.rotation_degrees.y
	return current + wrapf(degrees - current, -180.0, 180.0)


func _facing_to_vec(facing: Facing) -> Vector2i:
	match facing:
		Facing.NORTH: return Vector2i(0, -1)
		Facing.EAST: return Vector2i(1, 0)
		Facing.WEST: return Vector2i(-1, 0)
	return Vector2i(0, 1)


func _vec_to_facing(vec: Vector2i) -> Facing:
	if vec == Vector2i.ZERO:
		return _current_facing

	if abs(vec.x) > abs(vec.y):
		if vec.x > 0:
			return Facing.EAST
		else:
			return Facing.WEST
	else:
		if vec.y > 0:
			return Facing.SOUTH
		else:
			return Facing.NORTH


func _get_cardinal_string() -> String:
	match _current_facing:
		Facing.NORTH: return "NORTH"
		Facing.EAST: return "EAST"
		Facing.SOUTH: return "SOUTH"
		Facing.WEST: return "WEST"
	return "SOUTH"


# ==============================================================================
# 5. COMBAT TRIGGERING
# ==============================================================================
func _on_combat_started(enemy_payload: Variant, _party: Array, _enemy_facing: String) -> void:
	if not visible or _is_in_active_combat:
		return

	var is_target: bool = false

	if enemy_payload is Array:
		var payload_array: Array = enemy_payload as Array
		if payload_array == enemy_group:
			is_target = true
		else:
			for item in payload_array:
				if item == self or enemy_group.has(item) or (is_instance_valid(data) and item == data) or (is_instance_valid(enemy_data) and item == enemy_data):
					is_target = true
					break

	elif enemy_payload is Object and is_instance_valid(enemy_payload):
		if enemy_payload == self or enemy_group.has(enemy_payload) or (is_instance_valid(data) and enemy_payload == data) or (is_instance_valid(enemy_data) and enemy_payload == enemy_data):
			is_target = true

	if is_target:
		_is_in_active_combat = true
		hide()


# 2. Update _on_combat_ended to catch the player if they are overlapping after a fight
func _on_combat_ended(victory: bool) -> void:
	if not _is_in_active_combat:
		# If the player stepped into this enemy while another battle was ending, safely trigger it now
		if is_instance_valid(activation_area) and visible:
			for body in activation_area.get_overlapping_bodies():
				if body.is_in_group(&"player") or body.name == "Player" or body is CharacterBody3D or body.get_class() == "DungeonPlayer":
					call_deferred("trigger_combat_encounter")
					break
		return

	if victory:
		_record_defeat_for_respawn()
		queue_free()
	else:
		_is_in_active_combat = false
		show()


func _connect_trigger_signals() -> void:
	if is_instance_valid(activation_area):
		if not activation_area.body_entered.is_connected(_on_body_entered):
			activation_area.body_entered.connect(_on_body_entered)

	var sb: Node = SignalBus
	if is_instance_valid(sb):
		if not sb.combat_started.is_connected(_on_combat_started):
			sb.combat_started.connect(_on_combat_started)
		if not sb.combat_ended.is_connected(_on_combat_ended):
			sb.combat_ended.connect(_on_combat_ended)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group(&"player") or body.name == "Player" or body is CharacterBody3D or body is DungeonPlayer:
		trigger_combat_encounter()


func _get_ambush_component() -> GhostAmbushComponent:
	
	for child in get_children():
		if child is GhostAmbushComponent:
			GameLogger.combat("FOUND AMBUSH COMPONENT")
			return child as GhostAmbushComponent
	return null


# 1. Update the combat trigger to abort if combat is active or transitioning
func trigger_combat_encounter() -> void:
	if _is_in_active_combat:
		return
	if is_instance_valid(GameState) and GameState.has_method("can_begin_encounter") and not GameState.can_begin_encounter():
		return

	# 👻 GHOST AMBUSH GUARD: If this enemy is an ambush ghost, block direct combat unless the ambush failed
	var ambush_comp: GhostAmbushComponent = _get_ambush_component()
	GameLogger.combat("IS GHOST AMBUSH: %s" % [is_instance_valid(ambush_comp)])
	if is_instance_valid(ambush_comp) and not ambush_comp.can_trigger_combat():
		return

	_is_in_active_combat = true
	if hasSpottedPlayer:
		# Stop in a fighting stance, not running on the spot while the party turns around.
		_set_anim_speed(1.0)
		_play_animation(&"idle", true)

	# Sampled before the battle room turns the party around to look at the fight.
	var caught_from_behind: bool = BattleFacing.party_is_facing_away(get_tree(), global_position)

	# Dungeons: fade into the battle room. Elsewhere: turn the party to face this enemy first
	# (battle models appear in front of the camera).
	await BattleArena.prepare_party(get_tree(), global_position)
	if not is_inside_tree():
		return
	var cm: Node = get_tree().root.get_node_or_null("CombatManager")
	if is_instance_valid(cm) and bool(cm.get("is_combat_active")):
		_is_in_active_combat = false # another fight started while we turned
		return
	hide()

	if is_instance_valid(GameLogger):
		GameLogger.combat("Player engaged enemy pack (%d hostiles) at cell Vector2i%s! Triggering combat..." % [enemy_group.size(), _grid_position])

	# A landed haunt is always an ambush. Any other meeting ambushes only from behind,
	# and only enemies with can_surprise_player actually take the first turn.
	var ambush: bool = is_instance_valid(ambush_comp) or caught_from_behind
	if ambush and is_instance_valid(GameLogger):
		GameLogger.combat("Ambush! The party had its back to the enemy.")
	CombatMath.apply_meeting_ambush(enemy_group, ambush)

	var party_slots: Array = []
	if "current_party" in GameState and GameState.current_party != null:
		if "slots" in GameState.current_party:
			party_slots = GameState.current_party.slots

	SignalBus.combat_started.emit(enemy_group, party_slots, _get_cardinal_string())


func _is_player_adjacent() -> bool:
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if is_instance_valid(player) and ("current_grid_pos" in player):
		var p_cell: Vector2i = player.current_grid_pos
		var dist: int = absi(_grid_position.x - p_cell.x) + absi(_grid_position.y - p_cell.y)
		return dist <= 1
	return true


func _play_animation(action_key: StringName, loop: bool = true) -> void:
	if not is_instance_valid(model_holder):
		return

	var anim_player: AnimationPlayer = model_holder.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not is_instance_valid(anim_player):
		return

	var resolved_anim: StringName = _resolve_animation_name(anim_player, action_key)
	if resolved_anim.is_empty():
		return

	var anim: Animation = anim_player.get_animation(resolved_anim)
	if is_instance_valid(anim):
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE

	anim_player.play(resolved_anim, ANIM_BLEND_SECONDS)


func _resolve_animation_name(anim_player: AnimationPlayer, action_key: StringName) -> StringName:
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

	return &""


func _can_see_player(player_cell: Vector2i) -> bool:
	var delta: Vector2i = player_cell - _grid_position
	var dist: int = absi(delta.x) + absi(delta.y)
	var base_range: int = enemy_data.aggro_range_tiles if is_instance_valid(enemy_data) else 4
	var vision_range: int = maxi(base_range, spot_vision_range) if enable_horror_aggro else base_range
	if enable_horror_aggro and is_instance_valid(GameState) and GameState.has_method("is_torch_lit") and bool(GameState.call("is_torch_lit")):
		vision_range += torch_vision_bonus

	if dist <= 0 or dist > vision_range:
		return false

	var in_cone: bool = false
	match _current_facing:
		Facing.NORTH:
			in_cone = delta.y < 0 and absi(delta.x) <= absi(delta.y)
		Facing.SOUTH:
			in_cone = delta.y > 0 and absi(delta.x) <= absi(delta.y)
		Facing.EAST:
			in_cone = delta.x > 0 and absi(delta.y) <= absi(delta.x)
		Facing.WEST:
			in_cone = delta.x < 0 and absi(delta.y) <= absi(delta.x)

	var can_hear: bool = enable_horror_aggro and dist <= hearing_radius_tiles
	if not in_cone and not can_hear:
		return false

	return _has_grid_line_of_sight(_grid_position, player_cell)


func _has_grid_line_of_sight(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	var dx: int = absi(to_cell.x - from_cell.x)
	var dy: int = absi(to_cell.y - from_cell.y)
	var sx: int = 1 if from_cell.x < to_cell.x else -1
	var sy: int = 1 if from_cell.y < to_cell.y else -1
	var err: int = dx - dy
	var cx: int = from_cell.x
	var cy: int = from_cell.y

	while cx != to_cell.x or cy != to_cell.y:
		var e2: int = err * 2
		if e2 > -dy:
			err -= dy
			cx += sx
		if e2 < dx:
			err += dx
			cy += sy
		if cx == to_cell.x and cy == to_cell.y:
			break
		if _is_cell_blocked(Vector2i(cx, cy)):
			return false
	return true


func _turn_to_facing(new_facing: Facing) -> void:
	if new_facing != _current_facing:
		_current_facing = new_facing
		var target_rot_y: float = _nearest_angle(_facing_to_angle(_current_facing))
		var tween: Tween = create_tween()
		tween.tween_property(model_holder, "rotation_degrees:y", target_rot_y, 0.2) \
			.set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT)
