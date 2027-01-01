extends GutTest

const HUD: PackedScene = preload("res://Scenes/UI/NineHUD.tscn")
const Lines = preload("res://Scripts/UI/NineLines.gd")
const Nine = preload("res://Scripts/UI/NineHUD.gd")
var nine: Nine

func before_each() -> void:
	nine = HUD.instantiate() as Nine
	add_child_autofree(nine)

func after_each() -> void:
	if nine.visible:
		nine._finish(false)

func test_every_voice_has_a_caption_and_every_caption_has_audio() -> void:
	for file: String in ResourceLoader.list_directory("res://Audio/Voice"):
		if file.ends_with(".mp3"):
			assert_true(Lines.CAPTIONS.has(file.get_basename()), file)
	for key: String in Lines.CAPTIONS:
		assert_true(ResourceLoader.exists("res://Audio/Voice/" + key + ".mp3"), key)

func test_timed_message_expires_without_voice() -> void:
	nine.show_message("Test", "", Callable(), 1.0)
	assert_eq(nine.caption.text, "Test")
	nine._process(1.1)
	assert_false(nine.visible)

func test_double_click_closes_timed_text() -> void:
	nine.show_message("Test")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.pressed = true
	click.double_click = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = nine.get_node("%Card").get_global_rect().get_center()
	get_viewport().push_input(click, true)
	assert_false(nine.visible)

func test_choice_waits_for_answer_and_restores_pause() -> void:
	var answers: Array[bool] = []
	var accept: Callable = func() -> void: answers.append(true)
	var before: bool = get_tree().paused
	nine.show_message("Install?", "", accept)
	nine._process(100.0)
	assert_true(nine.visible)
	assert_true(get_tree().paused)
	nine.get_node("%No").pressed.emit()
	assert_eq(get_tree().paused, before)
	assert_true(answers.is_empty())
	nine.show_message("Install?", "", accept)
	nine.get_node("%Yes").pressed.emit()
	assert_eq(answers.size(), 1)
	assert_eq(get_tree().paused, before)

func test_leaving_grove_clears_current_and_queued_hints_only() -> void:
	nine.show_message("Entering the cave")
	nine.make_nine_talk("grove-loot")
	nine.make_nine_talk("warning-about-to-die")
	SignalBus.nine_dismiss_requested.emit("grove-")
	assert_true(nine.visible)
	assert_eq(nine._pending.size(), 1)
	assert_eq(nine._pending[0], "warning-about-to-die")
	nine.show_message("Gate help", "grove-gate")
	SignalBus.nine_dismiss_requested.emit("grove-")
	assert_false(nine.visible)
