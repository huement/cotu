# res://Scripts/UI/party_slot_portrait.gd
@tool
class_name PartySlotPortrait
extends Control

@export var slot_index: int = 0

@export_group("Layout & Dimensions")
@export var portrait_size: Vector2 = Vector2(48.0, 48.0):
	set(value):
		portrait_size = value
		_apply_layout_settings()

@export var bar_height: float = 4.0:
	set(value):
		bar_height = value
		_apply_layout_settings()

@export_group("Feature Toggles")
@export var show_atb_bar: bool = true:
	set(value):
		show_atb_bar = value
		_apply_layout_settings()

@export var show_mp_bar: bool = true:
	set(value):
		show_mp_bar = value
		_apply_layout_settings()

@onready var content_vbox: VBoxContainer = %ContentVBox as VBoxContainer
@onready var portrait_frame: TextureRect = %PortraitFrame as TextureRect
@onready var portrait_texture: TextureRect = %PortraitTexture as TextureRect
@onready var hp_bar: ProgressBar = %HPBar as ProgressBar
@onready var mp_bar: ProgressBar = %MPBar as ProgressBar
@onready var atb_bar: ProgressBar = %ATBBar as ProgressBar
@onready var highlight_rect: TextureRect = %Highlight as TextureRect

## The character this slot shows (set in setup_slot) and whether the downed portrait is showing.
var _character: CatCharacter = null
var _shown_down: bool = false
var _last_hp: int = -1
var _explicit_flash_frame: int = -1

var _shine_material: ShaderMaterial = null
var _shine_tween: Tween = null
var _damage_flash_tween: Tween = null
var _status_badge_row: HBoxContainer = null
var _hp_fill_normal: StyleBoxFlat = null
var _hp_fill_poison: StyleBoxFlat = null

const HP_COLOR_NORMAL := Color(0.2754111, 0.9034853, 0.53732586, 1.0)
const HP_COLOR_POISON := Color(0.72, 1.0, 0.12, 1.0)
const FRAME_TINT_POISON := Color(0.55, 1.0, 0.42, 1.0)


func _ready() -> void:
	_apply_layout_settings()
	if is_instance_valid(highlight_rect):
		highlight_rect.hide()

	_setup_shine_shader()

	if not Engine.is_editor_hint():
		_connect_signal_listeners()
		mouse_entered.connect(_on_mouse_entered)
		mouse_exited.connect(_on_mouse_exited)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_play_pressed_feedback()
			if get_tree().root.has_node("SignalBus"):
				SignalBus.portrait_clicked.emit(slot_index)


func _setup_shine_shader() -> void:
	var p_rect: TextureRect = portrait_texture if portrait_texture else get_node_or_null("%PortraitTexture") as TextureRect
	if not is_instance_valid(p_rect):
		return

	# Load and assign a unique ShaderMaterial instance so portraits animate independently
	var shader_res: Shader = load("res://Shaders/portrait_shine.gdshader") as Shader
	if is_instance_valid(shader_res):
		_shine_material = ShaderMaterial.new()
		_shine_material.shader = shader_res
		p_rect.material = _shine_material


func _on_mouse_entered() -> void:
	_play_shine_sweep(0.35)


func _on_mouse_exited() -> void:
	# Reset scale or modulation if mouse leaves
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(self, "modulate", Color.WHITE, 0.15)


func _play_shine_sweep(duration: float = 0.35) -> void:
	if not is_instance_valid(_shine_material):
		return

	if _shine_tween and _shine_tween.is_running():
		_shine_tween.kill()

	_shine_material.set_shader_parameter("shine_progress", -0.5)
	_shine_tween = create_tween()
	_shine_tween.tween_property(_shine_material, "shader_parameter/shine_progress", 1.5, duration) \
			.set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_OUT)


## Flashes this portrait red via the portrait shader when the character takes damage.
func flash_damage(intensity: float = 1.0, duration: float = 0.35) -> void:
	if not is_instance_valid(_shine_material):
		_setup_shine_shader()
	if not is_instance_valid(_shine_material):
		return

	if _damage_flash_tween and _damage_flash_tween.is_running():
		_damage_flash_tween.kill()

	_shine_material.set_shader_parameter(&"damage_flash", clampf(intensity, 0.0, 1.0))
	_damage_flash_tween = create_tween()
	_damage_flash_tween.tween_property(_shine_material, "shader_parameter/damage_flash", 0.0, maxf(0.08, duration)) \
			.set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_OUT)


