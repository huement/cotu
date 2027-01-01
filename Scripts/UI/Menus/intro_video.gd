class_name IntroVideo
extends Control
## The two-part new-game intro. The roster has already saved the party; both skip and playback
## enter the same world.
## Part 1 (Archive.tscn): a slow drift through blue space, the captain's thoughts, then the ship.
## Part 2 (Guardia.tscn): the approach to Fero Guardia, the debris field and the crash.
## The words come from cutscenes/space/script.txt (format: Scripts/Cutscenes/IntroScript.gd).
## Everything on screen is worked out from `_elapsed`, and the ship's path is pinned to the text,
## so changing the script keeps the picture in step.

const MUSIC: AudioStream = preload("res://cutscenes/space/bg_music.ogg")
const MONO: Font = preload("res://resources/Fonts/PixeloidMono.ttf")
const BOLD: Font = preload("res://resources/Fonts/PixeloidSans-Bold.ttf")
const NineFace: GDScript = preload("res://Scripts/UI/NineFace.gd")
const SCRIPT_PATH: String = "res://cutscenes/space/script.txt"
const SKIP_GRACE_SECONDS: float = 0.5
const FADE: float = 1.1
const TEXT_FADE: float = 0.4

## Both parts are laid out on a stage this tall, with (0, 0) in the middle of the screen.
const STAGE_HEIGHT: float = 320.0
const AMBER: Color = Color("ffc15e")
const GREEN: Color = Color("74f59a")
const ALARM: Color = Color("ff8a3c")

## tinyShip.png frames.
enum ShipFrame { DRIFT, ENGINES, HOT, DAMAGED }
## Seconds the ship flies on after the last words of each part.
const PART_1_TAIL: float = 1.6
const PART_2_TAIL: float = 7.2
## Impact, counted from the moment the last terminal closes.
const CRASH_AFTER: float = 5.2
## Size of the ship in each part (1 = one sprite pixel per stage unit).
const SHIP_SIZES: PackedFloat32Array = [0.6, 0.75]
## Planet width when it arrives in the middle, in screen heights. Above 1 its top and bottom run off screen.
const PLANET_FULL: float = 1.4
const PLANET_START: float = 0.1
## The shader shrinks the planet to this share of its square to make room for the rings.
const PLANET_IN_SQUARE: float = 0.55
## Size of one planet pixel on the stage.
const PLANET_PIXEL: float = 2.5

var next_scene: String = SessionFlow.GAME_SCENE
var _age: float = 0.0
var _leaving: bool = false
var _scenes: Array[Array] = []
var _blocks: Array[IntroScript.Block] = []
var _part: int = 0
var _elapsed: float = 0.0
var _text_end: float = 0.0
var _duration: float = 0.0
## Half the stage's width; depends on the shape of the window.
var _half: float = 284.0
## Ship path: (seconds, x in half-widths, y in stage units).
var _path: Array[Vector3] = []
var _hits: PackedFloat32Array = []
var _stage: Node2D
var _ship: Sprite2D
var _effects: Node2D
var _unit: float = 1.0
var _panel: Rect2 = Rect2()
var _block: IntroScript.Block
var _heading: Label
var _counter: Label
var _body: Label
var _thought: Label
var _hint: Label
var _face: Control
@onready var _terminal: Control = $Terminal as Control
@onready var _fade: ColorRect = $Fade as ColorRect
@onready var _planet: ColorRect = $Guardia/Planet as ColorRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioManager.stop_level_sound()
	_scenes = IntroScript.parse(FileAccess.get_file_as_string(SCRIPT_PATH))
	if _scenes.size() != 2:
		push_error("Expected two scenes in " + SCRIPT_PATH)
		_leave()
		return
	AudioManager.play_bgm(MUSIC, false, true)
	_terminal.draw.connect(_draw_terminal)
	for effects: Node2D in [$Archive/Effects, $Guardia/Effects]:
		effects.draw.connect(_draw_effects)
	_heading = _label(BOLD)
	_counter = _label(BOLD)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_body = _label(MONO)
	_thought = _label(MONO)
	_thought.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_thought.modulate = AMBER
	for label: Label in [_body, _thought]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# Wrap as if the whole line were there, so words do not jump while it types.
		label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_hint = _label(MONO)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.text = "Press or tap to skip"
	_hint.modulate = Color(AMBER, 0.0)
	_face = NineFace.new() as Control
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_terminal.add_child(_face)
	resized.connect(_layout)
	_layout()
	_start_part(0)


