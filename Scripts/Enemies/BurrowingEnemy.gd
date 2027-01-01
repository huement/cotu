# res://Scripts/Enemies/BurrowingEnemy.gd
class_name BurrowingEnemy
extends OutdoorEnemy
## An outdoor enemy that sleeps under the ground by day and digs itself out at night.
## At nightfall some come up on their own after a random wait; the rest (lurk_chance) stay hidden
## until the party walks close, so the party sees them break the surface.
## Needs a "Dirt" CPUParticles3D child. Used by Scenes/Enemies/GlowCrabNightEnemy.tscn.

@export_group("Burrowing")
## How many copies of enemy_data are in the fight (random between x and y).
@export var pack_size: Vector2i = Vector2i(1, 3)
## Chance to stay hidden until the party comes within emerge_distance.
@export_range(0.0, 1.0, 0.05) var lurk_chance: float = 0.5
## The party this close (meters) always brings it up. Keep it above aggro_range, so the party sees
## it climb out before it attacks.
@export_range(2.0, 30.0, 0.5) var emerge_distance: float = 11.0
## Seconds after nightfall before the ones that do not lurk come up.
@export var emerge_wait: Vector2 = Vector2(2.0, 20.0)
## How far the body tips back while it claws its way up.
@export_range(0.0, 80.0, 1.0) var emerge_tilt_degrees: float = 35.0

@onready var _dirt: CPUParticles3D = $Dirt as CPUParticles3D

var _is_waiting: bool = false
## False while loading, so a level opened by day does not show everything digging itself in.
var _is_placed: bool = false
var _wait_timer: float = 0.0


func _ready() -> void:
	if enemy_group.is_empty() and enemy_data != null:
		for i: int in randi_range(pack_size.x, pack_size.y):
			enemy_group.append(enemy_data.duplicate(true))
	super()
	_is_placed = true


func _check_initial_is_night() -> bool:
	# The clock itself: the time label only says NIGHT some time after dusk.
	return DayNightCycle.is_night_at(GameState.world_time)


func _evaluate_time_state(is_night: bool) -> void:
	if is_night_only and not is_night:
		_is_waiting = false
		if is_active and visible and _is_placed:
			_kick_up_dirt()
			_burrow_into_ground()
		else:
			_hide_below()
		return
	_hide_below()
	_is_waiting = true
	_wait_timer = INF if randf() < lurk_chance else randf_range(emerge_wait.x, emerge_wait.y)


func _process(delta: float) -> void:
	if not _is_waiting:
		super(delta)
		return
	if GameState.is_battle_in_progress():
		return
	_wait_timer -= delta
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var is_near: bool = player != null and _flat_distance_to(player.global_position) <= emerge_distance
	if is_near or _wait_timer <= 0.0:
		_is_waiting = false
		_emerge_from_ground()


func _flat_distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


## Straight to the buried state, with nothing to see.
func _hide_below() -> void:
	_burrow_into_ground()
	_current_tween.kill()
	global_position.y = _origin_y - burrow_depth
	visible = false


func _emerge_from_ground() -> void:
	super()
	_kick_up_dirt()
	_play_animation(&"walk", true)
	_set_anim_speed(2.5)
	var sounds: EnemyBodySounds = get_node_or_null(^"BodySounds") as EnemyBodySounds
	if sounds != null:
		sounds.growl()
	var model: Node3D = get_node_or_null(^"Model") as Node3D
	if model != null:
		model.rotation = Vector3(-deg_to_rad(emerge_tilt_degrees), randf() * TAU, 0.0)
		create_tween().tween_property(model, "rotation:x", 0.0, transition_duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _kick_up_dirt() -> void:
	_dirt.global_position = Vector3(global_position.x, _origin_y + 0.05, global_position.z)
	_dirt.restart()
