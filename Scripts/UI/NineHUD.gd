extends Control

const Lines = preload("res://Scripts/UI/NineLines.gd")
const Face = preload("res://Scripts/UI/NineFace.gd")
const Style = preload("res://Scripts/UI/Menus/shards_menu_style.gd")
@export var read_delay: float = 2.5
@onready var face: Face = %Face as Face
@onready var caption: Label = %Caption as Label
@onready var scroll: ScrollContainer = %Scroll as ScrollContainer
var _spectrum: AudioEffectSpectrumAnalyzerInstance
var _on_yes: Callable
var _pending: Array[String] = []
var _current_clip: String = ""
var _remaining: float = 0.0
var _was_paused: bool = false
var _elapsed: float = 0.0
var _manual_scroll: bool = false

func _ready() -> void:
	hide()
	%Choices.hide()
	%Card.add_theme_stylebox_override("panel", Style.box(Color("101522"), Color("58647b"), 2, 0))
	%TextPanel.add_theme_stylebox_override("panel", Style.box(Color("eef4f5"), Color("0cb6cc"), 3, 0))
	Style.style_button(%Yes)
	Style.style_button(%No)
	%Yes.pressed.connect(_finish.bind(true))
	%No.pressed.connect(_finish.bind(false))
	SignalBus.nine_choice_requested.connect(_begin)
	SignalBus.nine_dismiss_requested.connect(_dismiss)
	SignalBus.combat_started.connect(_on_combat_started)
	SignalBus.day_night_changed.connect(_on_night_changed)
	var bus: int = AudioServer.get_bus_index(&"Voice")
	if bus >= 0:
		for i: int in AudioServer.get_bus_effect_count(bus):
			if AudioServer.get_bus_effect(bus, i) is AudioEffectSpectrumAnalyzer:
				_spectrum = AudioServer.get_bus_effect_instance(bus, i) as AudioEffectSpectrumAnalyzerInstance

func make_nine_talk(sound_file_name: String) -> void:
	var clip: String = sound_file_name.get_basename()
	var immediate: bool = clip in ["grove-gate", "grove-cave", "grove-ready", "cant-sleep-here"] or Lines.TEXT_ONLY.has(clip)
	if immediate and not %Choices.visible and _can_speak():
		_begin(clip)
		return
	if not _pending.has(clip) and (not visible or clip != _current_clip):
		_pending.append(clip)

func _can_speak() -> bool:
	return not get_tree().paused and not KeyboardModal.is_any_open() and not GameState.is_battle_in_progress()

func _begin(clip: String, confirm: Callable = Callable()) -> void:
	if Lines.TEXT_ONLY.has(clip):
		show_message(Lines.TEXT_ONLY[clip], "", confirm)
		_current_clip = clip
		return
	show_message(Lines.CAPTIONS.get(clip, clip.replace("-", " ").capitalize()), clip, confirm)

## Text-only and voiced cards use the same layout. Passing a callback requires Yes or No.
func show_message(message: String, clip: String = "", confirm: Callable = Callable(), seconds: float = 0.0) -> void:
	if visible:
		_finish(false)
	_current_clip = clip
	_on_yes = confirm
	%Choices.visible = confirm.is_valid()
	mouse_filter = MOUSE_FILTER_STOP if %Choices.visible else MOUSE_FILTER_IGNORE
	if %Choices.visible:
		_was_paused = get_tree().paused
		get_tree().paused = true
	caption.text = message
	scroll.scroll_vertical = 0
	_manual_scroll = false
	_elapsed = 0.0
	modulate.a = 1.0
	show()
	if %Choices.visible:
		%No.grab_focus()
	if not clip.is_empty():
		AudioManager.play_voice(clip)
	_remaining = seconds if seconds > 0.0 else maxf(4.0, caption.text.length() / 16.0) + read_delay

func _finish(accepted: bool) -> void:
	var callback: Callable = _on_yes
	_on_yes = Callable()
	if %Choices.visible:
		get_tree().paused = _was_paused
		%Choices.hide()
	hide()
	if AudioManager.is_voice_playing():
		AudioManager.get_voice_player().stop()
	if accepted and callback.is_valid():
		callback.call()

func _dismiss(prefix: String) -> void:
	for i: int in range(_pending.size() - 1, -1, -1):
		if _pending[i].begins_with(prefix):
			_pending.remove_at(i)
	if visible and _current_clip.begins_with(prefix):
		_finish(false)

func _on_night_changed(night: bool) -> void:
	if not night:
		_dismiss("grove-night")

func _on_combat_started(_group: Variant, _party: Array, _facing: String) -> void:
	if visible:
		_finish(false)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if %Choices.visible:
		if event.is_action_pressed(&"ui_cancel"):
			get_viewport().set_input_as_handled()
			_finish(false)
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		if not %Card.get_global_rect().has_point(event.position):
			return
		_manual_scroll = true
		_remaining = maxf(_remaining, 5.0)
		if (event is InputEventMouseButton and event.double_click) or (event is InputEventScreenTouch and event.double_tap):
			get_viewport().set_input_as_handled()
			_finish(false)

func _process(delta: float) -> void:
	if not visible:
		if not _pending.is_empty() and _can_speak():
			_begin(_pending.pop_front())
		return
	_elapsed += delta
	face.clock += delta
	var level: float = 0.0
	if AudioManager.is_voice_playing():
		if _spectrum != null:
			level = _spectrum.get_magnitude_for_frequency_range(200, 4000).length() * 10.0
		level = clampf(level, 0.42, 1.0)
	face.energy = lerpf(face.energy, level, minf(delta * 15.0, 1.0))
	face.queue_redraw()
	if not _manual_scroll and _elapsed > 3.0 and not %Choices.visible:
		scroll.scroll_vertical = int((_elapsed - 3.0) * 22.0)
	if %Choices.visible:
		return
	_remaining -= delta
	if AudioManager.is_voice_playing():
		_remaining = maxf(_remaining, read_delay)
	modulate.a = clampf(_remaining / 0.4, 0.0, 1.0)
	if _remaining <= 0.0:
		_finish(false)
