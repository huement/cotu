# res://Scripts/Enemies/world_enemy.gd
class_name OutdoorEnemy
extends Node3D

## Enemy data resource(s) for combat encounter
@export var enemy_data: Resource
@export var enemy_group: Array[Resource] = []

## Enemy type identifier used by AudioManager for sound loops (e.g. "minotaur")
@export var enemy_type: String = "minotaur"

## Optional level override for this enemy (0 = use map metadata or EnemyData.base_level)
@export var level: int = 0

## Uniform scale multiplier applied to the enemy 3D model
@export var model_scale: Vector3 = Vector3(0.08, 0.08, 0.08)

## World-space radius that starts a fight (meters). Larger = easier to bump into.
@export var encounter_radius: float = 2.5

## Movement speed interval (seconds between grid steps)
@export var movement_speed: float = 2.5

## If true, this enemy only appears at night and burrows into the ground during the day
@export var is_night_only: bool = true

## Max grid steps from spawn (0 = unlimited). Keeps weak starter slimes near their spawn tile.
@export var max_roam_tiles: int = 0

## Depth (meters below ground) when submerged
@export var burrow_depth: float = 3.5

## Duration of burrow/emerge animation in seconds
@export var transition_duration: float = 1.2

@export var is_active: bool = true

@export_group("Horror Aggro")
## When true, spotting the player triggers an alert yell and continuous sprint chase.
@export var enable_horror_aggro: bool = true
## Distance (meters) at which this enemy spots the player.
@export_range(4.0, 35.0, 0.5) var aggro_range: float = 14.0
## Extra detection distance (meters) when the player's torch is lit.
@export_range(0.0, 12.0, 0.5) var torch_aggro_bonus: float = 4.0
## Distance (meters) at which the enemy gives up the chase.
@export_range(8.0, 50.0, 1.0) var lose_aggro_range: float = 22.0
## Sprint speed (meters/sec) while chasing the player.
@export_range(1.5, 12.0, 0.25) var chase_speed: float = 5.6
## Seconds to keep chasing after losing line of sight.
@export_range(1.0, 20.0, 0.5) var aggro_timeout: float = 7.0
## Brief terror beat (snap-turn + roar) before sprinting.
@export_range(0.0, 1.5, 0.05) var alert_stagger_seconds: float = 0.35
## Probability (0.0-1.0) to play a battlecry animation first on aggro, giving the player a head start.
@export_range(0.0, 1.0, 0.05) var battlecry_chance: float = 0.45
## Seconds to pause during battlecry roar before sprinting at the player.
@export_range(0.0, 4.0, 0.1) var battlecry_duration: float = 1.6
## Grid squares away from player before breaking off chase and returning to spawn.
@export_range(4, 30, 1) var lose_aggro_tiles: int = 10
## Speed (meters/sec) when walking back to starting position after losing aggro.
@export_range(1.0, 10.0, 0.25) var return_home_speed: float = 3.8
## Optional custom alert sound. Auto-selected by enemy_type if empty.
@export var alert_sound: AudioStream = null

@export_group("Feeding Wander")
## When true, an enemy that has not noticed the party idles, strolls to nearby open cells and
## stops to feed on the ground, picked at random. Needs a "feed" clip. Replaces the plain patrol.
@export var enable_feed_wander: bool = false
## How likely each action is, relative to the others.
@export_range(0.0, 10.0, 0.1) var wander_idle_weight: float = 3.0
@export_range(0.0, 10.0, 0.1) var wander_walk_weight: float = 4.0
@export_range(0.0, 10.0, 0.1) var wander_feed_weight: float = 3.0
## Shortest and longest pause (seconds) when it just stands there.
@export var wander_idle_seconds: Vector2 = Vector2(2.0, 5.0)
## Most cells walked in one stroll.
@export_range(1, 8, 1) var wander_max_steps: int = 3
## Never strolls further than this many cells from its starting cell.
@export_range(1, 20, 1) var wander_radius_tiles: int = 4
## Strolling speed (meters/sec), and how fast the walk clip plays to keep the feet from sliding.
@export_range(0.1, 4.0, 0.05) var wander_walk_speed: float = 0.6
@export_range(0.25, 4.0, 0.05) var wander_walk_anim_speed: float = 1.0
## Chance to take another bite after finishing one.
@export_range(0.0, 0.9, 0.05) var feed_repeat_chance: float = 0.35

