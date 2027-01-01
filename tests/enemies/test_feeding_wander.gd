extends GutTest
## Feeding enemies (Dread Golem): clip file names, the merged model, and the idle / walk / feed choice.

const Merger = preload("res://Scripts/Utilities/MergeEnemyAnims.gd")
const GOLEM: String = "res://Scenes/Enemies/DreadGolemWorldEnemy.tscn"


func test_clip_file_names() -> void:
	var expected: Dictionary[String, StringName] = {
		"Attack": &"attack", "BattleCry": &"battlecry", "BattleIdle": &"fight_idle",
		"Biting": &"feed", "Damage": &"damage", "Death": &"death", "Idle": &"idle",
		"Running": &"run", "SpecialAttack": &"special_attack", "Walk": &"walk",
		"Feed": &"feed", "Feeding_Idle": &"feed", "Bite_Attack": &"attack",
		"Great_Sword_Run": &"run", "Fight_Idle": &"fight_idle", "Special_Attack": &"special_attack",
	}
	for file: String in expected:
		assert_eq(Merger._classify_clip_name(file), expected[file], file)


func test_model_has_every_clip() -> void:
	var data: EnemyData = load("res://Data/Enemies/EnDreadGolem.tres") as EnemyData
	var model: Node = autofree(data.model_scene.instantiate())
	var player: AnimationPlayer = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for clip: String in ["attack", "battlecry", "damage", "death", "feed", "fight_idle", "idle", "run", "special_attack", "walk"]:
		assert_true(player.has_animation(clip), clip)


func test_choice_follows_the_weights_and_never_repeats() -> void:
	var none := OutdoorEnemy.WanderAction.NONE
	var idle := OutdoorEnemy.WanderAction.IDLE
	var walk := OutdoorEnemy.WanderAction.WALK
	var feed := OutdoorEnemy.WanderAction.FEED
	assert_eq(OutdoorEnemy.pick_wander_action(0.1, none, 1.0, 1.0, 2.0), idle)
	assert_eq(OutdoorEnemy.pick_wander_action(0.3, none, 1.0, 1.0, 2.0), walk)
	assert_eq(OutdoorEnemy.pick_wander_action(0.9, none, 1.0, 1.0, 2.0), feed)
	for last: OutdoorEnemy.WanderAction in [idle, walk, feed]:
		for step: int in 20:
			assert_ne(OutdoorEnemy.pick_wander_action(step / 20.0, last, 3.0, 4.0, 3.0), last)
	assert_eq(OutdoorEnemy.pick_wander_action(0.5, none, 0.0, 0.0, 0.0), idle, "no weights: stand still")


func test_noticing_the_party_interrupts_a_meal() -> void:
	var golem: OutdoorEnemy = (load(GOLEM) as PackedScene).instantiate() as OutdoorEnemy
	add_child_autofree(golem)
	golem.set_process(false)
	golem.battlecry_chance = 0.0
	golem._begin_wander_action(OutdoorEnemy.WanderAction.FEED)
	var player: AnimationPlayer = golem.find_child("AnimationPlayer", true, false) as AnimationPlayer
	assert_eq(player.current_animation, "feed")
	assert_almost_eq(golem._wander_timer, player.get_animation("feed").length, 0.01, "one whole bite clip")
	golem._enter_chase(Vector3(0.0, 0.0, 6.0))
	assert_true(golem._is_chasing)
	assert_eq(golem._wander_action, OutdoorEnemy.WanderAction.NONE)
	assert_ne(player.current_animation, "feed")


func test_other_enemies_do_not_wander_this_way() -> void:
	for path: String in ["res://Scenes/Enemies/SavagePixelWorldEnemy.tscn", "res://Scenes/Enemies/MinotaurWorldEnemy.tscn"]:
		var enemy: OutdoorEnemy = autofree((load(path) as PackedScene).instantiate()) as OutdoorEnemy
		assert_false(enemy.enable_feed_wander, path)


## Mixamo stores the mesh lying down; a flat cull box made him vanish whenever the floor was off screen.
func test_cull_box_stands_up() -> void:
	var data: EnemyData = load("res://Data/Enemies/EnDreadGolem.tres") as EnemyData
	var model: Node3D = data.model_scene.instantiate() as Node3D
	add_child_autofree(model)
	EnemyAnimPackLoader.ensure_skinned_cull_bounds(model)
	var skeleton: Skeleton3D = model.find_child("Skeleton3D", true, false) as Skeleton3D
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = skeleton.global_transform * (node as MeshInstance3D).custom_aabb
		assert_gt(box.end.y, 1.9, "reaches his ears")
		assert_lt(box.position.y, 0.05, "reaches his feet")


func test_surfacing_starts_a_fresh_action() -> void:
	var golem: OutdoorEnemy = (load(GOLEM) as PackedScene).instantiate() as OutdoorEnemy
	add_child_autofree(golem)
	golem.set_process(false)
	golem._begin_wander_action(OutdoorEnemy.WanderAction.FEED)
	await wait_seconds(golem.transition_duration + 0.2)
	assert_eq(golem._wander_action, OutdoorEnemy.WanderAction.NONE, "not still 'feeding' while standing up")