func _label(font: Font) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_outline_color", Color(0.01, 0.015, 0.03))
	_terminal.add_child(label)
	return label


func _layout() -> void:
	_half = STAGE_HEIGHT * 0.5 * size.x / maxf(size.y, 1.0)
	for stage: Node2D in [$Archive, $Guardia]:
		stage.scale = Vector2.ONE * (size.y / STAGE_HEIGHT)
		stage.position = size * 0.5
	_unit = minf(size.x / 940.0, size.y / 520.0)
	_panel = Rect2(size.x * 0.5 - 410 * _unit, size.y - 196 * _unit, 820 * _unit, 170 * _unit)
	# Pixeloid is sharpest at multiples of 9, so text is sized in steps instead of scaled.
	var large: int = maxi(1, roundi(22 * _unit / 9.0)) * 9
	var small: int = maxi(1, roundi(13 * _unit / 9.0)) * 9
	# Nine sits on the corner: top half outside the terminal, lower half over the title bar.
	_face.scale = Vector2.ONE * maxf(1.0, roundf(_unit * 2.0)) / 4.0
	var face_size: Vector2 = Vector2(136, 144) * _face.scale
	_face.position = (_panel.position + Vector2(16 * _unit, 35 * _unit - face_size.y)).round()
	_place(_heading, Rect2(_face.position.x + face_size.x + 12 * _unit, _panel.position.y, 600 * _unit, 35 * _unit), small)
	_place(_counter, Rect2(_panel.end.x - 120 * _unit, _panel.position.y, 104 * _unit, 35 * _unit), small)
	_place(_body, Rect2(_panel.position + Vector2(48, 50) * _unit, Vector2(752, 110) * _unit), large)
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_place(_thought, Rect2(size.x * 0.04, size.y * 0.7, size.x * 0.92, size.y * 0.2), large)
	_thought.add_theme_constant_override("outline_size", roundi(large / 3.0))
	_place(_hint, Rect2(size.x - 400 * _unit, 12 * _unit, 384 * _unit, 24 * _unit), small)
	_hint.add_theme_constant_override("outline_size", roundi(small / 3.0))
	_terminal.queue_redraw()


func _place(label: Label, rect: Rect2, pixels: int) -> void:
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_constant_override("line_spacing", roundi(pixels * 0.3))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = rect.position.round()
	label.size = rect.size.round()


func _start_part(index: int) -> void:
	_part = index
	_elapsed = 0.0
	_block = null
	_blocks.assign(_scenes[index])
	_stage = ($Archive if index == 0 else $Guardia) as Node2D
	$Archive.visible = index == 0
	$Guardia.visible = index == 1
	_ship = _stage.get_node("Ship") as Sprite2D
	_effects = _stage.get_node("Effects") as Node2D
	_text_end = IntroScript.time_scene(_blocks, 3.0 if index == 0 else 3.6)
	_duration = _text_end + (PART_1_TAIL if index == 0 else PART_2_TAIL)
	_path = _drift_path() if index == 0 else _crash_path()
	_show_moment()


func _process(delta: float) -> void:
	if _leaving:
		return
	_age += delta
	_elapsed += delta
	if _elapsed >= _duration:
		if _part == 1:
			_leave()
			return
		_start_part(1)
	_show_moment()


## Draws the intro as it looks at `_elapsed` seconds into the current part.
func _show_moment() -> void:
	_hint.modulate.a = clampf(5.0 - _age, 0.0, 0.8) if _part == 0 else 0.0
	_fade.color.a = 1.0 - clampf(minf(_elapsed, _duration - _elapsed) / FADE, 0.0, 1.0)
	for layer: Node in _stage.get_children():
		if layer is SpaceLayer and not layer.name.begins_with("Debris"):
			(layer as SpaceLayer).scroll(_elapsed)
	if _part == 1:
		_show_planet()
		_show_debris()
	_show_ship()
	_show_text()