enum WanderAction { NONE, IDLE, WALK, FEED }
## Ground speed (m/s) at which the run clips plant their feet, for a model at scale 1.
const RUN_CLIP_SPEED: float = 3.8
const ANIM_BLEND_SECONDS: float = 0.15
const WANDER_BLEND_SECONDS: float = 0.3
const WANDER_TURN_SPEED: float = 4.0

## Minotaur charge camera rumble. Far = just spotted, close = last stride before contact (see UI.md).
const MINOTAUR_CHARGE_SHAKE_FAR: float = 0.15
const MINOTAUR_CHARGE_SHAKE_CLOSE: float = 0.6
## Seconds between footfalls while sprinting at the party.
const MINOTAUR_CHARGE_FOOTFALL: float = 0.34

const ALERT_SFX_BY_TYPE: Dictionary = {
	"minotaur": "res://Audio/Enemies/minotaur_growl.mp3",
	"beast": "res://Audio/Enemies/beast_attack.mp3",
	"azurian": "res://Audio/Enemies/azure_yell.mp3",
	"marsh": "res://Audio/Enemies/marsh_yell.mp3",
	"ghost": "res://Audio/Enemies/ghost_alert.mp3",
	"flesh": "res://Audio/Enemies/flesh_yell.mp3",
}
const DEFAULT_ALERT_SFX: String = "res://Audio/Enemies/marsh_yell.mp3"

const ANIM_MAPPINGS: Dictionary = {
	&"idle": [&"mixamo_pack/fight_idle", &"fight_idle", &"Fight_Idle", &"Armature|idle", &"IDLE", &"Idle", &"idle", &"idle_loop", &"Idle_Loop"],
	&"walk": [&"mixamo_pack/run", &"Armature|Walk", &"WALK", &"Walk", &"walk", &"walking", &"Walking", &"walk_loop", &"Walk_Loop", &"Run", &"run"],
	&"sprint": [&"mixamo_pack/run", &"Run", &"run", &"Sprint", &"sprint", &"Armature|Walk", &"Walk", &"walk"],
	&"wander_idle": [&"idle", &"Idle", &"fight_idle", &"Fight_Idle"],
	&"feed": [&"feed", &"Feed"],
	&"battlecry": [&"mixamo_pack/battlecry", &"Battlecry", &"battlecry", &"scream", &"Scream", &"Taunt", &"taunt", &"Roar", &"roar"],
}

const PATROL_OFFSETS: Array[Vector2i] = [
	Vector2i(0, -1), # North
	Vector2i(1, 0),  # East
	Vector2i(0, 1),  # South
	Vector2i(-1, 0)  # West
]

var _origin_y: float = 0.0
var _spawn_grid: Vector2i = Vector2i.ZERO
var _spawn_world_pos: Vector3 = Vector3.ZERO
var _current_tween: Tween = null
var _interaction_area: Area3D = null
var _static_body: StaticBody3D = null
var _move_timer: float = 0.0
var _is_moving: bool = false
var _patrol_index: int = 0
var _is_in_active_combat: bool = false
var _is_chasing: bool = false
var _is_returning_home: bool = false
var _is_doing_battlecry: bool = false
var _chase_memory_timer: float = 0.0
var _alert_pause_timer: float = 0.0
var _patrol_tween: Tween = null
var _alert_audio: AudioStreamPlayer3D = null
var _charge_footfall_timer: float = 0.0
var _wander_action: WanderAction = WanderAction.NONE
var _wander_timer: float = 0.0
var _wander_steps_left: int = 0
var _wander_target: Vector3 = Vector3.ZERO
var _wander_direction: Vector2i = Vector2i.ZERO
var _wander_home_cell: Vector2i = Vector2i.ZERO
var _map_manager: MapManager = null

