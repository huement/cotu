extends GutTest
## The planet on the title screen: about a third of it shows, at the right edge, clear of the menu.


func _planet_in(view: Vector2) -> MenuPlanet:
	var back := Control.new()
	back.size = view
	var planet := MenuPlanet.new()
	back.add_child(planet)
	add_child_autofree(back)
	return planet


func test_about_a_third_shows_on_any_screen_shape() -> void:
	for view: Vector2 in [Vector2(1600, 900), Vector2(2400, 1080), Vector2(500, 900)]:
		var planet: MenuPlanet = _planet_in(view)
		var across: float = planet.size.x * MenuPlanet.PLANET_IN_SQUARE
		var left: float = planet.position.x + (planet.size.x - across) * 0.5
		assert_almost_eq((view.x - left) / across, MenuPlanet.SHOWN, 0.01)
		assert_gt(left, view.x * 0.6, "leaves room for the menu at %s" % view)


func test_follows_a_resize() -> void:
	var planet: MenuPlanet = _planet_in(Vector2(1600, 900))
	(planet.get_parent() as Control).size = Vector2(800, 450)
	assert_almost_eq(planet.size.x, 450.0 * MenuPlanet.ACROSS / MenuPlanet.PLANET_IN_SQUARE, 0.5)


func test_leaves_the_intro_planet_alone() -> void:
	var planet: MenuPlanet = _planet_in(Vector2(1600, 900))
	assert_ne(planet.material, MenuPlanet.LOOK)
	assert_eq((planet.material as ShaderMaterial).shader, MenuPlanet.LOOK.shader)
