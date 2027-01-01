extends GutTest
## The new-game intro: script.txt format, and the ship staying in step with the text.

const INTRO: PackedScene = preload("res://Scenes/GameMenus/IntroVideo.tscn")


func _parse(text: String) -> Array[Array]:
	return IntroScript.parse(text)


func test_plain_text_is_a_thought_and_headers_open_terminals() -> void:
	var scenes: Array[Array] = _parse("One.\n\nTwo.\n\n[NINE: HELLO]\n\nA\nB\n\n---END SCENE 1---\nx")
	assert_eq(scenes.size(), 1)
	var blocks: Array = scenes[0]
	assert_false((blocks[0] as IntroScript.Block).is_terminal())
	assert_eq((blocks[0] as IntroScript.Block).pages.size(), 2)
	assert_eq((blocks[1] as IntroScript.Block).title, "HELLO")


func test_dashes_split_terminals_and_scenes() -> void:
	var scenes: Array[Array] = _parse("Hi\n-----START SCENE 2-----\n[ATTN: A]\n\nx\n\n--------\n\n[NINE: B]\n\ny\n\nz")
	assert_eq(scenes.size(), 2)
	var second: Array = scenes[1]
	assert_eq(second.size(), 2)
	assert_eq((second[0] as IntroScript.Block).title, "A")
	assert_eq((second[1] as IntroScript.Block).title, "B")
	assert_eq((second[1] as IntroScript.Block).pages.size(), 2)


func test_shipped_script_has_a_terminal_closing_each_part() -> void:
	var scenes: Array[Array] = _parse(FileAccess.get_file_as_string(IntroVideo.SCRIPT_PATH))
	assert_eq(scenes.size(), 2)
	for blocks: Array in scenes:
		assert_true((blocks.back() as IntroScript.Block).is_terminal())


func test_pages_type_out_fully_before_they_end() -> void:
	var blocks: Array[IntroScript.Block] = []
	blocks.assign(_parse("3 ... 2... 1...\n\nSecond page")[0])
	var end: float = IntroScript.time_scene(blocks, 1.0)
	var page: IntroScript.Page = blocks[0].pages[0]
	assert_eq(page.characters_at(0.5), 0)
	assert_eq(page.characters_at(page.typed), page.text.length())
	assert_gt(page.end, page.typed)
	assert_almost_eq(blocks[0].end(), end, 0.001)


func test_part_two_flies_over_the_planet_then_crashes_on_it() -> void:
	var intro: IntroVideo = INTRO.instantiate() as IntroVideo
	add_child_autofree(intro)
	intro.set_process(false)
	intro._start_part(1)
	var times: Array[float] = []
	for point: Vector3 in intro._path:
		times.append(point.x)
	var ordered: Array[float] = times.duplicate()
	ordered.sort()
	assert_eq(times, ordered, "ship path runs forward in time")
	var ship: Sprite2D = intro.get_node("Guardia/Ship") as Sprite2D
	var planet: ColorRect = intro.get_node("Guardia/Planet") as ColorRect
	intro._elapsed = 2.0
	intro._show_moment()
	var small: float = planet.size.x
	assert_eq(ship.frame, IntroVideo.ShipFrame.ENGINES)
	intro._elapsed = intro._path[3].x
	intro._show_moment()
	assert_gt(planet.size.x, small * 5.0)
	assert_almost_eq(planet.position + planet.size * 0.5, Vector2.ZERO, Vector2(1, 1))
	assert_almost_eq(ship.position.x, 0.0, 8.0)
	intro._elapsed = intro._text_end + IntroVideo.CRASH_AFTER - 0.1
	intro._show_moment()
	assert_eq(ship.frame, IntroVideo.ShipFrame.DAMAGED)
	assert_lt(ship.scale.x, 0.2)
	assert_lt(ship.position.length(), 40.0)