func _ready() -> void:
	add_to_group(&"world_enemies")
	_origin_y = global_position.y
	_spawn_grid = get_grid_pos()
	_spawn_world_pos = global_position
	_interaction_area = find_child("Area3D", true, false) as Area3D
	_static_body = find_child("StaticBody3D", true, false) as StaticBody3D

	# Duplicate template resource first so battle_anim_dir & HP pool are isolated
	if is_instance_valid(enemy_data):
		enemy_data = enemy_data.duplicate(true)
		if "current_hp" in enemy_data and "max_hp" in enemy_data:
			enemy_data.set("current_hp", enemy_data.get("max_hp"))
		elif "current_health" in enemy_data and "max_health" in enemy_data:
			enemy_data.set("current_health", enemy_data.get("max_health"))

	_setup_world_model()

	if enemy_group.is_empty() and is_instance_valid(enemy_data):
		enemy_group.append(enemy_data)
		
	if enemy_type.is_empty() and is_instance_valid(enemy_data) and "enemy_type" in enemy_data:
		enemy_type = str(enemy_data.get("enemy_type"))
	EnemyBodySounds.attach(self, enemy_type)

	var effective_level: int = level if level > 0 else CombatMath.resolve_map_enemy_level(get_tree(), enemy_type)
	if effective_level > 0:
		CombatMath.apply_level_override_to_group(enemy_group, effective_level)
		if is_instance_valid(enemy_data) and "base_level" in enemy_data:
			enemy_data.set("base_level", effective_level)
		
	_connect_signals()
	_evaluate_time_state(_check_initial_is_night())
	_play_animation(&"idle", true)


func _setup_world_model() -> void:
	if is_instance_valid(enemy_data) and "battle_anim_dir" in enemy_data:
		var anim_dir: String = str(enemy_data.get("battle_anim_dir")).strip_edges()
		if not anim_dir.is_empty() and EnemyAnimPackLoader.has_pack(anim_dir):
			var pack_model: Node3D = EnemyAnimPackLoader.instantiate_battle_model(anim_dir)
			if is_instance_valid(pack_model):
				var old_model: Node3D = find_child("Model", true, false) as Node3D
				var target_tf: Transform3D = old_model.transform if is_instance_valid(old_model) else Transform3D.IDENTITY
				if is_instance_valid(old_model):
					remove_child(old_model)
					old_model.queue_free()
				pack_model.name = "Model"
				pack_model.transform = target_tf
				add_child(pack_model)

	var model_node: Node3D = find_child("Model", true, false) as Node3D
	if is_instance_valid(model_node):
		EnemyAnimPackLoader.ensure_skinned_cull_bounds(model_node)
		model_node.scale = model_scale


func set_spawn_position(pos: Vector3) -> void:
	global_position = pos
	_origin_y = pos.y
	_spawn_grid = get_grid_pos()
	_spawn_world_pos = pos
	_evaluate_time_state(_check_initial_is_night())

func get_grid_pos() -> Vector2i:
	if enable_feed_wander and _find_map_manager() != null:
		return _cell_at(global_position)
	return Vector2i(roundi(global_position.x / 2.0), roundi(global_position.z / 2.0))

func _connect_signals() -> void:
	if is_instance_valid(_interaction_area):
		if not _interaction_area.body_entered.is_connected(_on_body_entered):
			_interaction_area.body_entered.connect(_on_body_entered)
		if not _interaction_area.area_entered.is_connected(_on_area_entered):
			_interaction_area.area_entered.connect(_on_area_entered)

	var sb: Node = SignalBus if is_instance_valid(SignalBus) else get_node_or_null("/root/SignalBus")
	if is_instance_valid(sb):
		if sb.has_signal(&"day_night_changed") and not sb.day_night_changed.is_connected(_on_day_night_changed):
			sb.day_night_changed.connect(_on_day_night_changed)
		if sb.has_signal(&"combat_started") and not sb.combat_started.is_connected(_on_combat_started):
			sb.combat_started.connect(_on_combat_started)
		if sb.has_signal(&"combat_ended") and not sb.combat_ended.is_connected(_on_combat_ended):
			sb.combat_ended.connect(_on_combat_ended)

func _check_initial_is_night() -> bool:
	var game_state: Node = get_node_or_null("/root/GameState")
	if is_instance_valid(game_state) and "current_time_period" in game_state:
		return str(game_state.current_time_period) == "NIGHT"
	return false

func _on_day_night_changed(is_night: bool) -> void:
	if is_night_only:
		_evaluate_time_state(is_night)

func _evaluate_time_state(is_night: bool) -> void:
	if not is_night_only or is_night:
		_emerge_from_ground()
	else:
		_burrow_into_ground()