func _play_pressed_feedback() -> void:
	# Quick pulse and scale burst for immediate press response
	var tween: Tween = create_tween().set_parallel(true)
	modulate = Color(1.4, 1.4, 1.2, 1.0)
	tween.tween_property(self, "modulate", Color.WHITE, 0.2)
	_play_shine_sweep(0.2)


func _apply_layout_settings() -> void:
	var vbox: VBoxContainer = content_vbox if content_vbox else get_node_or_null("%ContentVBox") as VBoxContainer
	var frame_node: TextureRect = portrait_frame if portrait_frame else get_node_or_null("%PortraitFrame") as TextureRect
	var p_rect: TextureRect = portrait_texture if portrait_texture else get_node_or_null("%PortraitTexture") as TextureRect
	var h_bar: ProgressBar = hp_bar if hp_bar else get_node_or_null("%HPBar") as ProgressBar
	var m_bar: ProgressBar = mp_bar if mp_bar else get_node_or_null("%MPBar") as ProgressBar
	var a_bar: ProgressBar = atb_bar if atb_bar else get_node_or_null("%ATBBar") as ProgressBar

	if frame_node:
		frame_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		frame_node.custom_minimum_size = portrait_size
		frame_node.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if p_rect:
		p_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		p_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		p_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if h_bar:
		h_bar.show_percentage = false
		h_bar.custom_minimum_size = Vector2(portrait_size.x, bar_height)
		h_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if m_bar:
		m_bar.show_percentage = false
		m_bar.custom_minimum_size = Vector2(portrait_size.x, bar_height)
		m_bar.visible = show_mp_bar
		m_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if a_bar:
		a_bar.show_percentage = false
		a_bar.custom_minimum_size = Vector2(portrait_size.x, bar_height)
		a_bar.visible = show_atb_bar
		a_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if vbox:
		vbox.custom_minimum_size = Vector2(portrait_size.x, 0.0)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sep: float = float(vbox.get_theme_constant("separation")) if vbox else 2.0
	var total_height: float = portrait_size.y + sep + bar_height
	if show_mp_bar:
		total_height += sep + bar_height
	if show_atb_bar:
		total_height += sep + bar_height

	custom_minimum_size = Vector2(portrait_size.x, total_height)
	size = custom_minimum_size


func _connect_signal_listeners() -> void:
	var sb: Node = SignalBus
	if is_instance_valid(sb):
		if sb.has_signal("turn_meter_updated") and not sb.turn_meter_updated.is_connected(_on_turn_meter_updated):
			sb.turn_meter_updated.connect(_on_turn_meter_updated)
		if sb.has_signal("character_health_changed") and not sb.character_health_changed.is_connected(_on_character_health_changed):
			sb.character_health_changed.connect(_on_character_health_changed)
		if sb.has_signal("character_mana_changed") and not sb.character_mana_changed.is_connected(_on_character_mana_changed):
			sb.character_mana_changed.connect(_on_character_mana_changed)
		if sb.has_signal("character_damage_flash_requested") and not sb.character_damage_flash_requested.is_connected(_on_damage_flash_requested):
			sb.character_damage_flash_requested.connect(_on_damage_flash_requested)
		if sb.has_signal("character_status_changed") and not sb.character_status_changed.is_connected(_on_character_status_changed):
			sb.character_status_changed.connect(_on_character_status_changed)
		if sb.has_signal("combat_ended") and not sb.combat_ended.is_connected(_on_combat_ended_refresh):
			sb.combat_ended.connect(_on_combat_ended_refresh)


func setup_slot(character: CatCharacter) -> void:
	_character = character
	if character == null:
		_last_hp = -1
		hide()
		return

	show()
	_last_hp = int(character.get("current_hp")) if "current_hp" in character else 0
	_shown_down = _last_hp <= 0
	if is_instance_valid(_shine_material):
		_shine_material.set_shader_parameter(&"damage_flash", 0.0)
	_update_portrait_image(character)
	_refresh_stats(character)
	_refresh_status_indicators(character)

	var a_bar: ProgressBar = atb_bar if atb_bar else get_node_or_null("%ATBBar") as ProgressBar
	if is_instance_valid(a_bar):
		a_bar.min_value = 0.0
		a_bar.max_value = 100.0
		a_bar.value = 0.0


