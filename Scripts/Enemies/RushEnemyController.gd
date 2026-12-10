# res://Scripts/Enemies/RushEnemyController.gd
class_name RushEnemyController
extends Node3D

## An enemy that bursts out of a wall when the party steps into its TriggerArea, yells,
## sprints at the party and starts a battle on contact.
##
## Placement: put this node on the floor RIGHT IN FRONT of the wall it comes out of, rotated
## so its local +Z (blue arrow) points AWAY from the wall. Then move/resize the child
## TriggerArea box (right-click the instance > Editable Children to edit it in a level).
##
## The battle model is spawned by EnemyVisualManager centered in front of the camera, so it
## doesn't matter which side the rusher came from.

enum AudioMode {
	## One clip (yell + footsteps). The rush is timed so the hit lands as the clip ends.
	CAPTURE_CLIP,
	## Yell first, then loop the running sound until the enemy reaches the party.
	YELL_THEN_RUN_LOOP,
}

enum State { IDLE, EMERGING, TAUNTING, RUSHING, IMPACT, IN_COMBAT, RETREATING, DEFEATED }

const DEFAULT_CAPTURE: AudioStream = preload("res://Audio/Enemies/azure_capture.mp3")
const DEFAULT_YELL: AudioStream = preload("res://Audio/Enemies/azure_yell.mp3")
const DEFAULT_RUN: AudioStream = preload("res://Audio/Enemies/gravel_run.mp3")

@export_group("Encounter")
@export var enemy_data: EnemyData
## Optional level override (0 = use map metadata or EnemyData.base_level).
@export var level: int = 0
## How many copies of enemy_data are in the fight (ignored if enemy_group is filled in).
@export_range(1, 6) var pack_size: int = 1
## Optional explicit list of enemies for the battle.
@export var enemy_group: Array[Resource] = []

@export_group("Emerge")
## How far inside the wall the enemy starts before stepping out.
@export var emerge_distance: float = 1.2
@export var emerge_time: float = 0.35
## Time spent yelling / taunting before the sprint (CAPTURE_CLIP mode).
## In YELL_THEN_RUN_LOOP mode the taunt lasts at least as long as the yell sound.
@export var taunt_time: float = 1.2
## Raise/lower the model relative to this node.
@export var model_y_offset: float = 0.0
## Start solid black when emerging (like rising from mud/shadow) and fade to normal textures.
@export var emerge_shadow_fade: bool = true
@export_range(0.1, 3.0, 0.05) var emerge_shadow_fade_time: float = 1.15

@export_group("Rush")
@export var audio_mode: AudioMode = AudioMode.CAPTURE_CLIP
@export var capture_sound: AudioStream = DEFAULT_CAPTURE
@export var yell_sound: AudioStream = DEFAULT_YELL
@export var run_loop_sound: AudioStream = DEFAULT_RUN
## Optional alternate emerge sounds; one may replace the capture/yell clip at random.
@export var alt_emerge_sounds: Array[AudioStream] = []
@export_range(0.0, 1.0) var alt_emerge_chance: float = 0.5
var _used_alt_emerge: bool = false
## Seconds of the capture clip that play AFTER the enemy reaches the party (the impact beat).
@export var capture_tail: float = 0.3
## Sprint speed in YELL_THEN_RUN_LOOP mode (meters per second).
@export var run_speed: float = 6.0
## The enemy stops this far in front of the camera. Keep equal to the enemy's combat_forward_distance.
@export var stop_distance: float = 2.5
## Speed (m/s) at which the sprint animation plays at normal speed.
@export var sprint_anim_reference_speed: float = 4.0
@export_range(-30.0, 12.0, 0.5) var audio_volume_db: float = 0.0
## Positional audio: footsteps get louder as it closes in.
@export var use_3d_audio: bool = true
@export var impact_shake: float = 0.6

@export_group("Torch")
## When the torch mechanic exists: a lit torch makes the enemy stop, sink and skip the battle.
@export var repelled_by_torch: bool = true
@export var sink_time: float = 1.0
## After sinking, the enemy can ambush again the next time the party enters the area.
@export var rearm_after_retreat: bool = true