func _process(delta: float) -> void:
	if not is_active or not visible or _is_in_active_combat:
		return

	if is_instance_valid(GameState) and GameState.has_method("is_battle_in_progress") and GameState.is_battle_in_progress():
		return

	if not enemy_type.is_empty():
		_check_audio_proximity()

	# Continuously check player distance every frame regardless of direction/angle
	_check_player_distance()
	if _is_in_active_combat:
		return

	if enable_horror_aggro:
		if _process_horror_aggro(delta):
			return

	if _is_returning_home:
		var flat_home := Vector3(_spawn_world_pos.x, _origin_y, _spawn_world_pos.z)
		var flat_self := Vector3(global_position.x, _origin_y, global_position.z)
		_face_model_toward(flat_home)
		global_position = flat_self.move_toward(flat_home, return_home_speed * delta)
		global_position.y = _origin_y
		_play_animation(&"walk", true)
		_set_anim_speed(wander_walk_anim_speed if enable_feed_wander else 1.0)
		if global_position.distance_to(flat_home) <= 0.25:
			global_position = flat_home
			_is_returning_home = false
			_play_animation(&"idle", true)
		return

	if enable_feed_wander:
		_process_wander(delta)
		return

	if _is_moving:
		return

	_move_timer += delta
	if _move_timer >= movement_speed:
		_move_timer = 0.0
		_step_patrol()


func _process_horror_aggro(delta: float) -> bool:
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if not is_instance_valid(player):
		return false

	var flat_player := Vector3(player.global_position.x, _origin_y, player.global_position.z)
	var flat_self := Vector3(global_position.x, _origin_y, global_position.z)
	var dist: float = flat_self.distance_to(flat_player)

	var effective_aggro: float = aggro_range
	if is_instance_valid(GameState) and GameState.has_method("is_torch_lit") and bool(GameState.call("is_torch_lit")):
		effective_aggro += torch_aggro_bonus

	var gs: Node = get_node_or_null("/root/GameState")
	var player_safe: bool = is_instance_valid(gs) and gs.has_method(&"is_position_in_campfire_safe_zone") and bool(gs.call(&"is_position_in_campfire_safe_zone", player.global_position))

	if not _is_chasing:
		if player_safe:
			return false
		if dist <= effective_aggro and _has_outdoor_los(player):
			_is_returning_home = false
			_enter_chase(flat_player)
			return true
		return false

	# Already chasing
	var max_leash: float = maxf(lose_aggro_range, float(lose_aggro_tiles) * 2.0) if lose_aggro_tiles > 0 else lose_aggro_range
	if player_safe or dist > max_leash:
		_exit_chase()
		return false

	if _has_outdoor_los(player):
		_chase_memory_timer = aggro_timeout
	else:
		_chase_memory_timer -= delta
		if _chase_memory_timer <= 0.0:
			_exit_chase()
			return false

	_face_model_toward(flat_player)

	if _alert_pause_timer > 0.0:
		_alert_pause_timer -= delta
		if _alert_pause_timer <= 0.0:
			_is_doing_battlecry = false
		return true

	_thump_minotaur_charge(delta, dist)

	var next_pos: Vector3 = flat_self.move_toward(flat_player, chase_speed * delta)
	if is_instance_valid(gs) and gs.has_method(&"is_position_in_campfire_safe_zone") and bool(gs.call(&"is_position_in_campfire_safe_zone", next_pos, 0.5)):
		_exit_chase()
		return false

	global_position = next_pos
	global_position.y = _origin_y
	_play_animation(&"sprint", true)
	_set_anim_speed(clampf(chase_speed / (RUN_CLIP_SPEED * maxf(0.1, model_scale.y)), 0.6, 1.8))

	if global_position.distance_to(flat_player) <= encounter_radius:
		trigger_combat_encounter()
	return true


func _enter_chase(target_pos: Vector3) -> void:
	if _patrol_tween != null and _patrol_tween.is_running():
		_patrol_tween.kill()
	_stop_wander()
	_is_moving = false
	_is_returning_home = false
	_is_chasing = true
	_chase_memory_timer = aggro_timeout
	_charge_footfall_timer = MINOTAUR_CHARGE_FOOTFALL
	_face_model_toward(target_pos)
	_play_alert_sound()
	if is_instance_valid(SignalBus) and SignalBus.has_signal(&"camera_shake_requested"):
		SignalBus.camera_shake_requested.emit(0.2)

	var anim_player: AnimationPlayer = find_child("AnimationPlayer", true, false) as AnimationPlayer
	var can_battlecry: bool = is_instance_valid(anim_player) and not _resolve_animation_name(anim_player, &"battlecry").is_empty()
	if can_battlecry and battlecry_chance > 0.0 and randf() < battlecry_chance:
		_is_doing_battlecry = true
		_alert_pause_timer = maxf(battlecry_duration, alert_stagger_seconds)
		_set_anim_speed(1.0)
		_play_animation(&"battlecry", false)
	else:
		_is_doing_battlecry = false
		_alert_pause_timer = alert_stagger_seconds


