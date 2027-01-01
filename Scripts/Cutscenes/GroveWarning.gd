extends CanvasLayer
## Shared timing, sound and lettering for the South Gate and summit warnings.
## Run either warning scene by itself to preview.
@export var mountain: bool = false
const SUMMIT_LINES: Array[String] = [
	"I warned you\nin the woods.",
	"That was me\nbeing kind.",
	"Save your\nstrength.",
	"Don't bother\nrunning.",
	"You can't\nescape.",
	"I will\nfind you.",
	"I WILL",
	"END\nYOU"
]
const SUMMIT_STARTS: Array[float] = [3.2, 6.15, 9.75, 13.05, 16.4, 19.95, 23.7, 26.5, 28.5]
# Horizontal position and apparent height. Each lunge loses less ground on the recoil.
const SUMMIT_POSES: Array[Vector2] = [
	Vector2(.18,.18), Vector2(.39,.25), Vector2(.23,.31), Vector2(.41,.38),
	Vector2(.26,.46), Vector2(.36,.55), Vector2(.24,.64), Vector2(.25,.78)
]
const FONT: Font = preload("res://resources/Fonts/PixeloidSans-Bold.ttf")
const DRONE: AudioStreamOggVorbis = preload("res://cutscenes/lore/audio/boss_bg.ogg")
const ROAR: AudioStreamOggVorbis = preload("res://cutscenes/lore/audio/boss_roar.ogg")
const GLITCH: AudioStreamOggVorbis = preload("res://cutscenes/lore/audio/boss_glitch.ogg")
const LINES: Array[String] = [
	"It would be\na mercy\nto kill you",
	"but there is\nno mercy here",
	"leave now,\nor else",
	"You Will Be\nHunted...",
	"We will\nfind you...",
	"PAIN and\nTORMENT\nwill be",
	"ETERNAL"
]
const STARTS: Array[float] = [3.2, 6.15, 9.75, 13.05, 16.4, 19.95, 23.7, 26.5]
# Eye position, width in screen fractions. Negative x travel is a leftward drift.
const POSES: Array[Vector3] = [
	Vector3(.19,.45,.34), Vector3(.81,.39,.36), Vector3(.74,.48,.40),
	Vector3(.21,.43,.43), Vector3(.80,.44,.48), Vector3(.21,.43,.52),
	Vector3(.50,.27,.65), Vector3(.12,.41,1.12), Vector3(.90,.35,1.32),
	Vector3(.34,.64,1.58), Vector3(.68,.42,1.85), Vector3(.46,.50,2.72)
]
const CUTS: Array[float] = [0., 6.15, 9.75, 13.05, 16.4, 19.95, 23.7, 26.5, 26.86, 27.22, 27.58, 27.94]
const END: float = 29.25
const GLYPHS: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const JERK: Array[float] = [0., .13, -.08, .22, -.16, -.16, .07, -.04, .18, .04, -.11, .12]

@onready var _surface: ShaderMaterial = $Forest.material as ShaderMaterial
@onready var _words: Control = $Words as Control
var _bed: AudioStreamPlayer
var _roar: AudioStreamPlayer
var _glitch: AudioStreamPlayer
var _time: float = 0.0
var _shot: int = 0
var _after: Callable
var _paused_before: bool = false
var _preview: bool = false


func _ready() -> void:
	set_process(false)
	_words.draw.connect(_draw_words)
	if mountain:
		SignalBus.mountain_warning_requested.connect(play)
	else:
		SignalBus.grove_warning_requested.connect(play)
	_preview = get_tree().current_scene == self
	if _preview:
		play(Callable())


func _sound(stream: AudioStreamOggVorbis, bus: StringName, db: float, repeat: bool = false) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	var clip: AudioStreamOggVorbis = stream.duplicate() as AudioStreamOggVorbis
	clip.loop = repeat
	player.stream = clip
	player.bus = bus
	player.volume_db = db
	add_child(player)
	return player


func play(after: Callable) -> void:
	if visible:
		return
	_after = after
	_paused_before = get_tree().paused
	get_tree().paused = true
	_time = 0.0
	_shot = 0
	visible = true
	_bed = _sound(DRONE, &"Music", -11.0, true)
	_roar = _sound(ROAR, &"SFX", -4.0)
	_glitch = _sound(GLITCH, &"SFX", 0.0)
	_bed.play()
	_roar.play()
	_render()
	set_process(true)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	get_viewport().set_input_as_handled()
	if _time > 1.3 and event.is_action_pressed(&"ui_cancel"):
		_finish()


func _exit_tree() -> void:
	if visible:
		get_tree().paused = _paused_before


func _finish() -> void:
	set_process(false)
	visible = false
	for sound: AudioStreamPlayer in [_bed, _roar, _glitch]:
		sound.stop()
		sound.queue_free()
	get_tree().paused = _paused_before
	var callback: Callable = _after
	_after = Callable()
	if callback.is_valid():
		callback.call()
	elif _preview:
		get_tree().quit()


func _process(delta: float) -> void:
	_time += delta
	if _time >= END:
		_finish()
		return
	var shots: int = SUMMIT_POSES.size() if mountain else CUTS.size()
	while _shot + 1 < shots and _time >= CUTS[_shot + 1]:
		_shot += 1
		# The second threat and the third share one continuous drift.
		if mountain or _shot != 2:
			_glitch.play()
	_render()


