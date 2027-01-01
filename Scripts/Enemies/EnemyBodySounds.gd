# res://Scripts/Enemies/EnemyBodySounds.gd
class_name EnemyBodySounds
extends Node3D
## Footsteps and growls for an enemy walking around the map (not in battle).
## WorldEnemy and OutdoorEnemy attach one to themselves; it only watches how far the enemy moved,
## so every way of walking (patrol, chase, wander, going home) gets footsteps.
##
## Plays Audio/Enemies/<type>_footstep.mp3 while it moves and now and then <type>_growl.mp3 while it
## stands still. Battle sounds (_attack, _damage, _death, _yell) belong to CombatManager and
## EnemyVisualManager.

## Enemy types that use the full sound set. Types missing here keep their old sounds, even where a
## matching file exists (zombie_footstep.mp3, zombie_damage.mp3...).
const VOICED_TYPES: Array[String] = ["flesh"]

const SOUND_DIR: String = "res://Audio/Enemies/"
const HEARING_RANGE: float = 16.0
## Metres walked per footstep, and the shortest time between two (a chase covers ground fast).
const STRIDE: float = 0.5
const MIN_STEP_SECONDS: float = 0.2
## A bigger jump than this in one frame is a teleport, not walking.
const MAX_FRAME_MOVE: float = 1.5
const GROWL_WAIT: Vector2 = Vector2(8.0, 22.0)
## Shortest gap between growls of two different enemies, so a pack does not growl as a choir.
const GROWL_GAP_MSEC: int = 9000

static var _last_growl_msec: int = -GROWL_GAP_MSEC

var _steps: AudioStreamPlayer3D = null
var _growl: AudioStreamPlayer3D = null
var _last_pos: Vector3 = Vector3.ZERO
var _walked: float = 0.0
var _since_step: float = 0.0
var _growl_timer: float = 0.0


static func has_voice(enemy_type: String) -> bool:
	return VOICED_TYPES.has(enemy_type.to_lower().strip_edges())


## Adds the sounds to a map enemy. Does nothing for types without the full sound set.
static func attach(enemy: Node3D, enemy_type: String) -> void:
	if not has_voice(enemy_type):
		return
	var sounds := EnemyBodySounds.new()
	sounds.name = "BodySounds"
	sounds._setup(enemy_type.to_lower().strip_edges())
	enemy.add_child(sounds)


func _setup(key: String) -> void:
	_steps = _make_player(key + "_footstep", -4.0)
	_steps.max_polyphony = 3
	_growl = _make_player(key + "_growl", 0.0)
	_growl_timer = randf_range(GROWL_WAIT.x * 0.4, GROWL_WAIT.y)


func _make_player(file: String, volume: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = load(SOUND_DIR + file + ".mp3") as AudioStream
	player.volume_db = volume
	player.unit_size = 5.0
	player.max_distance = HEARING_RANGE * 1.5
	player.bus = &"SFX" if AudioServer.get_bus_index("SFX") != -1 else &"Master"
	add_child(player)
	return player


func _ready() -> void:
	_last_pos = global_position


func _process(delta: float) -> void:
	var moved: Vector3 = global_position - _last_pos
	moved.y = 0.0
	_last_pos = global_position
	_since_step += delta
	if not is_visible_in_tree() or GameState.is_battle_in_progress():
		_growl.stop()
		return

	var distance: float = moved.length()
	if distance > MAX_FRAME_MOVE:
		return
	if distance > 0.001:
		_walked += distance
		if _walked >= STRIDE and _since_step >= MIN_STEP_SECONDS:
			_walked = 0.0
			_since_step = 0.0
			_steps.pitch_scale = randf_range(0.85, 1.15)
			_steps.play()
		return

	_growl_timer -= delta
	if _growl_timer <= 0.0:
		_growl_timer = randf_range(GROWL_WAIT.x, GROWL_WAIT.y)
		_try_growl()


func _try_growl() -> void:
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null or player.global_position.distance_to(global_position) > HEARING_RANGE:
		return
	if Time.get_ticks_msec() - _last_growl_msec < GROWL_GAP_MSEC:
		return
	growl()


## Growls now, no matter how long ago the last one was.
func growl() -> void:
	_last_growl_msec = Time.get_ticks_msec()
	_growl.pitch_scale = randf_range(0.9, 1.1)
	_growl.play()