func _exit_chase() -> void:
	_is_chasing = false
	_is_doing_battlecry = false
	_alert_pause_timer = 0.0
	_charge_footfall_timer = 0.0
	_set_anim_speed(1.0)
	var flat_home := Vector3(_spawn_world_pos.x, _origin_y, _spawn_world_pos.z)
	var flat_self := Vector3(global_position.x, _origin_y, global_position.z)
	if flat_self.distance_to(flat_home) > 0.4:
		_is_returning_home = true
		_face_model_toward(flat_home)
		_play_animation(&"walk", true)
	else:
		_is_returning_home = false
		_play_animation(&"idle", true)


## Each sprint stride raises camera trauma with how close the minotaur is. Peaks at 0.6 on contact.
func _thump_minotaur_charge(delta: float, dist: float) -> void:
	if enemy_type.to_lower() != "minotaur":
		return
	if not is_instance_valid(SignalBus) or not SignalBus.has_signal(&"camera_rumble_requested"):
		return
	_charge_footfall_timer -= delta
	if _charge_footfall_timer > 0.0:
		return
	_charge_footfall_timer = MINOTAUR_CHARGE_FOOTFALL
	var span: float = maxf(0.5, aggro_range - encounter_radius)
	var closeness: float = 1.0 - clampf((dist - encounter_radius) / span, 0.0, 1.0)
	var trauma: float = lerpf(MINOTAUR_CHARGE_SHAKE_FAR, MINOTAUR_CHARGE_SHAKE_CLOSE, closeness * closeness)
	SignalBus.camera_rumble_requested.emit(trauma)


func _face_model_toward(target_pos: Vector3) -> void:
	var model_node: Node3D = find_child("Model", true, false) as Node3D
	if is_instance_valid(model_node):
		var look_target := Vector3(target_pos.x, model_node.global_position.y, target_pos.z)
		if look_target.distance_squared_to(model_node.global_position) > 0.01:
			model_node.look_at(look_target, Vector3.UP)
			model_node.rotate_object_local(Vector3.UP, PI)


func _has_outdoor_los(player: Node3D) -> bool:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space_state == null:
		return true
	var from_pt: Vector3 = global_position + Vector3(0.0, 1.3, 0.0)
	var to_pt: Vector3 = player.global_position + Vector3(0.0, 1.3, 0.0)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1)
	if is_instance_valid(_static_body):
		query.exclude = [_static_body.get_rid()]
	var hit: Dictionary = space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var collider: Object = hit.get("collider")
	if collider == player or (collider is Node and (collider as Node).is_in_group(&"player")):
		return true
	return false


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
		_alert_audio.unit_size = 10.0
		_alert_audio.max_db = 4.0
		_alert_audio.bus = &"SFX" if AudioServer.get_bus_index("SFX") != -1 else &"Master"
		add_child(_alert_audio)

	_alert_audio.stream = stream
	_alert_audio.play()


func _set_anim_speed(scale_val: float) -> void:
	var anim_player: AnimationPlayer = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if is_instance_valid(anim_player):
		anim_player.speed_scale = scale_val

