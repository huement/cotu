extends GutTest

const Fireballs = preload("res://Scripts/Environment/HollowFireballs.gd")


func test_exposure_boundaries() -> void:
	assert_eq(Fireballs.region_at(Vector2i(27, 72)), Fireballs.Region.SOUTH)
	assert_eq(Fireballs.region_at(Vector2i(31, 49)), Fireballs.Region.SOUTH)
	assert_eq(Fireballs.region_at(Vector2i(31, 48)), Fireballs.Region.MAZE)
	assert_eq(Fireballs.region_at(Vector2i(31, 32)), Fireballs.Region.MAZE)
	assert_eq(Fireballs.region_at(Vector2i(31, 31)), Fireballs.Region.NORTH)
	assert_eq(Fireballs.region_at(Vector2i(35, -27)), Fireballs.Region.NORTH)
	assert_eq(Fireballs.region_at(Vector2i(49, -27)), Fireballs.Region.HALL)


func test_center_hurts_more_and_two_steps_clear_the_blast() -> void:
	assert_eq(Fireballs.damage_at(0.0, Fireballs.RADIUS, 100), 20)
	assert_between(Fireballs.damage_at(2.0, Fireballs.RADIUS, 100), 1, 19)
	assert_eq(Fireballs.damage_at(4.0, Fireballs.RADIUS, 100), 0)


func test_opening_hit_skips_followups_and_dodge_chains_both() -> void:
	var fire: Fireballs = Fireballs.new()
	fire.ball = Node3D.new()
	fire.add_child(fire.ball)
	fire._finish(true)
	assert_eq(fire.volley, Fireballs.Volley.REGULAR)
	assert_between(fire.remaining, 90.0, 120.0)
	fire.volley = Fireballs.Volley.FIRST
	fire.region = Fireballs.Region.NORTH
	for next: int in [Fireballs.Volley.CROSSING, Fireballs.Volley.LAST, Fireballs.Volley.REGULAR]:
		fire.ball = Node3D.new()
		fire.add_child(fire.ball)
		fire._finish(false)
		assert_eq(fire.volley, next)
	assert_between(fire.remaining, 45.0, 60.0)
	fire.free()
