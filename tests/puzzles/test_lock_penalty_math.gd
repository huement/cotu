# res://tests/puzzles/test_lock_penalty_math.gd
extends GutTest


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func test_damage_is_percent_of_current_hp_rounded() -> void:
	assert_eq(LockPenaltyMath.damage_for(100, 10), 10)
	assert_eq(LockPenaltyMath.damage_for(45, 10), 5, "4.5 rounds to 5")
	assert_eq(LockPenaltyMath.damage_for(44, 10), 4)
	assert_eq(LockPenaltyMath.damage_for(80, 99), 79)


func test_damage_is_at_least_one() -> void:
	assert_eq(LockPenaltyMath.damage_for(5, 1), 1)
	assert_eq(LockPenaltyMath.damage_for(2, 1), 1)


func test_never_knocks_out_by_default() -> void:
	assert_eq(LockPenaltyMath.damage_for(1, 50), 0, "a 1 HP cat is spared")
	assert_eq(LockPenaltyMath.damage_for(2, 99), 1)
	assert_eq(LockPenaltyMath.damage_for(1, 50, true), 1, "can_knock_out allows the last point")
	assert_eq(LockPenaltyMath.damage_for(3, 99, true), 3)


func test_zero_percent_or_dead_is_no_damage() -> void:
	assert_eq(LockPenaltyMath.damage_for(50, 0), 0)
	assert_eq(LockPenaltyMath.damage_for(0, 50, true), 0)


func test_living_slots() -> void:
	assert_eq(LockPenaltyMath.living_slots([10, 0, 5, -1, 3, 0] as Array[int]), [0, 2, 4] as Array[int])


func test_all_members_targets_every_living_slot() -> void:
	var alive: Array[int] = [0, 2, 4]
	assert_eq(LockPenaltyMath.pick_targets(alive, LockPenaltyMath.TargetMode.ALL_MEMBERS, 1, _rng(1)), alive)


func test_random_targets_are_distinct_living_and_seeded() -> void:
	var alive: Array[int] = [0, 1, 2, 3, 4, 5]
	var a: Array[int] = LockPenaltyMath.pick_targets(alive, LockPenaltyMath.TargetMode.RANDOM_MEMBERS, 3, _rng(99))
	var b: Array[int] = LockPenaltyMath.pick_targets(alive, LockPenaltyMath.TargetMode.RANDOM_MEMBERS, 3, _rng(99))
	assert_eq(a, b, "same seed -> same victims")
	assert_eq(a.size(), 3)
	for slot: int in a:
		assert_true(alive.has(slot))
		assert_eq(a.count(slot), 1)
	assert_eq(alive, [0, 1, 2, 3, 4, 5] as Array[int], "input not mutated")


func test_random_count_capped_by_living() -> void:
	var picked: Array[int] = LockPenaltyMath.pick_targets([3] as Array[int], LockPenaltyMath.TargetMode.RANDOM_MEMBERS, 4, _rng(5))
	assert_eq(picked, [3] as Array[int])
	assert_eq(LockPenaltyMath.pick_targets([] as Array[int], LockPenaltyMath.TargetMode.RANDOM_MEMBERS, 2, _rng(5)).size(), 0)


func test_plan_skips_spared_cats() -> void:
	var hps: Array[int] = [40, 1, 0, 20]
	var plan: Dictionary = LockPenaltyMath.plan(hps, LockPenaltyMath.TargetMode.ALL_MEMBERS, 1, 25, false, _rng(1))
	assert_eq(plan, {0: 10, 3: 5})
	assert_eq(LockPenaltyMath.plan(hps, LockPenaltyMath.TargetMode.ALL_MEMBERS, 1, 0, false, _rng(1)), {})
