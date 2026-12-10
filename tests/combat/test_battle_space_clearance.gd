extends GutTest
## Smoke checks for outdoor battle clearance helpers (no full map required).


func test_battle_space_clearance_constants_are_sane() -> void:
	assert_gt(BattleSpaceClearance.FORWARD_METERS, 2.0, "Need depth ahead of the party")
	assert_gt(BattleSpaceClearance.SIDE_METERS, 1.0, "Need lateral room for formation")
	assert_gt(BattleSpaceClearance.SHOVE_METERS, BattleSpaceClearance.SIDE_METERS, "Shove must leave the clear box")


func test_minotaur_combat_scale_is_readable() -> void:
	var data: EnemyData = load("res://Data/Enemies/MinotaurBase.tres") as EnemyData
	assert_not_null(data)
	assert_gt(data.model_scale.x, 1.0, "Pixel minotaur should read at human scale")
	assert_lt(data.model_scale.x, 2.0, "Pixel minotaur should stay below tree-scale")
	assert_not_null(data.model_scene)
	assert_true(str(data.model_scene.resource_path).ends_with("minotaur.glb"))
	assert_eq(data.battle_anim_dir, "", "Unified single-GLB minotaur needs no separate battle_anim_dir")


func test_unified_multi_anim_enemy_glbs_have_all_clips() -> void:
	var mino_inst: Node = (load("res://resources/Enemies/minotaur/minotaur.glb") as PackedScene).instantiate()
	var mino_ap: AnimationPlayer = mino_inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	assert_not_null(mino_ap)
	for clip: String in ["idle", "fight_idle", "walk", "run", "attack", "special_attack", "damage", "death", "battlecry"]:
		assert_true(mino_ap.has_animation(clip), "minotaur.glb missing clip: %s" % clip)
	mino_inst.free()

	var stalker_inst: Node = (load("res://resources/Enemies/marsh_stalker/marsh_stalker.glb") as PackedScene).instantiate()
	var stalker_ap: AnimationPlayer = stalker_inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	assert_not_null(stalker_ap)
	for clip: String in ["idle", "fight_idle", "walk", "run", "attack", "special_attack", "damage", "death", "battlecry", "stand", "scream"]:
		assert_true(stalker_ap.has_animation(clip), "marsh_stalker.glb missing clip: %s" % clip)
	stalker_inst.free()