@export_group("Chase Escape")
## Freeze the party during the ambush (GloomReach Enraged Azurian). Off for escapable marsh rushers.
@export var lock_player_movement: bool = true
## Rise from under the ground at home instead of stepping out of a wall.
@export var emerge_from_ground: bool = false
## When rising from the ground and the anim pack has a "stand" clip (Stand.glb), play it
## and slowly raise the model while it plays so it looks like it crawls out of the mud.
@export var use_stand_clip_for_ground_emerge: bool = true
## How far below the ground the model starts when using the stand clip.
@export var stand_emerge_depth: float = 1.2
## Playback speed of the stand clip (higher = faster crawl-out, shorter rise).
@export_range(0.25, 3.0, 0.05) var stand_anim_speed: float = 1.0
## Continuously retarget the player's current position while rushing (escapable chase).
@export var retarget_while_rushing: bool = false
## Max seconds spent rushing before giving up. 0 = unlimited (cinematic one-shot rush).
@export var max_chase_time: float = 0.0
## If chase time runs out without catching the party, sink and skip the battle.
@export var sink_on_chase_timeout: bool = false
## How close (meters) the rusher must get to the player to count as a catch when retargeting.
@export var catch_distance: float = 2.5

signal ambush_finished(caught: bool)

var _state: State = State.IDLE
var _serial: int = 0
var _home: Vector3 = Vector3.ZERO
var _player: Node3D = null

var _pivot: Node3D = null
var _model: Node3D = null
var _anim: AnimationPlayer = null
var _audio: Node = null # AudioStreamPlayer3D or AudioStreamPlayer
var _area: Area3D = null

var _rush_from: Vector3 = Vector3.ZERO
var _rush_target: Vector3 = Vector3.ZERO
var _rush_elapsed: float = 0.0
var _rush_duration: float = 1.0
var _rush_accelerates: bool = true
var _chase_elapsed: float = 0.0
var _escape_sink: bool = false
var _rise_time: float = 0.0


func _ready() -> void:
	_area = get_node_or_null("TriggerArea") as Area3D
	_home = global_position
	_pivot = get_node_or_null("ModelPivot") as Node3D
	if not is_instance_valid(_pivot):
		_pivot = Node3D.new()
		_pivot.name = "ModelPivot"
		add_child(_pivot)
	_pivot.visible = false

	_build_model()
	_build_audio()
	_build_enemy_group()

	if is_instance_valid(_area) and not _area.body_entered.is_connected(_on_body_entered):
		_area.body_entered.connect(_on_body_entered)
	if is_instance_valid(SignalBus) and not SignalBus.combat_ended.is_connected(_on_combat_ended):
		SignalBus.combat_ended.connect(_on_combat_ended)


# ==============================================================================
# SETUP
# ==============================================================================
func _build_model() -> void:
	if not is_instance_valid(enemy_data):
		push_warning("RushEnemyController '%s': enemy_data is null." % name)
		return

	if "battle_anim_dir" in enemy_data:
		var anim_dir: String = str(enemy_data.get("battle_anim_dir")).strip_edges()
		if not anim_dir.is_empty() and EnemyAnimPackLoader.has_pack(anim_dir):
			_model = EnemyAnimPackLoader.instantiate_battle_model(anim_dir)

	if not is_instance_valid(_model):
		if not is_instance_valid(enemy_data.model_scene):
			push_warning("RushEnemyController '%s': enemy_data has no model_scene." % name)
			return
		_model = enemy_data.model_scene.instantiate() as Node3D
		EnemyAnimPackLoader.ensure_skinned_cull_bounds(_model)

	_pivot.add_child(_model)
	# Same size as the battle model so nothing pops when the fight starts
	_model.scale = enemy_data.model_scale if enemy_data.model_scale != Vector3.ZERO else Vector3.ONE
	# Pivot's -Z looks at the target; most GLBs face +Z, so turn the mesh around (same as battle)
	_model.rotation.y = deg_to_rad(enemy_data.combat_yaw_offset_degrees)
	_model.position.y = model_y_offset

	if is_instance_valid(enemy_data.custom_material):
		_apply_material_recursive(_model, enemy_data.custom_material)

	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer


func _apply_material_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_material_recursive(child, mat)


