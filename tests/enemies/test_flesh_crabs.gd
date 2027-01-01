extends GutTest
## Crabs: the "flesh" type and its sounds, the Glowshell Crab's pulse, and the night crab that burrows.

const NIGHT_CRAB: PackedScene = preload("res://Scenes/Enemies/GlowCrabNightEnemy.tscn")
const CAVE_CRAB: PackedScene = preload("res://Scenes/Enemies/GlowCrabCaveEnemy.tscn")
const CRAB_DATA: Array[String] = ["res://Data/Enemies/EnMarshCrab.tres", "res://Data/Enemies/EnGlowCrab.tres"]

var _clock: float = 0.0


func before_each() -> void:
	_clock = GameState.world_time


func after_each() -> void:
	GameState.world_time = _clock


func _night_crab(time: float) -> BurrowingEnemy:
	GameState.world_time = time
	var crab: BurrowingEnemy = NIGHT_CRAB.instantiate() as BurrowingEnemy
	crab.lurk_chance = 1.0
	add_child_autofree(crab)
	return crab


func test_every_crab_is_flesh() -> void:
	for path: String in CRAB_DATA:
		assert_eq((load(path) as EnemyData).enemy_type, "flesh", path)
	for map: String in ["BrokenBoneMarshCave", "WindmillCave1", "WindmillCave2"]:
		assert_false(FileAccess.get_file_as_string("res://Scenes/Caves/%s.tscn" % map).contains("\"crab\""), map)


func test_flesh_sounds_exist() -> void:
	for action: String in ["attack", "damage", "death", "footstep", "growl", "yell"]:
		assert_true(ResourceLoader.exists("res://Audio/Enemies/flesh_%s.mp3" % action), action)


func test_only_flesh_enemies_get_body_sounds() -> void:
	assert_true(EnemyBodySounds.has_voice("Flesh"))
	assert_false(EnemyBodySounds.has_voice("zombie"), "zombies keep their old sounds")
	assert_false(EnemyBodySounds.has_voice(""))
	var crab: Node3D = CAVE_CRAB.instantiate() as Node3D
	add_child_autofree(crab)
	assert_true(crab.has_node("BodySounds"))


func test_footsteps_follow_the_distance_walked() -> void:
	var walker: Node3D = add_child_autofree(Node3D.new()) as Node3D
	EnemyBodySounds.attach(walker, "flesh")
	var sounds: EnemyBodySounds = walker.get_node("BodySounds") as EnemyBodySounds
	sounds.set_process(false)
	sounds._process(1.0)
	assert_false(sounds._steps.playing, "standing still")
	walker.position.x = 0.6
	sounds._process(1.0)
	assert_true(sounds._steps.playing, "one stride")


func test_pulse_goes_fully_dark_and_fully_bright() -> void:
	var model: GDScript = preload("res://Scripts/Enemies/GlowCrabModel.gd")
	assert_eq(model.pulse_at(0.0), 0.0)
	assert_eq(model.pulse_at(PI), 1.0)


func test_buried_by_day() -> void:
	var crab: BurrowingEnemy = _night_crab(0.5)
	assert_false(crab.visible)
	assert_false(crab.is_active)
	assert_lt(crab.global_position.y, -1.0)
	crab._process(60.0)
	assert_false(crab.visible, "waiting does not bring it up by day")


func test_digs_out_at_night_when_the_party_is_close() -> void:
	var crab: BurrowingEnemy = _night_crab(0.9)
	assert_false(crab.visible, "starts hidden")
	crab._process(60.0)
	assert_false(crab.visible, "lurks while nobody is near")
	var party: Node3D = add_child_autofree(Node3D.new()) as Node3D
	party.add_to_group(&"player")
	party.position = Vector3(8.0, 0.0, 0.0)
	crab._process(0.1)
	assert_true(crab.visible)
	await wait_seconds(crab.transition_duration + 0.2)
	assert_true(crab.is_active)
	assert_almost_eq(crab.global_position.y, 0.0, 0.01)
	crab._on_day_night_changed(false)
	await wait_seconds(crab.transition_duration + 0.2)
	assert_false(crab.visible, "back underground at dawn")


func test_pack_size() -> void:
	var crab: BurrowingEnemy = _night_crab(0.5)
	assert_between(crab.enemy_group.size(), crab.pack_size.x, crab.pack_size.y)
