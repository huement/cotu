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


func test_oculat_striker_uses_one_glb_with_clips_that_move_its_bones() -> void:
	var data: EnemyData = load("res://Data/Enemies/EnOculatStriker.tres") as EnemyData
	assert_not_null(data)
	assert_eq(data.model_scene.resource_path, "res://resources/Enemies/oculat_striker/oculat_striker.glb")
	assert_eq(data.battle_anim_dir, "", "Unified single-GLB oculat needs no separate battle_anim_dir")
	var inst: Node = data.model_scene.instantiate()
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skel: Skeleton3D = inst.find_child("Skeleton3D", true, false) as Skeleton3D
	assert_not_null(ap)
	assert_not_null(skel)
	for clip: String in ["idle", "fight_idle", "walk", "run", "attack", "special_attack", "damage", "death", "battlecry", "stand"]:
		assert_true(ap.has_animation(clip), "oculat_striker.glb missing clip: %s" % clip)
		if not ap.has_animation(clip):
			continue
		# Clips from Mixamo's own rig must be retargeted: a track on a missing bone does nothing.
		var anim: Animation = ap.get_animation(clip)
		assert_gt(anim.get_track_count(), 20, "%s should drive the whole body" % clip)
		for t: int in range(anim.get_track_count()):
			var bone: String = anim.track_get_path(t).get_concatenated_subnames()
			assert_gte(skel.find_bone(bone), 0, "%s animates unknown bone '%s'" % [clip, bone])
	inst.free()
