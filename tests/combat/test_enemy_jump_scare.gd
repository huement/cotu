extends GutTest
## EnemyJumpScare: who may scare, how likely it is, and that the face really ends up in front of
## the lens and the enemy back in its place.


func before_each() -> void:
	EnemyJumpScare.force_next = false


func after_all() -> void:
	EnemyJumpScare.force_next = false
	CombatManager._opening_hold = 0.0


func _enemy(distance: float, boss: bool = false) -> EnemyData:
	var data := EnemyData.new()
	data.jump_scare_distance = distance
	if boss:
		data.set_meta(CombatFormation.BOSS_META, true)
	return data


func test_never_outdoors_by_day() -> void:
	assert_eq(EnemyJumpScare.chance_for(false, false, false), 0.0)
	assert_eq(EnemyJumpScare.chance_for(false, false, true), 0.0)


func test_no_torch_or_underground_is_much_likelier() -> void:
	var lit_night: float = EnemyJumpScare.chance_for(true, false, true)
	assert_gt(lit_night, 0.0)
	assert_gte(EnemyJumpScare.chance_for(true, false, false), lit_night * 3.0, "no torch at night")
	assert_gte(EnemyJumpScare.chance_for(false, true, true), lit_night * 3.0, "underground by day")
	assert_gt(EnemyJumpScare.chance_for(false, true, false), EnemyJumpScare.chance_for(false, true, true))


func test_only_marked_enemies_leap() -> void:
	var pack: Array[Resource] = [_enemy(0.0), _enemy(1.0), _enemy(0.0)]
	for i: int in 20:
		assert_eq(EnemyJumpScare.roll(pack, 1.0), 1)
	assert_eq(EnemyJumpScare.roll(pack, 0.0), -1)
	var calm: Array[Resource] = [_enemy(0.0)]
	assert_eq(EnemyJumpScare.roll(calm, 1.0), -1)


func test_boss_fights_keep_their_own_entrance() -> void:
	var pack: Array[Resource] = [_enemy(1.0), _enemy(1.0, true)]
	assert_eq(EnemyJumpScare.roll(pack, 1.0), -1)


func test_debug_force_works_once() -> void:
	var pack: Array[Resource] = [_enemy(1.0)]
	EnemyJumpScare.force_next = true
	assert_eq(EnemyJumpScare.roll(pack, 0.0), 0)
	assert_eq(EnemyJumpScare.roll(pack, 0.0), -1)


func test_sheet_and_resources_agree() -> void:
	var file := FileAccess.open("res://Data/Enemies.csv", FileAccess.READ)
	var column: int = file.get_csv_line().find("jump_scare")
	assert_gt(column, 0)
	while not file.eof_reached():
		var line: PackedStringArray = file.get_csv_line()
		if line[0].is_empty():
			continue
		# Read as text: loading every sheet row also loads its model and materials.
		var saved: String = FileAccess.get_file_as_string("res://Data/Enemies/%s.tres" % line[0].to_pascal_case())
		var found: float = 0.0
		if "jump_scare_distance = " in saved:
			found = float(saved.get_slice("jump_scare_distance = ", 1).get_slice("\n", 0))
		var wanted: float = float(line[column]) if line.size() > column else 0.0
		assert_almost_eq(found, wanted, 0.001, line[0])


func test_nobody_acts_during_the_scare() -> void:
	CombatManager.hold_opening(1.0)
	assert_false(CombatManager._can_advance())
	assert_almost_eq(CombatManager._opening_hold, 1.0, 0.001)
	CombatManager.hold_opening(0.2)
	assert_almost_eq(CombatManager._opening_hold, 1.0, 0.001, "a shorter hold never cuts a longer one")


## Runs the leap by hand from a side slot, for a Meshy rig, a Mixamo rig and a separate head mesh.
func test_face_fills_the_lens_then_goes_home() -> void:
	for id: String in ["EnZombieCat", "EnDreadGolem", "EnPlasmaSentinel"]:
		var data: EnemyData = load("res://Data/Enemies/%s.tres" % id) as EnemyData
		var camera := Camera3D.new()
		add_child_autofree(camera)
		camera.global_position = Vector3(4.0, 1.0, -3.0)
		camera.rotation.y = 0.7
		var enemy: Node3D = data.model_scene.instantiate() as Node3D
		add_child_autofree(enemy)
		enemy.scale = data.model_scale
		enemy.global_position = camera.global_transform * Vector3(1.8, -1.0, -3.0)
		var home: Transform3D = enemy.global_transform
		var leaps: Array[int] = [0]
		var scare := EnemyJumpScare.new()
		add_child(scare)
		scare.set_process(false)
		scare.play(enemy, camera, data, func() -> void: leaps[0] += 1)

		assert_gt(scare._head_height * data.model_scale.y, 0.15, "%s has a real head size" % id)
		scare._process(scare._wait * 0.5)
		assert_true(enemy.global_transform.is_equal_approx(home), "%s waits in formation" % id)
		assert_eq(leaps[0], 0)

		scare._process(scare._wait * 0.5 + EnemyJumpScare.LEAP_TIME)
		assert_eq(leaps[0], 1)
		var widest: float = 0.0
		for i: int in 30:
			scare._process(EnemyJumpScare.HOLD_TIME / 31.0)
			var face: Transform3D = camera.global_transform.affine_inverse() * enemy.global_transform * scare._face_in_enemy()
			assert_almost_eq(face.origin.x, 0.0, 0.01)
			assert_almost_eq(face.origin.y, 0.0, 0.01)
			assert_between(face.origin.z, -1.5, -EnemyJumpScare.MIN_FACE_DISTANCE + 0.01)
			var angle: float = rad_to_deg(Vector2(face.basis.z.z, face.basis.z.x).angle())
			widest = maxf(widest, absf(angle))
		assert_between(widest, 9.0, 21.0, "%s twists 10 to 20 degrees" % id)

		scare._process(EnemyJumpScare.RETREAT_TIME + 0.2)
		assert_true(enemy.global_transform.is_equal_approx(home), "%s is back in its place" % id)
		await wait_physics_frames(2)
		assert_false(is_instance_valid(scare))