#region Text

func _show_text() -> void:
	var block: IntroScript.Block = null
	for candidate: IntroScript.Block in _blocks:
		if _elapsed >= candidate.start() - TEXT_FADE and _elapsed < candidate.end() + TEXT_FADE:
			block = candidate
	_terminal.visible = true
	var in_terminal: bool = block != null and block.is_terminal()
	for part: Control in [_heading, _counter, _body, _face]:
		part.visible = in_terminal
	_thought.visible = block != null and not in_terminal
	_block = block
	_terminal.queue_redraw()
	if block == null:
		return
	var page: IntroScript.Page = block.pages[0]
	for candidate: IntroScript.Page in block.pages:
		if _elapsed >= candidate.start:
			page = candidate
	var label: Label = _body if in_terminal else _thought
	label.text = page.text
	label.visible_characters = page.characters_at(_elapsed)
	if not in_terminal:
		# Thoughts surface and sink one at a time.
		label.modulate.a = clampf(minf(_elapsed - page.start, page.end - _elapsed) / TEXT_FADE, 0.0, 1.0)
		return
	var ink: Color = _ink()
	ink.a = clampf(minf(_elapsed - block.start() + TEXT_FADE, block.end() + TEXT_FADE - _elapsed) / TEXT_FADE, 0.0, 1.0)
	_heading.text = block.title
	_counter.text = "%02d / %02d" % [block.pages.find(page) + 1, block.pages.size()]
	for part: Control in [_heading, _counter, _body]:
		part.modulate = ink
	_face.modulate.a = ink.a
	_face.set("clock", _elapsed)
	_face.set("energy", absf(sin(_elapsed * 11.0)) if _elapsed > page.start and _elapsed < page.typed else 0.0)
	_face.queue_redraw()


## Green while all is well, hot amber for the terminal that reports the failure.
func _ink() -> Color:
	return ALARM if _part == 1 and _block == _blocks.back() else GREEN


func _draw_terminal() -> void:
	if _block == null or not _block.is_terminal():
		return
	var ink: Color = _ink()
	var shown: float = _heading.modulate.a
	var line: float = maxf(1.0, roundf(_unit))
	var bar: float = 35 * _unit
	_terminal.draw_rect(_panel, Color(0.008, 0.02, 0.022, 0.88 * shown))
	_terminal.draw_rect(Rect2(_panel.position, Vector2(_panel.size.x, bar)), Color(ink, 0.14 * shown))
	_terminal.draw_rect(Rect2(_panel.position + Vector2(0, bar - line), Vector2(_panel.size.x, line)), Color(ink, shown))
	_terminal.draw_rect(_panel, Color(ink, 0.72 * shown), false, line * 2)
	var prompt: Vector2 = Vector2(_panel.position.x + 20 * _unit, _body.position.y)
	var pixels: int = _body.get_theme_font_size("font_size")
	_terminal.draw_string(MONO, prompt + Vector2(0, MONO.get_ascent(pixels)), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color(ink, shown))

#endregion


#region Ship

## Part 1: adrift from the last two thoughts on. The engines light once Nine has counted down.
func _drift_path() -> Array[Vector3]:
	var entrance: float = _last_thought(1).start
	var ignition: float = _ignition()
	return [
		Vector3(entrance, -1.25, -62),
		Vector3(lerpf(entrance, ignition, 0.5), -0.72, -57),
		Vector3(ignition, -0.2, -52),
		Vector3(_duration, 0.5, -56),
	]


## Counts back from the end: 0 is the last thought, 1 the one before it.
func _last_thought(back: int) -> IntroScript.Page:
	var pages: Array[IntroScript.Page] = []
	for block: IntroScript.Block in _blocks:
		if not block.is_terminal():
			pages.append_array(block.pages)
	if pages.is_empty():
		return _blocks[0].pages[0]
	return pages[maxi(0, pages.size() - 1 - back)]