func _build_audio() -> void:
	var bus: StringName = &"SFX" if AudioServer.get_bus_index("SFX") != -1 else &"Master"
	if use_3d_audio:
		var p3d := AudioStreamPlayer3D.new()
		p3d.unit_size = 8.0
		p3d.max_db = 6.0
		p3d.volume_db = audio_volume_db
		p3d.bus = bus
		_pivot.add_child(p3d)
		_audio = p3d
	else:
		var p2d := AudioStreamPlayer.new()
		p2d.volume_db = audio_volume_db
		p2d.bus = bus
		add_child(p2d)
		_audio = p2d


func _build_enemy_group() -> void:
	if enemy_group.is_empty() and is_instance_valid(enemy_data):
		for i in range(pack_size):
			enemy_group.append(enemy_data.duplicate(true) if pack_size > 1 else enemy_data)
	var e_type: String = enemy_data.enemy_type if is_instance_valid(enemy_data) else ""
	var effective_level: int = level if level > 0 else CombatMath.resolve_map_enemy_level(get_tree(), e_type)
	if effective_level > 0:
		CombatMath.apply_level_override_to_group(enemy_group, effective_level)


# ==============================================================================
# TRIGGER
# ==============================================================================
func _on_body_entered(body: Node) -> void:
	if _state != State.IDLE or not _is_player(body):
		return
	if enemy_group.is_empty():
		push_warning("RushEnemyController '%s': no enemy_data / enemy_group set, so no ambush (would be an empty battle)." % name)
		return
	if bool(CombatManager.get("is_combat_active")):
		return
	if GameState.has_method("can_begin_encounter") and not GameState.can_begin_encounter():
		return
	_start_ambush(body as Node3D)


## Public entry for spawners that start the ambush without a TriggerArea.
func start_ambush_at(player: Node3D) -> void:
	if _state != State.IDLE or not is_instance_valid(player):
		return
	if enemy_group.is_empty():
		push_warning("RushEnemyController '%s': no enemy_data / enemy_group set, so no ambush (would be an empty battle)." % name)
		return
	if bool(CombatManager.get("is_combat_active")):
		return
	if GameState.has_method("can_begin_encounter") and not GameState.can_begin_encounter():
		return
	_home = global_position
	_start_ambush(player)


func _is_player(body: Node) -> bool:
	return body.is_in_group(&"player") or body.name == "Player" or body is DungeonPlayer