## hp_override >= 0: use that HP instead of the character's (battle HP lives on the Combatant
## until the fight ends, so the battle HUD passes the value from character_health_changed).
func _update_portrait_image(character: CatCharacter, hp_override: int = -1) -> void:
	var p_rect: TextureRect = portrait_texture if portrait_texture else get_node_or_null("%PortraitTexture") as TextureRect
	if p_rect == null or character == null:
		return

	var hp_val: int = hp_override if hp_override >= 0 else (character.get("current_hp") if "current_hp" in character else 1)
	if hp_val <= 0 and ResourceLoader.exists("res://ui/portrait-down.png"):
		p_rect.texture = load("res://ui/portrait-down.png") as Texture2D
		return

	if "portrait" in character and character.portrait:
		p_rect.texture = character.portrait
	elif "portrait_texture" in character and character.portrait_texture:
		p_rect.texture = character.portrait_texture
	elif "portrait_path" in character and not character.portrait_path.is_empty():
		if ResourceLoader.exists(character.portrait_path):
			p_rect.texture = load(character.portrait_path) as Texture2D


func _refresh_stats(character: CatCharacter) -> void:
	var h_bar: ProgressBar = hp_bar if hp_bar else get_node_or_null("%HPBar") as ProgressBar
	var m_bar: ProgressBar = mp_bar if mp_bar else get_node_or_null("%MPBar") as ProgressBar

	if character == null:
		return

	var hp_val: int = character.get("current_hp") if "current_hp" in character else 10
	var max_hp_val: int = character.get("max_hp") if "max_hp" in character else 10

	if h_bar:
		h_bar.min_value = 0
		h_bar.max_value = max(1, max_hp_val)
		h_bar.value = hp_val

	var energy_val: int = character.get("current_energy") if "current_energy" in character else 10
	var max_energy_val: int = character.get("max_energy") if "max_energy" in character else 10

	if m_bar:
		m_bar.min_value = 0
		m_bar.max_value = max(1, max_energy_val)
		m_bar.value = energy_val


func set_active(is_active: bool) -> void:
	var h_rect: Control = highlight_rect if is_instance_valid(highlight_rect) else get_node_or_null("%Highlight") as Control
	if is_instance_valid(h_rect):
		h_rect.visible = is_active


func _on_damage_flash_requested(target_slot: int, intensity: float = 1.0, duration: float = 0.35) -> void:
	if _character == null:
		return
	if target_slot == slot_index or target_slot < 0:
		_explicit_flash_frame = Engine.get_process_frames()
		flash_damage(intensity, duration)


func _on_character_health_changed(target_slot: int, current_hp: int, max_hp: int = -1) -> void:
	if target_slot == slot_index:
		var took_damage: bool = _last_hp >= 0 and current_hp < _last_hp
		_last_hp = current_hp
		if took_damage and _explicit_flash_frame != Engine.get_process_frames():
			flash_damage()
	var h_bar: ProgressBar = hp_bar if hp_bar else get_node_or_null("%HPBar") as ProgressBar
	if target_slot == slot_index and is_instance_valid(h_bar):
		if max_hp > 0:
			h_bar.max_value = max_hp
		var tween: Tween = create_tween()
		tween.tween_property(h_bar, "value", current_hp, 0.2)
	# Swap to the downed portrait when this member falls (and back if they are revived).
	if target_slot == slot_index and _character != null:
		var is_down: bool = current_hp <= 0
		if is_down != _shown_down:
			_shown_down = is_down
			_update_portrait_image(_character, current_hp)
		_refresh_status_indicators(_character, current_hp)


func _on_character_mana_changed(target_slot: int, current_mp: int, max_mp: int = -1) -> void:
	var m_bar: ProgressBar = mp_bar if mp_bar else get_node_or_null("%MPBar") as ProgressBar
	if target_slot == slot_index and is_instance_valid(m_bar):
		if max_mp > 0:
			m_bar.max_value = max_mp
		var tween: Tween = create_tween()
		tween.tween_property(m_bar, "value", current_mp, 0.2)


func _on_turn_meter_updated(combatant_id: String, percent: float) -> void:
	var a_bar: ProgressBar = atb_bar if atb_bar else get_node_or_null("%ATBBar") as ProgressBar
	if show_atb_bar and combatant_id == "party_slot_%d" % slot_index and is_instance_valid(a_bar):
		a_bar.value = percent * a_bar.max_value


func _on_character_status_changed(changed_char: Resource) -> void:
	if Engine.is_editor_hint() or _character == null:
		return
	if changed_char == null or changed_char == _character:
		_refresh_status_indicators(_character)


func _on_combat_ended_refresh(_victory: bool) -> void:
	if not Engine.is_editor_hint() and _character != null:
		_refresh_status_indicators(_character)