func _ignition() -> float:
	var last: IntroScript.Block = _blocks.back() as IntroScript.Block
	return last.pages.back().typed


## Part 2: a slow approach along the top, over the planet as it fills the screen, out the far side,
## then round and down.
func _crash_path() -> Array[Vector3]:
	var alarm: float = _alarm().start()
	var closing: float = _alarm().pages.back().start
	var over: float = lerpf(alarm, closing, 0.6)
	_hits = [alarm + 0.2, lerpf(alarm, over, 0.55), over + 0.5, _text_end - 1.0]
	return [
		Vector3(0.0, -1.2, -92),
		Vector3(alarm * 0.45, -0.78, -92),
		Vector3(alarm, -0.42, -96),
		Vector3(over, 0.0, -98),
		Vector3(closing, 0.3, -100),
		Vector3(_text_end, 0.68, -98),
		Vector3(_text_end + 1.2, 0.87, -58),
		Vector3(_text_end + 2.3, 0.72, 10),
		Vector3(_text_end + 3.5, 0.4, 38),
		Vector3(_text_end + CRASH_AFTER, 0.04, 8),
	]


func _alarm() -> IntroScript.Block:
	return _blocks.back() as IntroScript.Block


func _ship_at(time: float) -> Vector2:
	var last: int = _path.size() - 1
	var i: int = 0
	while i < last - 1 and time > _path[i + 1].x:
		i += 1
	var from: Vector3 = _path[i]
	var to: Vector3 = _path[i + 1]
	var before: Vector3 = _path[i - 1] if i > 0 else from * 2.0 - to
	var after: Vector3 = _path[i + 2] if i + 2 <= last else to * 2.0 - from
	var weight: float = clampf(inverse_lerp(from.x, to.x, time), 0.0, 1.0)
	var span: float = to.x - from.x
	return Vector2(
		cubic_interpolate_in_time(from.y, to.y, before.y, after.y, weight, span, before.x - from.x, after.x - from.x) * _half,
		cubic_interpolate_in_time(from.z, to.z, before.z, after.z, weight, span, before.x - from.x, after.x - from.x))


func _show_ship() -> void:
	var at: Vector2 = _ship_at(_elapsed)
	var ahead: Vector2 = _ship_at(_elapsed + 0.05) - _ship_at(_elapsed - 0.05)
	# The sprite points up; its heading follows the path.
	_ship.rotation = ahead.angle() + PI * 0.5 if ahead.length() > 0.01 else _ship.rotation
	_ship.scale = Vector2.ONE * SHIP_SIZES[_part]
	_ship.modulate = Color.WHITE
	_ship.visible = true
	if _part == 0:
		_ship.frame = ShipFrame.ENGINES if _elapsed >= _ignition() else ShipFrame.DRIFT
		at.y += sin(_elapsed * 0.8) * 2.0
	else:
		_ship.frame = _approach_frame()
		for hit: float in _hits:
			var since: float = _elapsed - hit
			if since >= 0.0 and since < 0.7:
				var force: float = 1.0 - since / 0.7
				at += Vector2(sin(since * 61.0), cos(since * 47.0)) * 5.0 * force
				_ship.rotation += sin(since * 23.0) * 0.35 * force
				if since < 0.12:
					_ship.modulate = Color(3.0, 2.2, 1.6)
		var fall: float = clampf(inverse_lerp(_text_end + 1.4, _text_end + CRASH_AFTER, _elapsed), 0.0, 1.0)
		_ship.scale *= lerpf(1.0, 0.06, pow(fall, 1.4))
		_ship.visible = fall < 1.0
	_ship.position = at
	_effects.queue_redraw()


func _approach_frame() -> ShipFrame:
	if _elapsed >= _hits[2]:
		return ShipFrame.DAMAGED
	return ShipFrame.HOT if _elapsed >= _alarm().start() - 3.0 else ShipFrame.ENGINES