func _step_patrol() -> void:
	# Weak starter drones idle most of the time.
	if max_roam_tiles > 0 and randf() < 0.55:
		return

	if randf() < 0.4:
		_patrol_index = randi() % PATROL_OFFSETS.size()

	var offset: Vector2i = PATROL_OFFSETS[_patrol_index]
	var next_grid: Vector2i = get_grid_pos() + offset
	if max_roam_tiles > 0:
		var delta: Vector2i = next_grid - _spawn_grid
		if absi(delta.x) + absi(delta.y) > max_roam_tiles:
			# Face back toward spawn instead of wandering off.
			var back: Vector2i = _spawn_grid - get_grid_pos()
			if back == Vector2i.ZERO:
				return
			if absi(back.x) >= absi(back.y):
				offset = Vector2i(signi(back.x), 0)
			else:
				offset = Vector2i(0, signi(back.y))
			next_grid = get_grid_pos() + offset
			delta = next_grid - _spawn_grid
			if absi(delta.x) + absi(delta.y) > max_roam_tiles:
				return

	var target_pos: Vector3 = global_position + Vector3(offset.x * 2.0, 0.0, offset.y * 2.0)
	target_pos.y = _origin_y

	var model_node: Node3D = find_child("Model", true, false) as Node3D
	if is_instance_valid(model_node):
		var look_target := Vector3(target_pos.x, model_node.global_position.y, target_pos.z)
		if look_target.distance_squared_to(model_node.global_position) > 0.01:
			model_node.look_at(look_target, Vector3.UP)
			model_node.rotate_object_local(Vector3.UP, PI)

	_is_moving = true
	_play_animation(&"walk", true)

	var tween: Tween = create_tween()
	_patrol_tween = tween
	tween.tween_property(self, "global_position", target_pos, 0.6) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)

	tween.finished.connect(func() -> void:
		_is_moving = false
		_play_animation(&"idle", true)
		_check_player_distance()
	, CONNECT_ONE_SHOT)

## Feeding wander: one action at a time until its timer or stroll ends, then a new random one.
## Spotting the party goes through _enter_chase, which drops whatever this was doing.
func _process_wander(delta: float) -> void:
	match _wander_action:
		WanderAction.WALK:
			_turn_model_toward(_wander_target, delta)
			global_position = global_position.move_toward(_wander_target, wander_walk_speed * delta)
			if global_position.distance_to(_wander_target) > 0.01:
				return
			_wander_steps_left -= 1
			if _wander_steps_left > 0 and _aim_at_open_cell():
				return
		WanderAction.IDLE, WanderAction.FEED:
			_wander_timer -= delta
			if _wander_timer > 0.0:
				return
			if _wander_action == WanderAction.FEED and randf() < feed_repeat_chance:
				_begin_wander_action(WanderAction.FEED)
				return
	_begin_wander_action(pick_wander_action(randf(), _wander_action,
			wander_idle_weight, wander_walk_weight, wander_feed_weight))


## Weighted choice for a roll of 0-1. Never the action that just ended, so it keeps changing.
static func pick_wander_action(roll: float, last: WanderAction, idle_weight: float, walk_weight: float, feed_weight: float) -> WanderAction:
	var weights: Dictionary[WanderAction, float] = {
		WanderAction.IDLE: idle_weight, WanderAction.WALK: walk_weight, WanderAction.FEED: feed_weight,
	}
	weights.erase(last)
	var total: float = 0.0
	for action: WanderAction in weights:
		total += weights[action]
	var left: float = roll * total
	for action: WanderAction in weights:
		left -= weights[action]
		if left < 0.0:
			return action
	return WanderAction.IDLE


func _begin_wander_action(action: WanderAction) -> void:
	var anim_player: AnimationPlayer = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if is_instance_valid(anim_player):
		anim_player.playback_default_blend_time = WANDER_BLEND_SECONDS
	_wander_action = action
	_set_anim_speed(1.0)
	if action == WanderAction.WALK:
		_wander_steps_left = randi_range(1, wander_max_steps)
		if _aim_at_open_cell():
			_set_anim_speed(wander_walk_anim_speed)
			_play_animation(&"walk", true)
			return
	elif action == WanderAction.FEED and is_instance_valid(anim_player):
		var clip: StringName = _resolve_animation_name(anim_player, &"feed")
		if not clip.is_empty():
			_wander_timer = anim_player.get_animation(clip).length
			if anim_player.current_animation == clip:
				anim_player.seek(0.0)
			_play_animation(&"feed", false)
			return
	# Boxed in, or no feed clip: stand still for a while instead.
	_wander_action = WanderAction.IDLE
	_wander_timer = randf_range(wander_idle_seconds.x, wander_idle_seconds.y)
	_play_animation(&"wander_idle", true)


func _stop_wander() -> void:
	if _wander_action == WanderAction.NONE:
		return
	_wander_action = WanderAction.NONE
	_set_anim_speed(1.0)
	_play_animation(&"idle", true)
	var anim_player: AnimationPlayer = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if is_instance_valid(anim_player):
		anim_player.playback_default_blend_time = 0.1


