extends GutTest
## A chasing enemy runs at one steady speed, and the savage's run clip stays on its feet and loops cleanly.

const SAVAGE: EnemyData = preload("res://Data/Enemies/EnZombieSavage.tres")
const ENEMY: PackedScene = preload("res://Scenes/Enemies/enemy.tscn")
const FRAME: float = 1.0 / 60.0

var _old_scene: Node = null
var _stage: Node3D = null


func before_each() -> void:
	_old_scene = get_tree().current_scene
	_stage = Node3D.new()
	get_tree().root.add_child(_stage)
	get_tree().current_scene = _stage


func after_each() -> void:
	get_tree().current_scene = _old_scene
	_stage.free()


func _chaser() -> WorldEnemy:
	var enemy: WorldEnemy = ENEMY.instantiate() as WorldEnemy
	enemy.data = SAVAGE
	enemy.pack_size = 1
	enemy.model_scale = Vector3.ONE
	_stage.add_child(enemy)
	enemy.set_process(false)
	return enemy


func test_chase_never_stops_between_tiles() -> void:
	var enemy: WorldEnemy = _chaser()
	await get_tree().process_frame
	var player := ChasedParty.new()
	player.current_grid_pos = enemy.get_grid_pos() + Vector2i(0, 8)
	player.add_to_group(&"player")
	_stage.add_child(player)
	enemy.hasSpottedPlayer = true
	enemy._aggro_memory_timer = 100.0
	enemy._process(FRAME)
	var slowest: float = INF
	var fastest: float = 0.0
	var start: float = enemy.global_position.z
	for i: int in range(150):
		var before: Vector3 = enemy.global_position
		enemy._process(FRAME)
		var speed: float = before.distance_to(enemy.global_position) / FRAME
		slowest = minf(slowest, speed)
		fastest = maxf(fastest, speed)
	assert_gt(enemy.global_position.z - start, 6.0, "covers several tiles")
	assert_almost_eq(slowest, fastest, 0.05, "same speed on every frame")


func test_turns_take_the_short_way() -> void:
	var enemy: WorldEnemy = _chaser()
	await get_tree().process_frame
	enemy.model_holder.rotation_degrees.y = 0.0
	assert_almost_eq(enemy._nearest_angle(270.0), -90.0, 0.01)


func test_chaser_keeps_its_heading_on_a_diagonal() -> void:
	var ai := EnemyAI.new()
	var open := func(_cell: Vector2i) -> bool: return false
	var walled := func(_cell: Vector2i) -> bool: return true
	var east := Vector2i(1, 0)
	var south := Vector2i(0, 1)
	assert_eq(ai.keep_heading(Vector2i.ZERO, Vector2i(4, 5), south, east, open), east)
	assert_eq(ai.keep_heading(Vector2i.ZERO, Vector2i(2, 6), south, east, open), south, "other axis much longer")
	assert_eq(ai.keep_heading(Vector2i.ZERO, Vector2i(0, 5), south, east, open), south, "nothing left ahead")
	assert_eq(ai.keep_heading(Vector2i.ZERO, Vector2i(4, 5), south, east, walled), south, "wall ahead")
	ai.free()


func test_savage_run_clip_is_centred_and_loops() -> void:
	var model: Node = SAVAGE.model_scene.instantiate()
	var player: AnimationPlayer = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var run: Animation = player.get_animation(&"run")
	for t: int in range(run.get_track_count()):
		if run.track_get_type(t) == Animation.TYPE_POSITION_3D and str(run.track_get_path(t)).ends_with("Hips"):
			assert_lt(absf(run.position_track_interpolate(t, 0.0).z), 15.0, "hips over the feet (cm)")
		elif run.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			var seam: float = run.rotation_track_interpolate(t, 0.0).angle_to(run.rotation_track_interpolate(t, run.length))
			assert_lt(rad_to_deg(seam), 3.0, "no jump at the loop: %s" % run.track_get_path(t))
	model.free()


func test_merge_tool_centres_an_off_centre_run() -> void:
	var anim := Animation.new()
	var track: int = anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(track, ^"Armature/Skeleton3D:Hips")
	anim.position_track_insert_key(track, 0.0, Vector3(1.0, 58.0, 102.0))
	anim.position_track_insert_key(track, 1.0, Vector3(1.0, 60.0, 104.0))
	MergeEnemyAnims._center_on_rest(anim, Vector3(0.0, 80.0, 0.0))
	assert_eq(anim.track_get_key_value(track, 0), Vector3(0.0, 58.0, 0.0))
	assert_eq(anim.track_get_key_value(track, 1), Vector3(0.0, 60.0, 2.0))


class ChasedParty extends Node3D:
	var current_grid_pos: Vector2i = Vector2i.ZERO