## Sparks where debris hits, smoke behind the damaged ship, and the flash where it goes down.
func _draw_effects() -> void:
	if _part == 0:
		return
	var crash: float = _text_end + CRASH_AFTER
	for i: int in 26:
		var born: float = (floorf(_elapsed / 0.09) - i) * 0.09
		if born < _hits[2] or born > crash:
			continue
		var puff_age: float = (_elapsed - born) / 2.4
		var size_then: float = lerpf(1.0, 0.1, clampf(inverse_lerp(_text_end + 1.4, crash, born), 0.0, 1.0))
		var puff: float = roundf(lerpf(3.0, 8.0, puff_age) * size_then)
		var sway: Vector2 = Vector2(sin(born * 91.0), cos(born * 57.0)) * 5.0 * size_then
		var tint: Color = Color("ff9a3c") if puff_age < 0.12 else Color("a29aa8")
		_pixel(_ship_at(born) + sway, puff, Color(tint, (1.0 - puff_age) * 0.8))
	for hit: float in _hits:
		_burst(_ship_at(hit), _elapsed - hit, 34.0, 0.6)
	var flash: float = _elapsed - crash
	if flash >= 0.0 and flash < 0.9:
		_pixel(_ship_at(crash), roundf(26.0 * (1.0 - flash / 0.9)), Color("fff1c4"))
	_burst(_ship_at(crash), flash, 24.0, 0.9)


func _burst(at: Vector2, since: float, reach: float, lasts: float) -> void:
	if since < 0.0 or since > lasts:
		return
	var spread: float = sqrt(since / lasts)
	for i: int in 12:
		var way: Vector2 = Vector2.from_angle(i * 2.4) * reach * (0.5 + 0.5 * absf(sin(i * 5.1)))
		_pixel(at + way * spread, 4.0 if since < lasts * 0.5 else 2.0, Color("ffd27a") if i % 2 == 0 else Color("ff7a33"))


func _pixel(at: Vector2, width: float, color: Color) -> void:
	_effects.draw_rect(Rect2((at - Vector2.ONE * width * 0.5).round(), Vector2.ONE * width), color)

#endregion


#region Planet and debris

## Starts small on the far side and arrives in the middle, full size, as the ship passes over it.
func _show_planet() -> void:
	var arrival: float = _path[3].x
	var near: float = clampf(_elapsed / arrival, 0.0, 1.0)
	var full: float = minf(PLANET_FULL * STAGE_HEIGHT, _half * 2.0 * 0.86)
	# Small for most of the approach, then it looms.
	var across: float = PLANET_START * STAGE_HEIGHT * pow(full / (PLANET_START * STAGE_HEIGHT), pow(near, 1.7))
	across *= 1.0 + 0.012 * maxf(0.0, _elapsed - arrival)
	var square: float = across / PLANET_IN_SQUARE
	var centre: Vector2 = Vector2(0.66 * _half, -34.0).lerp(Vector2.ZERO, pow(near, 2.0))
	_planet.size = Vector2.ONE * square
	_planet.position = centre - _planet.size * 0.5
	# Redrawn finer in steps of 8, so the coastline does not shimmer on every frame.
	(_planet.material as ShaderMaterial).set_shader_parameter(&"pixels", maxi(48, roundi(square / PLANET_PIXEL / 8.0) * 8))


## The debris field waits off the right edge until the ship nears the planet.
func _show_debris() -> void:
	var since: float = _elapsed - (_alarm().start() - 2.2)
	for layer: SpaceLayer in [$Guardia/DebrisBack, $Guardia/DebrisFront]:
		layer.visible = since > 0.0
		layer.scroll(since - _half / layer.speed)

#endregion


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)


func _unhandled_input(event: InputEvent) -> void:
	if _leaving or _age < SKIP_GRACE_SECONDS:
		return
	var skip: bool = false
	if event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"ui_cancel"):
		skip = true
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		skip = true
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		skip = true
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		skip = true
	if skip:
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	_leaving = true
	AudioManager.stop_bgm()
	var fade: Tween = create_tween()
	fade.tween_property(_fade, "color:a", 1.0, 0.4)
	fade.parallel().tween_property(_terminal, "modulate:a", 0.0, 0.4)
	await fade.finished
	LoadingScreen.change_scene(get_tree(), next_scene)