func _start_ambush(player: Node3D) -> void:
	_serial += 1
	var serial: int = _serial
	_player = player
	_state = State.EMERGING
	_escape_sink = false
	_chase_elapsed = 0.0

	# Freeze the party and stop other enemies from starting a fight mid-rush
	if lock_player_movement and is_instance_valid(_player) and _player.has_method("set_movement_locked"):
		_player.call("set_movement_locked", true)
	if GameState.has_method("lock_encounters"):
		GameState.lock_encounters(30.0)

	var label: String = _display_name()
	var stand_anim: StringName = _resolve_stand_anim() if emerge_from_ground else &""
	var rise_time: float = emerge_time
	if not stand_anim.is_empty():
		GameLogger.combat("%s crawls out of the mud!" % label)
		_pivot.global_position = _home + Vector3.DOWN * stand_emerge_depth
		rise_time = _anim.get_animation(stand_anim).length / maxf(0.01, stand_anim_speed)
	elif emerge_from_ground:
		GameLogger.combat("%s rises from the mud!" % label)
		_pivot.global_position = _home + Vector3.DOWN * emerge_distance
	else:
		GameLogger.combat("%s bursts out of the rock!" % label)
		# Start inside the wall and step out of it
		var out_dir: Vector3 = global_basis.z
		out_dir.y = 0.0
		out_dir = out_dir.normalized() if out_dir.length_squared() > 0.0001 else Vector3.BACK
		_pivot.global_position = _home - out_dir * emerge_distance

	_pivot.visible = true
	if emerge_shadow_fade:
		_play_emerge_shadow_fade()
	_face_toward(_player.global_position)
	if not stand_anim.is_empty():
		_anim.get_animation(stand_anim).loop_mode = Animation.LOOP_NONE
		_anim.speed_scale = stand_anim_speed
		_anim.play(stand_anim)
	else:
		_play_anim(&"idle", true)

	# Stand-up crawl: hold the yell until it's out of the ground, right before the chase
	if stand_anim.is_empty():
		_play_emerge_yell()

	var tween: Tween = create_tween()
	if stand_anim.is_empty():
		tween.tween_property(_pivot, "global_position", _home, maxf(0.01, rise_time)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		# Slow, steady climb that tracks the stand-up clip, easing in at the top
		tween.tween_property(_pivot, "global_position", _home, maxf(0.01, rise_time)) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Seconds of the emerge clip already played when the rise ends (0 when the yell waits for the crawl)
	_rise_time = rise_time if stand_anim.is_empty() else 0.0
	await get_tree().create_timer(rise_time).timeout
	if serial != _serial:
		return
	if is_instance_valid(_anim):
		_anim.speed_scale = 1.0
	if _should_retreat():
		_retreat(serial)
		return
	if not stand_anim.is_empty():
		_play_emerge_yell()

	# Yell / taunt
	_state = State.TAUNTING
	_face_toward(_player.global_position)
	_play_anim(&"taunt", true)
	var taunt: float = taunt_time
	if audio_mode == AudioMode.YELL_THEN_RUN_LOOP and is_instance_valid(yell_sound):
		taunt = maxf(taunt_time, yell_sound.get_length())
	await get_tree().create_timer(taunt).timeout
	if serial != _serial:
		return
	if _should_retreat():
		_retreat(serial)
		return

	_begin_rush()


func _begin_rush() -> void:
	_state = State.RUSHING
	_rush_from = _pivot.global_position
	_rush_target = _compute_rush_target()
	_rush_elapsed = 0.0
	_chase_elapsed = 0.0
	var distance: float = _rush_from.distance_to(_rush_target)

	if retarget_while_rushing:
		# Continuous chase: move at run_speed toward the live player position.
		_rush_duration = maxf(0.3, distance / maxf(0.5, run_speed))
		_rush_accelerates = false
		if audio_mode == AudioMode.YELL_THEN_RUN_LOOP or _used_alt_emerge or not is_instance_valid(capture_sound):
			_play_sound(run_loop_sound, true)
	elif audio_mode == AudioMode.CAPTURE_CLIP and not _used_alt_emerge and is_instance_valid(capture_sound):
		# Arrive so the hit lands capture_tail seconds before the clip ends
		var remaining: float = capture_sound.get_length() - _rise_time - taunt_time - capture_tail
		_rush_duration = maxf(0.6, remaining)
		_rush_accelerates = true
	else:
		_rush_duration = maxf(0.3, distance / maxf(0.5, run_speed))
		_rush_accelerates = false
		_play_sound(run_loop_sound, true)

	_play_anim(&"sprint", true)


## Stops stop_distance in front of the camera, so the runner ends up where the battle model appears.
## When retarget_while_rushing, aims at the player's current position instead.
func _compute_rush_target() -> Vector3:
	if retarget_while_rushing and is_instance_valid(_player):
		var chase_target: Vector3 = _player.global_position
		chase_target.y = _home.y
		return chase_target

	var camera: Camera3D = get_viewport().get_camera_3d()
	var origin: Vector3 = _player.global_position if is_instance_valid(_player) else _home
	var forward: Vector3 = Vector3.FORWARD
	if is_instance_valid(camera):
		origin = camera.global_position
		forward = -camera.global_basis.z
	elif is_instance_valid(_player):
		forward = -_player.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	var target: Vector3 = origin + forward * stop_distance
	target.y = _home.y
	return target


func _process(delta: float) -> void:
	if _state != State.RUSHING:
		return

	if _should_retreat():
		_retreat(_serial)
		return

	if retarget_while_rushing:
		_process_retarget_chase(delta)
		return

	_rush_elapsed += delta
	var t: float = clampf(_rush_elapsed / _rush_duration, 0.0, 1.0)
	# Capture clip: start slow, build up as the footsteps get louder
	var eased: float = pow(t, 1.6) if _rush_accelerates else t

	var previous: Vector3 = _pivot.global_position
	_pivot.global_position = _rush_from.lerp(_rush_target, eased)
	_face_toward(_rush_target)

	if is_instance_valid(_anim) and delta > 0.0:
		var speed: float = previous.distance_to(_pivot.global_position) / delta
		_anim.speed_scale = clampf(speed / maxf(0.1, sprint_anim_reference_speed), 0.7, 1.8)

	if t >= 1.0:
		_on_reached_party(_serial)


func _process_retarget_chase(delta: float) -> void:
	_chase_elapsed += delta
	if sink_on_chase_timeout and max_chase_time > 0.0 and _chase_elapsed >= max_chase_time:
		_escape_sink = true
		_retreat(_serial)
		return

	if not is_instance_valid(_player):
		_escape_sink = true
		_retreat(_serial)
		return

	_rush_target = _compute_rush_target()
	var previous: Vector3 = _pivot.global_position
	var step: float = maxf(0.5, run_speed) * delta
	_pivot.global_position = previous.move_toward(_rush_target, step)
	_face_toward(_rush_target)

	if is_instance_valid(_anim) and delta > 0.0:
		var speed: float = previous.distance_to(_pivot.global_position) / delta
		_anim.speed_scale = clampf(speed / maxf(0.1, sprint_anim_reference_speed), 0.7, 1.8)

	var flat_player: Vector3 = Vector3(_player.global_position.x, _pivot.global_position.y, _player.global_position.z)
	if _pivot.global_position.distance_to(flat_player) <= catch_distance:
		_on_reached_party(_serial)


func _on_reached_party(serial: int) -> void:
	_state = State.IMPACT
	if is_instance_valid(_anim):
		_anim.speed_scale = 1.0
	if audio_mode == AudioMode.YELL_THEN_RUN_LOOP:
		_stop_sound()

	var camera: Camera3D = get_viewport().get_camera_3d()
	if is_instance_valid(camera):
		_face_toward(camera.global_position)
	_play_anim(&"attack", false)
	SignalBus.camera_shake_requested.emit(impact_shake)

	await get_tree().create_timer(maxf(0.15, capture_tail)).timeout
	if serial != _serial:
		return
	_start_battle()


func _start_battle() -> void:
	_state = State.IN_COMBAT
	# Cut rush SFX immediately — capture/run clips often outlast a short chase.
	_stop_sound()
	_pivot.visible = false # EnemyVisualManager spawns the battle model centered on the camera
	if GameState.has_method("clear_encounter_lock"):
		GameState.clear_encounter_lock()

	var party_slots: Array = []
	if "current_party" in GameState and GameState.current_party != null and "slots" in GameState.current_party:
		party_slots = GameState.current_party.slots

	GameLogger.combat("%s caught the party! Battle starts." % _display_name())
	SignalBus.combat_started.emit(enemy_group, party_slots, "SOUTH")


func _on_combat_ended(victory: bool) -> void:
	if _state != State.IN_COMBAT:
		return
	_unlock_player()
	ambush_finished.emit(true)
	if victory or not rearm_after_retreat:
		_state = State.DEFEATED
		queue_free()
		return
	# Fled or lost: hide back in the wall. It strikes again next time the party walks in.
	_reset_to_hidden()


# ==============================================================================
# TORCH / ESCAPE RETREAT
# ==============================================================================
## Placeholder hook for the torch mechanic. Returns true while the party holds a lit torch.
func _should_retreat() -> bool:
	if not repelled_by_torch:
		return false
	if GameState.has_method("is_torch_lit"):
		return bool(GameState.call("is_torch_lit"))
	if "has_lit_torch" in GameState:
		return bool(GameState.get("has_lit_torch"))
	return false


func _retreat(serial: int) -> void:
	if _state == State.RETREATING:
		return
	_state = State.RETREATING
	_stop_sound()
	if is_instance_valid(_anim):
		_anim.speed_scale = 1.0
	_play_anim(&"idle", true)
	if _escape_sink:
		GameLogger.combat("%s loses the trail and sinks into the ground!" % _display_name())
	else:
		GameLogger.combat("%s recoils from the torchlight and sinks into the ground!" % _display_name())

	var sunk: Vector3 = _pivot.global_position + Vector3.DOWN * 2.5
	var tween: Tween = create_tween()
	tween.tween_property(_pivot, "global_position", sunk, maxf(0.1, sink_time)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	if serial != _serial:
		return

	_unlock_player()
	if GameState.has_method("clear_encounter_lock"):
		GameState.clear_encounter_lock()
	ambush_finished.emit(false)
	if rearm_after_retreat:
		_reset_to_hidden()
	else:
		queue_free()


# ==============================================================================
# HELPERS
# ==============================================================================
func _reset_to_hidden() -> void:
	_serial += 1
	_state = State.IDLE
	_stop_sound()
	if is_instance_valid(_pivot):
		_pivot.visible = false
		_pivot.global_position = _home
	if is_instance_valid(_anim):
		_anim.speed_scale = 1.0


func _display_name() -> String:
	if is_instance_valid(enemy_data) and not enemy_data.enemy_name.is_empty():
		return enemy_data.enemy_name
	return str(name)


func _unlock_player() -> void:
	if not lock_player_movement:
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
	if is_instance_valid(_player) and _player.has_method("set_movement_locked"):
		_player.call("set_movement_locked", false)


func _face_toward(world_point: Vector3) -> void:
	if not is_instance_valid(_pivot):
		return
	var flat: Vector3 = Vector3(world_point.x, _pivot.global_position.y, world_point.z)
	if _pivot.global_position.distance_squared_to(flat) > 0.0004:
		_pivot.look_at(flat, Vector3.UP)


func _play_sound(stream: AudioStream, loop: bool) -> void:
	if not is_instance_valid(_audio) or not is_instance_valid(stream):
		return
	var s: AudioStream = stream
	if loop and "loop" in stream:
		s = stream.duplicate()
		s.set("loop", true)
	_audio.set("stream", s)
	_audio.call("play")


func _stop_sound() -> void:
	if is_instance_valid(_audio):
		_audio.call("stop")


const ANIM_ALIASES: Dictionary = {
	&"idle": [&"mixamo_pack/fight_idle", &"fight_idle", &"Fight_Idle", &"idle", &"Idle", &"IDLE"],
	&"taunt": [&"mixamo_pack/battlecry", &"battlecry", &"Battlecry", &"scream", &"Scream", &"emote-yes", &"emote-no", &"Taunt", &"taunt", &"idle"],
	&"sprint": [&"mixamo_pack/run", &"run", &"Run", &"sprint", &"Sprint", &"walk"],
	&"attack": [&"mixamo_pack/attack", &"attack", &"Attack", &"attack-melee-right", &"attack-kick-right"],
}


func _play_emerge_shadow_fade() -> void:
	if not is_instance_valid(_model):
		return
	var meshes: Array[GeometryInstance3D] = []
	_collect_emerge_meshes(_model, meshes)
	if meshes.is_empty():
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	for mi: GeometryInstance3D in meshes:
		mi.material_overlay = mat
	var tween: Tween = create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, maxf(0.1, emerge_shadow_fade_time)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.finished.connect(func() -> void:
		for mi: GeometryInstance3D in meshes:
			if is_instance_valid(mi) and mi.material_overlay == mat:
				mi.material_overlay = null
	, CONNECT_ONE_SHOT)


func _collect_emerge_meshes(node: Node, out: Array[GeometryInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as GeometryInstance3D)
	for child: Node in node.get_children():
		_collect_emerge_meshes(child, out)


func _play_emerge_yell() -> void:
	_used_alt_emerge = not alt_emerge_sounds.is_empty() and randf() < alt_emerge_chance
	if _used_alt_emerge:
		_play_sound(alt_emerge_sounds.pick_random(), false)
	elif audio_mode == AudioMode.CAPTURE_CLIP:
		_play_sound(capture_sound, false)
	else:
		_play_sound(yell_sound, false)


## Returns the stand-up (crawl out of the ground) clip name, or empty if unavailable/disabled.
func _resolve_stand_anim() -> StringName:
	if not use_stand_clip_for_ground_emerge or not is_instance_valid(_anim):
		return &""
	for candidate: StringName in [&"mixamo_pack/stand", &"Stand", &"stand"]:
		if _anim.has_animation(candidate):
			return candidate
	return &""


func _play_anim(key: StringName, loop: bool) -> void:
	if not is_instance_valid(_anim):
		return
	for candidate in ANIM_ALIASES.get(key, [key]):
		var anim_name := StringName(str(candidate))
		if _anim.has_animation(anim_name):
			var anim: Animation = _anim.get_animation(anim_name)
			if is_instance_valid(anim):
				anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
			_anim.play(anim_name)
			return