## Picks the next cell of a stroll. Prefers walking on, and only turns back at a dead end.
func _aim_at_open_cell() -> bool:
	var from: Vector2i = _cell_at(global_position)
	_wander_home_cell = _cell_at(_spawn_world_pos)
	var ahead: Array[Vector2i] = []
	for offset: Vector2i in PATROL_OFFSETS:
		var from_home: Vector2i = from + offset - _wander_home_cell
		if absi(from_home.x) + absi(from_home.y) <= wander_radius_tiles and _is_open_cell(from + offset):
			ahead.append(offset)
	if ahead.size() > 1:
		ahead.erase(-_wander_direction)
	if ahead.is_empty():
		return false
	if not (ahead.has(_wander_direction) and randf() < 0.5):
		_wander_direction = ahead.pick_random() as Vector2i
	_wander_target = _cell_center(from + _wander_direction)
	return true


func _find_map_manager() -> MapManager:
	if not is_instance_valid(_map_manager) and is_inside_tree():
		_map_manager = get_tree().root.find_child("MapManager", true, false) as MapManager
	return _map_manager


func _cell_at(world_pos: Vector3) -> Vector2i:
	var map: MapManager = _find_map_manager()
	if map == null:
		return Vector2i(roundi(world_pos.x / 2.0), roundi(world_pos.z / 2.0))
	var cell: Vector3i = map.world_to_grid(world_pos)
	return Vector2i(cell.x, cell.z)


func _cell_center(cell: Vector2i) -> Vector3:
	var map: MapManager = _find_map_manager()
	var center: Vector3 = Vector3(cell.x * 2.0, 0.0, cell.y * 2.0) if map == null else map.grid_to_world(Vector3i(cell.x, 0, cell.y))
	return Vector3(center.x, _origin_y, center.z)


## Same rule as the party's own steps, plus there must be floor under it.
func _is_open_cell(cell: Vector2i) -> bool:
	var map: MapManager = _find_map_manager()
	if map == null:
		return true
	var map_cell := Vector3i(cell.x, 0, cell.y)
	if is_instance_valid(map.floor_grid) and map.floor_grid.get_cell_item(map_cell) == GridMap.INVALID_CELL_ITEM:
		return false
	return not map.is_tile_blocked(map_cell)


func _turn_model_toward(target_pos: Vector3, delta: float) -> void:
	var model_node: Node3D = find_child("Model", true, false) as Node3D
	var heading := Vector2(target_pos.x - global_position.x, target_pos.z - global_position.z)
	if is_instance_valid(model_node) and heading.length_squared() > 0.0001:
		model_node.global_rotation.y = rotate_toward(model_node.global_rotation.y, heading.angle_to(Vector2.DOWN), WANDER_TURN_SPEED * delta)


func _check_player_distance() -> void:
	if _is_in_active_combat or not is_active or not visible:
		return

	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if not is_instance_valid(player):
		player = get_viewport().get_camera_3d()

	if is_instance_valid(player):
		var dist: float = global_position.distance_to(player.global_position)
		if dist <= encounter_radius:
			trigger_combat_encounter()

func _check_audio_proximity() -> void:
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if not is_instance_valid(player):
		player = get_viewport().get_camera_3d()
	
	if is_instance_valid(player):
		var dist: float = global_position.distance_to(player.global_position)
		var audio_mgr: Node = get_node_or_null("/root/AudioManager")
		if is_instance_valid(audio_mgr) and audio_mgr.has_method("sync_nearby_enemy_loops"):
			if dist <= 12.0:
				var nearby_types: Array[String] = [enemy_type]
				audio_mgr.sync_nearby_enemy_loops(nearby_types)

func _on_body_entered(body: Node) -> void:
	if not is_active or _is_in_active_combat:
		return
	if body.is_in_group(&"player") or body.name == "Player" or body.name.begins_with("Player") or body is CharacterBody3D:
		trigger_combat_encounter()

func _on_area_entered(area: Area3D) -> void:
	if not is_active or _is_in_active_combat:
		return
	var parent_node: Node = area.get_parent()
	if area.is_in_group(&"player") or (is_instance_valid(parent_node) and parent_node.is_in_group(&"player")):
		trigger_combat_encounter()

func can_ambush_camp(player: Node3D) -> bool:
	if not is_active or _is_in_active_combat or not is_visible_in_tree() or is_queued_for_deletion():
		return false
	if enemy_data == null and enemy_group.is_empty():
		return false
	return global_position.distance_to(player.global_position) <= 24.0 and _has_outdoor_los(player)