func _ensure_status_badge_row() -> HBoxContainer:
	if is_instance_valid(_status_badge_row):
		return _status_badge_row
	var frame_node: TextureRect = portrait_frame if portrait_frame else get_node_or_null("%PortraitFrame") as TextureRect
	if not is_instance_valid(frame_node):
		return null
	var existing: HBoxContainer = frame_node.get_node_or_null("StatusBadgeRow") as HBoxContainer
	if is_instance_valid(existing):
		_status_badge_row = existing
		return _status_badge_row

	var row := HBoxContainer.new()
	row.name = "StatusBadgeRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 1)
	row.anchor_left = 1.0
	row.anchor_top = 1.0
	row.anchor_right = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = -2.0
	row.offset_top = -17.0
	row.offset_right = -2.0
	row.offset_bottom = -2.0
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	frame_node.add_child(row)
	_status_badge_row = row
	return _status_badge_row


func _refresh_status_indicators(character: CatCharacter, hp_override: int = -1) -> void:
	if Engine.is_editor_hint():
		return
	var frame_node: TextureRect = portrait_frame if portrait_frame else get_node_or_null("%PortraitFrame") as TextureRect
	var h_bar: ProgressBar = hp_bar if hp_bar else get_node_or_null("%HPBar") as ProgressBar
	var row: HBoxContainer = _ensure_status_badge_row()
	if is_instance_valid(row):
		for child: Node in row.get_children():
			child.queue_free()

	if character == null:
		if is_instance_valid(frame_node):
			frame_node.self_modulate = Color.WHITE
		tooltip_text = ""
		return

	var hp_val: int = hp_override if hp_override >= 0 else (int(character.get("current_hp")) if "current_hp" in character else 1)
	var statuses: Array[String] = []
	if hp_val > 0 and "persistent_statuses" in character:
		for s_var: Variant in (character.get("persistent_statuses") as Array):
			var sid: String = str(s_var).strip_edges()
			if not sid.is_empty():
				statuses.append(sid)

	var is_poisoned: bool = false
	var status_names: PackedStringArray = []

	for eff_id: String in statuses:
		var low: String = eff_id.to_lower()
		if low.begins_with("eff_poison"):
			is_poisoned = true
		var data: StatusEffectData = StatusEffectDatabase.get_effect(eff_id)
		var tex: Texture2D = data.icon if is_instance_valid(data) and data.icon != null else null
		var s_name: String = data.name if is_instance_valid(data) and not data.name.is_empty() else eff_id
		status_names.append(s_name)
		if tex == null and low.begins_with("eff_poison") and ResourceLoader.exists("res://ui/icons/status/poison_1.png"):
			tex = load("res://ui/icons/status/poison_1.png") as Texture2D

		if tex != null and is_instance_valid(row) and row.get_child_count() < 2:
			var pill := PanelContainer.new()
			pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var pill_style := StyleBoxFlat.new()
			pill_style.bg_color = Color(0.06, 0.09, 0.12, 0.92)
			if low.begins_with("eff_poison"):
				pill_style.border_color = HP_COLOR_POISON
			elif low.begins_with("eff_hp_burn"):
				pill_style.border_color = Color(1.0, 0.42, 0.16, 1.0)
			else:
				pill_style.border_color = Color(0.36, 0.78, 1.0, 1.0)
			pill_style.set_border_width_all(1)
			pill_style.set_corner_radius_all(2)
			pill_style.set_content_margin_all(1.0)
			pill.add_theme_stylebox_override("panel", pill_style)

			var icon_rect := TextureRect.new()
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_rect.texture = tex
			icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.custom_minimum_size = Vector2(13.0, 13.0)
			pill.add_child(icon_rect)
			row.add_child(pill)

	if is_instance_valid(frame_node):
		frame_node.self_modulate = FRAME_TINT_POISON if is_poisoned else Color.WHITE

	if is_instance_valid(h_bar):
		if _hp_fill_normal == null:
			_hp_fill_normal = StyleBoxFlat.new()
			_hp_fill_normal.bg_color = HP_COLOR_NORMAL
		if _hp_fill_poison == null:
			_hp_fill_poison = StyleBoxFlat.new()
			_hp_fill_poison.bg_color = HP_COLOR_POISON
		h_bar.add_theme_stylebox_override("fill", _hp_fill_poison if is_poisoned else _hp_fill_normal)

	tooltip_text = "%s (%s)" % [character.name, ", ".join(status_names)] if not status_names.is_empty() else ""