func _pose(index: int, elapsed: float) -> Vector3:
	if mountain:
		return _summit_pose(index, elapsed)
	var pose: Vector3 = POSES[index]
	var step: int = floori(elapsed * 10.0)
	# Lock the last impact to the pupil, even on a wide phone display.
	if index == POSES.size() - 1:
		var aspect: float = _words.size.x / maxf(_words.size.y, 1.0)
		pose.y -= .113 * pose.z * aspect
	var direction: float = 1.0 if pose.x < .5 else -1.0
	var jitter: float = JERK[step % JERK.size()]
	if index < 6:
		pose.x += direction * minf(.07, step * .0015)
		pose.y += sin(step * .24) * .026
		pose.z += step * .0006
	pose.x += jitter * (.29 if elapsed < .48 and index != 2 else .065)
	pose.y += JERK[(step + 5) % JERK.size()] * .09
	return pose


func _summit_pose(index: int, elapsed: float) -> Vector3:
	var aspect: float = _words.size.x / maxf(_words.size.y, 1.0)
	var pose: Vector2 = SUMMIT_POSES[index]
	var x: float = pose.x
	var height: float = pose.y
	var y: float = .56
	if index < SUMMIT_POSES.size() - 1:
		# Hold each displaced frame. The retreats get shorter as the cube approaches.
		var phase: float = fmod(elapsed, 1.58)
		var side: float = 1.0 if index % 2 == 0 else -1.0
		var recoil: float = 1.0 - .11 * index
		if phase < .16:
			x += side * .09 * recoil
			height *= 1.18
			y -= .075
		elif phase < .41:
			x -= side * .048 * recoil
			height *= 1.0 - .12 * recoil
		elif phase > .96 and phase < 1.12:
			x += side * .054 * recoil
			y += .05
			height *= 1.09
		else:
			height *= 1.04
	else:
		y = .5
	var width: float = minf(.45, height / aspect)
	return Vector3(minf(x, .50 - width * .5), y - .15 * width * aspect, width)


func _render() -> void:
	var age: float = _time - CUTS[_shot]
	var jumped: bool = _shot != 0 and (mountain or _shot != 2)
	var impact: float = 1.0 - smoothstep(0., .19, age) if jumped else 0.0
	var trail: float = 1.0 - smoothstep(.04, .29, age) if jumped else 0.0
	var light: float = smoothstep(1.3, 3.55, _time) * (1.0 - smoothstep(28.34, 28.82, _time))
	_surface.set_shader_parameter("seconds", _time)
	_surface.set_shader_parameter("aspect", _words.size.x / maxf(_words.size.y, 1.0))
	_surface.set_shader_parameter("exposure", light)
	_surface.set_shader_parameter("rupture", impact)
	_surface.set_shader_parameter("figure", _pose(_shot, age))
	_surface.set_shader_parameter("echo_strength", trail * .83)
	if trail > 0.0:
		_surface.set_shader_parameter("echo_pose", _pose(_shot - 1, CUTS[_shot] - CUTS[_shot - 1] - .01))
	if _time > 28.38:
		_bed.volume_db = lerpf(-11., -65., smoothstep(28.38, END, _time))
	_words.queue_redraw()


static func decode(word: String, age: float, seed_index: int) -> String:
	var result: String = ""
	for i: int in word.length():
		var ch: String = word[i]
		var original: int = GLYPHS.find(ch.to_upper())
		var stage: int = floori(age / .094)
		if original >= 0 and stage < 2 + (seed_index + i) % 2:
			var offset: int = 1 + (seed_index * 7 + i * 13 + stage * 9) % 25
			ch = GLYPHS[(original + offset) % 26]
			if word[i] != word[i].to_upper():
				ch = ch.to_lower()
		result += ch
	return result


func _draw_words() -> void:
	var lines: Array[String] = SUMMIT_LINES if mountain else LINES
	var starts: Array[float] = SUMMIT_STARTS if mountain else STARTS
	if _shot >= lines.size() or _time < starts[_shot]:
		return
	var elapsed: float = _time - starts[_shot] - .30
	var fade: float = smoothstep(0., .25, starts[_shot + 1] - _time)
	var rows: PackedStringArray = lines[_shot].split("\n")
	var final_word: bool = _shot == lines.size() - 1
	var center: Vector2 = _words.size * (Vector2(.5, .73) if final_word else Vector2(.72 if POSES[_shot].x < .5 else .28, .52))
	var limit: float = _words.size.x * (.82 if final_word else .48)
	if mountain:
		center = _words.size * Vector2(.74, .5)
		limit = _words.size.x * (.44 if final_word else .40)
	var pixels: int = int(_words.size.y * (.17 if final_word else .099))
	if mountain and final_word:
		pixels = int(_words.size.y * .32)
		elapsed = _time - starts[_shot]
	for row: String in rows:
		var width: float = FONT.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
		pixels = maxi(10, floori(pixels * minf(1.0, limit / width)))
	var line_height: float = pixels * 1.22
	var baseline: float = center.y - line_height * (rows.size() - 1) * .5 + pixels * .35
	var count: int = 0
	for row: String in rows:
		var left: float = center.x - FONT.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * .5
		for word: String in row.split(" "):
			var age: float = elapsed if mountain and final_word else elapsed - count * .195
			var width: float = FONT.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
			if age >= 0.0:
				var opacity: float = smoothstep(0., .31, age)
				var zoom: float = lerpf(.48, 1., opacity)
				var scrambled: String = decode(word, age, count + _shot)
				var span: float = FONT.get_string_size(scrambled, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
				var pivot: Vector2 = Vector2(left + width * .5, baseline - pixels * .35)
				_words.draw_set_transform(pivot.round(), 0., Vector2(zoom * width / maxf(1., span), zoom))
				_words.draw_string(FONT, Vector2(-span * .5, pixels * .35), scrambled, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color(1,1,1,opacity * fade))
			left += FONT.get_string_size(word + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
			count += 1
		baseline += line_height
	_words.draw_set_transform(Vector2.ZERO)