func trigger_combat_encounter(rest_ambush: bool = false) -> void:
	if _is_in_active_combat or not is_active or not visible:
		return
	if is_instance_valid(GameState) and GameState.has_method("can_begin_encounter") and not GameState.can_begin_encounter():
		return

	_is_in_active_combat = true

	# Sampled before the party is turned to face the fight.
	var caught_from_behind: bool = rest_ambush or BattleFacing.party_is_facing_away(get_tree(), global_position)

	# Dungeons: fade into the battle room. Elsewhere: turn the party to face this enemy first
	# (battle models appear in front of the camera).
	await BattleArena.prepare_party(get_tree(), global_position)
	if not is_inside_tree():
		return
	var cm: Node = get_tree().root.get_node_or_null("CombatManager")
	if is_instance_valid(cm) and bool(cm.get("is_combat_active")):
		_is_in_active_combat = false
		return
	hide()

	if enemy_group.is_empty() and is_instance_valid(enemy_data):
		enemy_group.append(enemy_data)

	if caught_from_behind and is_instance_valid(GameLogger):
		GameLogger.combat("Ambush! The party was caught off guard.")
	CombatMath.apply_meeting_ambush(enemy_group, caught_from_behind)

	var party_slots: Array = []
	var gs: Node = get_node_or_null("/root/GameState")
	if is_instance_valid(gs) and "current_party" in gs and gs.current_party != null:
		if "slots" in gs.current_party:
			party_slots = gs.current_party.slots

	var sb: Node = SignalBus if is_instance_valid(SignalBus) else get_node_or_null("/root/SignalBus")
	if is_instance_valid(sb) and sb.has_signal(&"combat_started"):
		sb.combat_started.emit(enemy_group, party_slots, "SOUTH")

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
				if item == self or enemy_group.has(item):
					is_target = true
					break
	elif enemy_payload is Object and is_instance_valid(enemy_payload):
		if enemy_payload == self or enemy_group.has(enemy_payload):
			is_target = true

	if is_target:
		_is_in_active_combat = true
		hide()

func _on_combat_ended(victory: bool) -> void:
	if not _is_in_active_combat:
		return

	if victory:
		queue_free()
	else:
		_is_in_active_combat = false
		show()

func _burrow_into_ground() -> void:
	if _current_tween and _current_tween.is_running():
		_current_tween.kill()
	if _is_chasing:
		_exit_chase()

	is_active = false
	if is_in_group(&"world_enemies"):
		remove_from_group(&"world_enemies")
	if is_instance_valid(_interaction_area):
		_interaction_area.monitoring = false
		_interaction_area.monitorable = false
	if is_instance_valid(_static_body):
		_static_body.process_mode = PROCESS_MODE_DISABLED

	_current_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_current_tween.tween_property(self, "global_position:y", _origin_y - burrow_depth, transition_duration)
	_current_tween.tween_callback(func() -> void:
		visible = false
	)

func _emerge_from_ground() -> void:
	if _current_tween and _current_tween.is_running():
		_current_tween.kill()

	visible = true
	_current_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_current_tween.tween_property(self, "global_position:y", _origin_y, transition_duration)
	_current_tween.tween_callback(func() -> void:
		is_active = true
		if not is_in_group(&"world_enemies"):
			add_to_group(&"world_enemies")
		if is_instance_valid(_interaction_area):
			_interaction_area.monitoring = true
			_interaction_area.monitorable = true
		if is_instance_valid(_static_body):
			_static_body.process_mode = PROCESS_MODE_INHERIT
		_stop_wander()
		_play_animation(&"idle", true)
		_check_player_distance()
	)

func _play_animation(action_key: StringName, loop: bool = true) -> void:
	var anim_player: AnimationPlayer = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not is_instance_valid(anim_player):
		return

	var resolved_anim: StringName = _resolve_animation_name(anim_player, action_key)
	if resolved_anim.is_empty():
		return

	var anim: Animation = anim_player.get_animation(resolved_anim)
	if is_instance_valid(anim):
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE

	if anim_player.current_animation != resolved_anim:
		anim_player.play(resolved_anim, maxf(ANIM_BLEND_SECONDS, anim_player.playback_default_blend_time))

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
