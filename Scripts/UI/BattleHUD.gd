# res://Scripts/UI/BattleHUD.gd
class_name BattleHUD
extends Control

const TARGET_MONO: FontFile = preload("res://resources/Fonts/PixeloidMono.ttf")

enum CombatState {
	IDLE,
	AWAITING_ACTION,
	SELECTING_TARGET,
}

const ACTION_ATTACK: StringName = &"ATTACK"

@onready var enemy_name_label: Label = %EnemyNameLabel as Label
@onready var enemy_hp_label: Label = %EnemyHPLabel as Label
@onready var turn_character_label: Label = %TurnCharacter as Label
@onready var turn_info_label: Label = %TurnInfo as Label
@onready var active_portrait: TextureRect = %ActivePortrait as TextureRect

@onready var left_chevrons: TextureRect = %LeftChevrons as TextureRect
@onready var right_chevrons: TextureRect = %RightChevrons as TextureRect
@onready var auto_button: TextureButton = %AutoButton as TextureButton

@onready var party_left: VBoxContainer = %PartyLeft as VBoxContainer
@onready var party_right: VBoxContainer = %PartyRight as VBoxContainer
@onready var action_bar: Control = %ActionBar as Control
@onready var slice_overlay: ColorRect = %SliceOverlay as ColorRect if has_node("%SliceOverlay") else null

@onready var action_bar_background: TextureRect = get_node_or_null(^"ActionBarBackground") as TextureRect

## Battle frame: a left and a right edge piece (every platform, so it fits any screen width),
## plus the mobile bottom bar.
const MOBILE_FRAME_LEFT: Texture2D = preload("res://ui/MOBILE/battlehud_left.svg")
const MOBILE_FRAME_RIGHT: Texture2D = preload("res://ui/MOBILE/battlehud_right.svg")
const MOBILE_ACTION_BAR_BG: Texture2D = preload("res://ui/MOBILE/battlehud_bottom.svg")
const FRAME_PIECE_DESIGN_SIZE: Vector2 = Vector2(71.93, 648.81) ## battlehud_left/right.svg viewBox
const ACTION_BAR_BG_DESIGN_SIZE: Vector2 = Vector2(1066, 54)
## Gap from the bottom of the screen to the bottom of the (scaled) action buttons.
const ACTION_BAR_BOTTOM_GAP: float = 15.0

var _frame_left: TextureRect = null
var _frame_right: TextureRect = null
var _desktop_action_bar_bg: Texture2D = null

const WATER_ENEMY_IDS: Array[String] = ["en_lake_tentacle", "en_lake_monster"]
const WATER_SLICE_SHADER: Shader = preload("res://Shaders/water_slice.gdshader")
const TURN_INFO_SCROLL_SPEED: float = 28.0 ## pixels per second when TurnInfo overflows

var _default_slice_material: ShaderMaterial = null
var _water_slice_material: ShaderMaterial = null
var _is_water_encounter: bool = false
var _slice_tween: Tween = null

var portrait_slots: Array[Node] = []
var _state: CombatState = CombatState.IDLE
var _active_slot_index: int = -1
var _selected_action: StringName = &""
var _pending_target_action: StringName = &""
var _is_auto_battle_on: bool = false
## Per-party-slot last action memory for AUTO repeat (slot_index -> Dictionary).
var _last_actions: Dictionary = {}
var _buttons_bound: bool = false
var current_turn_slot_index: int = -1

var _turn_info_scroll_label: Label = null
var _turn_info_tween: Tween = null
var _active_portrait_default: Texture2D = null

var _enemy_max_hps: Dictionary = {}
var _enemy_current_hps: Dictionary = {}
var _target_button_container: HBoxContainer = null

# ==============================================================================
# ENEMY INFO DROPDOWN PANEL STATE
# ==============================================================================
var _is_info_menu_open: bool = false
var _info_menu_panel: PanelContainer = null
var _info_enemy_vbox: VBoxContainer = null
var _info_enemy_rows: Dictionary = {} # e_id -> Dictionary of {name_label, hp_label, hp_bar, status_label}
var _current_enemy_resources: Array[Resource] = []


func _ready() -> void:
	hide()
	_initialize_portrait_slots()
	_setup_target_button_container()
	SignalBus.battle_submenu_changed.connect(_dim_actions)
	_setup_enemy_info_menu()
	_setup_turn_info_scroller()
	_connect_to_signal_bus()
	_bind_action_buttons()
	# Keyboard: arrows / Tab pick an action, Enter does it; target buttons the same, Esc = back.
	if is_instance_valid(action_bar):
		KeyboardModal.attach(action_bar)
		action_bar.set_meta(KeyboardModal.META_ALLOW_PARTY_KEYS, true)
	if is_instance_valid(_target_button_container):
		KeyboardModal.attach(_target_button_container, _cancel_target_selection)
		_target_button_container.set_meta(KeyboardModal.META_ALLOW_PARTY_KEYS, true)

	if is_instance_valid(active_portrait):
		_active_portrait_default = active_portrait.texture

	if is_instance_valid(auto_button):
		auto_button.toggled.connect(_on_auto_button_toggled)
	_setup_slice_overlay()
	_setup_responsive_layout()

	if is_instance_valid(SignalBus):
		if SignalBus.has_signal(&"screen_slice_requested") and not SignalBus.screen_slice_requested.is_connected(play_screen_slice):
			SignalBus.screen_slice_requested.connect(play_screen_slice)


# ==============================================================================
# RESPONSIVE LAYOUT (everything anchored - no "x px from the left")
# ==============================================================================
## Frame, action-bar background and action buttons are anchored and re-laid out whenever the
## screen size changes, the HUD is shown, or a button appears/disappears. The frame is always
## the left/right edge pieces (hugging the screen sides), so it fits any width or aspect ratio.
func _setup_responsive_layout() -> void:
	if is_instance_valid(action_bar_background):
		_desktop_action_bar_bg = action_bar_background.texture
	_frame_left = _make_frame_piece("FrameLeft", MOBILE_FRAME_LEFT)
	_frame_right = _make_frame_piece("FrameRight", MOBILE_FRAME_RIGHT)
	get_viewport().size_changed.connect(_apply_responsive_layout)
	visibility_changed.connect(func() -> void:
		if visible:
			_apply_responsive_layout())
	if is_instance_valid(action_bar):
		action_bar.minimum_size_changed.connect(_layout_action_bar)
	_apply_responsive_layout.call_deferred()


func _make_frame_piece(piece_name: String, tex: Texture2D) -> TextureRect:
	var t := TextureRect.new()
	t.name = piece_name
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	# Draw behind everything else.
	move_child(t, 0)
	return t


func _apply_responsive_layout() -> void:
	if not is_inside_tree():
		return
	var mobile: bool = MobileUI.is_wanted()
	var insets: Dictionary = MobileUI.safe_insets(self)
	_layout_frame(mobile, insets)
	_layout_action_bar_background(mobile)
	_layout_action_bar()


func _layout_frame(_mobile: bool, insets: Dictionary) -> void:
	if not is_instance_valid(_frame_left) or not is_instance_valid(_frame_right):
		return
	# Full height, width kept in proportion. Left piece hugs the left edge, right piece the right.
	var h: float = size.y if size.y > 0.0 else get_viewport_rect().size.y
	var w: float = h * FRAME_PIECE_DESIGN_SIZE.x / FRAME_PIECE_DESIGN_SIZE.y
	var left_in: float = float(insets["left"])
	var right_in: float = float(insets["right"])
	_frame_left.anchor_left = 0.0
	_frame_left.anchor_right = 0.0
	_frame_left.anchor_top = 0.0
	_frame_left.anchor_bottom = 1.0
	_frame_left.offset_left = left_in
	_frame_left.offset_right = left_in + w
	_frame_left.offset_top = 0.0
	_frame_left.offset_bottom = 0.0
	_frame_right.anchor_left = 1.0
	_frame_right.anchor_right = 1.0
	_frame_right.anchor_top = 0.0
	_frame_right.anchor_bottom = 1.0
	_frame_right.offset_left = -right_in - w
	_frame_right.offset_right = -right_in
	_frame_right.offset_top = 0.0
	_frame_right.offset_bottom = 0.0


func _layout_action_bar_background(mobile: bool) -> void:
	if not is_instance_valid(action_bar_background):
		return
	var tex: Texture2D = MOBILE_ACTION_BAR_BG if mobile else _desktop_action_bar_bg
	if tex != null:
		action_bar_background.texture = tex
	action_bar_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	action_bar_background.stretch_mode = TextureRect.STRETCH_SCALE
	# Bottom-centre, fixed design size.
	action_bar_background.anchor_left = 0.5
	action_bar_background.anchor_right = 0.5
	action_bar_background.anchor_top = 1.0
	action_bar_background.anchor_bottom = 1.0
	action_bar_background.offset_left = -ACTION_BAR_BG_DESIGN_SIZE.x * 0.5
	action_bar_background.offset_right = ACTION_BAR_BG_DESIGN_SIZE.x * 0.5
	action_bar_background.offset_top = -ACTION_BAR_BG_DESIGN_SIZE.y
	action_bar_background.offset_bottom = 0.0
	action_bar_background.grow_horizontal = Control.GROW_DIRECTION_BOTH
	action_bar_background.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Centres the ATTACK / DEFEND / SPELLS / ... row on the bottom edge. The row is scaled, so it is
## scaled around its bottom-centre and stays centred however many buttons are visible.
func _layout_action_bar() -> void:
	if not is_instance_valid(action_bar):
		return
	var bar_size: Vector2 = action_bar.get_combined_minimum_size()
	if bar_size.x <= 0.0:
		return
	action_bar.anchor_left = 0.5
	action_bar.anchor_right = 0.5
	action_bar.anchor_top = 1.0
	action_bar.anchor_bottom = 1.0
	action_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	action_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if action_bar is BoxContainer:
		(action_bar as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	action_bar.offset_left = -bar_size.x * 0.5
	action_bar.offset_right = bar_size.x * 0.5
	action_bar.offset_top = -bar_size.y - ACTION_BAR_BOTTOM_GAP
	action_bar.offset_bottom = -ACTION_BAR_BOTTOM_GAP
	action_bar.pivot_offset = Vector2(bar_size.x * 0.5, bar_size.y)


# ==============================================================================
# TOP HEADER CLICK & ENEMY INFO DROPDOWN PANEL
# ==============================================================================
func _setup_enemy_info_menu() -> void:
	var top_header: Control = get_node_or_null("TopHeader") as Control
	if is_instance_valid(top_header):
		top_header.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if not top_header.gui_input.is_connected(_on_top_header_gui_input):
			top_header.gui_input.connect(_on_top_header_gui_input)

	# Main Dropdown Panel Container (Maintained as PanelContainer to match variable type)
	_info_menu_panel = PanelContainer.new()
	_info_menu_panel.name = "EnemyInfoDropdownPanel"
	_info_menu_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_info_menu_panel)

	# Enable pointing hand cursor and click listener on the dropdown panel to slide up when clicked
	_info_menu_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not _info_menu_panel.gui_input.is_connected(_on_top_header_gui_input):
		_info_menu_panel.gui_input.connect(_on_top_header_gui_input)

	# Anchor directly to top-center of screen over topbar
	_info_menu_panel.layout_mode = 1
	_info_menu_panel.anchors_preset = Control.PRESET_CENTER_TOP
	_info_menu_panel.offset_left = -300.0
	_info_menu_panel.offset_top = 0.0
	_info_menu_panel.offset_right = 300.0
	_info_menu_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_info_menu_panel.z_index = 10

	# Outer VBox containing content panel + bottom accent image
	var outer_vbox := VBoxContainer.new()
	outer_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_vbox.add_theme_constant_override("separation", 0)
	_info_menu_panel.add_child(outer_vbox)

	# Dark cyber content panel for enemy list
	var content_panel := PanelContainer.new()
	content_panel.name = "ContentPanel"
	content_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Style dark cyber panel (side borders only, leaving bottom open for accent PNG)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.09, 0.12, 0.94)
	style.border_color = Color(0.08, 0.85, 0.92, 0.8)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 0
	style.border_width_bottom = 0
	content_panel.add_theme_stylebox_override("panel", style)
	outer_vbox.add_child(content_panel)

	# Margin for enemy entries
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 8)
	content_panel.add_child(margin)

	_info_enemy_vbox = VBoxContainer.new()
	_info_enemy_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_enemy_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(_info_enemy_vbox)

	# Bottom Accent Image (hud_infomenu_btm.png) - Placed below content_panel as the bottom border cap
	var btm_accent := TextureRect.new()
	btm_accent.name = "BottomAccent"
	btm_accent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btm_accent.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	btm_accent.stretch_mode = TextureRect.STRETCH_SCALE
	btm_accent.custom_minimum_size = Vector2(0, 24)

	var btm_tex: Texture2D = null
	if ResourceLoader.exists("res://ui/BATTLE/hud_infomenu_btm.png"):
		btm_tex = load("res://ui/BATTLE/hud_infomenu_btm.png") as Texture2D

	if is_instance_valid(btm_tex):
		btm_accent.texture = btm_tex

	outer_vbox.add_child(btm_accent)
	_info_menu_panel.hide()


func _on_top_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		toggle_info_menu()


func toggle_info_menu() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("menu-slide")

	_is_info_menu_open = !_is_info_menu_open

	if not is_instance_valid(_info_menu_panel):
		return

	if _is_info_menu_open:
		_rebuild_enemy_info_rows()
		_info_menu_panel.show()

		await get_tree().process_frame

		_info_menu_panel.custom_minimum_size.y = 0.0
		_info_menu_panel.size.y = 0.0

		var target_height: float = maxf(110.0, _info_menu_panel.get_combined_minimum_size().y)

		var tween: Tween = create_tween()
		tween.tween_property(_info_menu_panel, "position:y", 0.0, 0.25) \
			.from(-target_height) \
			.set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_OUT)
	else:
		var current_height: float = _info_menu_panel.size.y
		var tween: Tween = create_tween()
		tween.tween_property(_info_menu_panel, "position:y", -current_height, 0.20) \
			.set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_IN)
		tween.finished.connect(_info_menu_panel.hide, CONNECT_ONE_SHOT)


func _rebuild_enemy_info_rows() -> void:
	if not is_instance_valid(_info_enemy_vbox):
		return

	for child in _info_enemy_vbox.get_children():
		_info_enemy_vbox.remove_child(child)
		child.queue_free()

	_info_enemy_rows.clear()

	var mono_font: Font = TARGET_MONO

	for i in range(_current_enemy_resources.size()):
		var res: Resource = _current_enemy_resources[i]
		var e_id: String = "enemy_%d" % i

		var e_name: String = ".. ??? .."
		if is_instance_valid(res) and "enemy_name" in res and res.get("enemy_name") != null:
			e_name = str(res.get("enemy_name")).to_upper()

		if _current_enemy_resources.size() > 1:
			e_name = "%s %c" % [e_name, 65 + i]

		var cur_hp: int = _enemy_current_hps.get(e_id, 30)
		var max_hp: int = _enemy_max_hps.get(e_id, 30)

		# Enemy Card VBox
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 2)

		# Top Row: Name + HP
		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 8)
		card.add_child(top_row)

		# Enemy Name (Maintains standard font)
		var name_lbl := Label.new()
		name_lbl.text = e_name
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_lbl.add_theme_color_override("font_color", Color(0.12, 0.95, 0.98))
		top_row.add_child(name_lbl)

		# Styled Cyber Progress Bar (Green Fill & Centered)
		var hp_bar := ProgressBar.new()
		hp_bar.custom_minimum_size = Vector2(100, 12)
		hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hp_bar.max_value = max_hp
		hp_bar.value = cur_hp
		hp_bar.show_percentage = false

		# Track Background Style
		var bg_style := StyleBoxFlat.new()
		bg_style.bg_color = Color(0.08, 0.12, 0.15, 0.9)
		bg_style.border_color = Color(0.15, 0.35, 0.4, 0.8)
		bg_style.set_border_width_all(1)
		bg_style.set_corner_radius_all(2)
		hp_bar.add_theme_stylebox_override("background", bg_style)

		# Green Fill Style
		var fill_style := StyleBoxFlat.new()
		fill_style.bg_color = Color(0.12, 0.88, 0.42, 1.0)
		fill_style.set_corner_radius_all(2)
		hp_bar.add_theme_stylebox_override("fill", fill_style)

		top_row.add_child(hp_bar)

		# HP Label (Monospaced Font)
		var hp_lbl := Label.new()
		hp_lbl.text = " %d/%d" % [cur_hp, max_hp]
		hp_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hp_lbl.add_theme_color_override("font_color", Color.WHITE)
		hp_lbl.add_theme_font_size_override("font_size", 12)
		if is_instance_valid(mono_font):
			hp_lbl.add_theme_font_override("font", mono_font)
		top_row.add_child(hp_lbl)

		# Status & Buff Row (Monospaced Font)
		var status_row := HBoxContainer.new()
		card.add_child(status_row)

		var rank: Label = Label.new()
		rank.add_theme_font_size_override("font_size", 12)
		status_row.add_child(rank)

		var status_lbl := Label.new()
		status_lbl.text = "STATUS: [ NORMAL ]  |  BUFFS: [ NONE ]"
		status_lbl.add_theme_font_size_override("font_size", 11)
		status_lbl.add_theme_color_override("font_color", Color(0.65, 0.75, 0.82))
		if is_instance_valid(mono_font):
			status_lbl.add_theme_font_override("font", mono_font)
		status_row.add_child(status_lbl)

		_info_enemy_vbox.add_child(card)

		# Store row controls for live HP updates
		_info_enemy_rows[e_id] = {
			"hp_label": hp_lbl,
			"hp_bar": hp_bar,
			"status_label": status_lbl,
			"rank": rank,
		}

		# Divider between cards
		if i < _current_enemy_resources.size() - 1:
			var sep := HSeparator.new()
			sep.add_theme_constant_override("separation", 6)
			_info_enemy_vbox.add_child(sep)

	_refresh_enemy_rows()


func _refresh_enemy_rows() -> void:
	if not _is_info_menu_open:
		return
	for enemy: Combatant in CombatManager.combatants:
		if enemy.is_player or not _info_enemy_rows.has(enemy.id):
			continue
		var rank: Label = _info_enemy_rows[enemy.id]["rank"] as Label
		rank.text = "[FRONT]" if enemy.is_front_row else "[BACK]"
		rank.modulate = Color("ffcf69") if enemy.is_front_row else Color("76cfff")


# ==============================================================================
# TARGET SELECTION BUTTONS
# ==============================================================================
func _setup_target_button_container() -> void:
	_target_button_container = HBoxContainer.new()
	_target_button_container.name = "TargetButtonContainer"
	_target_button_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_target_button_container.add_theme_constant_override("separation", 12)
	_target_button_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_target_button_container)

	# Keep the target row above the inactive action bar.
	_target_button_container.anchor_left = 0.0
	_target_button_container.anchor_right = 1.0
	_target_button_container.anchor_top = 1.0
	_target_button_container.anchor_bottom = 1.0
	_target_button_container.offset_left = 16.0
	_target_button_container.offset_right = -16.0
	_target_button_container.offset_top = -202.0
	_target_button_container.offset_bottom = -110.0
	_target_button_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_target_button_container.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_target_button_container.hide()


func _bind_action_buttons() -> void:
	if _buttons_bound or not is_instance_valid(action_bar):
		return

	_buttons_bound = true
	var buttons: Array[Node] = action_bar.find_children("*", "BaseButton", true, false)

	for node: Node in buttons:
		var btn: BaseButton = node as BaseButton
		if is_instance_valid(auto_button) and btn == auto_button:
			continue

		var action_type: StringName = &"ATTACK"

		if "action_type" in btn:
			action_type = btn.get("action_type") as StringName
		else:
			var b_name: String = btn.name.to_upper()
			if "DEFEND" in b_name:
				action_type = &"DEFEND"
			elif "MAGIC" in b_name or "SPELL" in b_name or "SKILL" in b_name:
				action_type = &"SPELL"
			elif "ITEM" in b_name:
				action_type = &"ITEM"
			elif "RUN" in b_name or "FLEE" in b_name:
				action_type = &"RUN"

		btn.pressed.connect(_on_action_button_pressed.bind(action_type, btn.name))


func _connect_to_signal_bus() -> void:
	var sb: Node = SignalBus
	if not is_instance_valid(sb):
		return

	if not sb.combat_started.is_connected(on_combat_started):
		sb.combat_started.connect(on_combat_started)
	if not sb.combat_ended.is_connected(_on_combat_ended):
		sb.combat_ended.connect(_on_combat_ended)
	if not sb.combatant_turn_ready.is_connected(_on_combatant_turn_ready):
		sb.combatant_turn_ready.connect(_on_combatant_turn_ready)
	if not sb.enemy_health_changed.is_connected(_on_enemy_health_changed):
		sb.enemy_health_changed.connect(_on_enemy_health_changed)
	if not sb.chevron_flash_requested.is_connected(_on_chevron_flash):
		sb.chevron_flash_requested.connect(_on_chevron_flash)
	if not sb.player_action_selected.is_connected(_on_player_action_selected):
		sb.player_action_selected.connect(_on_player_action_selected)


func _on_player_action_selected(slot_index: int, action: StringName, target_index: int) -> void:
	_record_last_action(slot_index, action, target_index)
	_reset_state()
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("hud-button-press")


func _record_last_action(slot_index: int, action: StringName, target_index: int) -> void:
	if slot_index < 0:
		return
	match action:
		&"RUN", &"FLEE", &"FLEED":
			return
		&"DEFEND", &"GUARD":
			_last_actions[slot_index] = { "action": &"DEFEND", "target": -1 }
		&"SPELL", &"SKILL":
			var target_mgr: Node = get_tree().root.get_node_or_null("TargetSelectionManager")
			var ability: Resource = target_mgr.call("get_pending_ability") as Resource if is_instance_valid(target_mgr) and target_mgr.has_method("get_pending_ability") else null
			if is_instance_valid(ability):
				_last_actions[slot_index] = {
					"action": action,
					"target": target_index,
					"ability": ability,
				}
		&"ITEM":
			var target_mgr: Node = get_tree().root.get_node_or_null("TargetSelectionManager")
			var item: ItemData = target_mgr.call("get_pending_item") as ItemData if is_instance_valid(target_mgr) and target_mgr.has_method("get_pending_item") else null
			if is_instance_valid(item):
				_last_actions[slot_index] = {
					"action": &"ITEM",
					"target": target_index,
					"item_id": item.item_id,
					"item_name": item.item_name,
				}
		_:
			_last_actions[slot_index] = { "action": ACTION_ATTACK, "target": target_index }


func _execute_auto_action(slot_index: int) -> void:
	var alive_enemies: Array[int] = _get_alive_enemy_indices()
	var fallback_enemy: int = alive_enemies[0] if not alive_enemies.is_empty() else 0
	var last: Dictionary = _last_actions.get(slot_index, {}) as Dictionary
	if last.is_empty():
		SignalBus.player_action_selected.emit(slot_index, ACTION_ATTACK, fallback_enemy)
		return

	var action: StringName = last.get("action", ACTION_ATTACK) as StringName
	var saved_target: int = int(last.get("target", -1))

	match action:
		&"DEFEND", &"GUARD":
			SignalBus.player_action_selected.emit(slot_index, &"DEFEND", -1)
			return

		&"SPELL", &"SKILL":
			var ability: Resource = last.get("ability", null) as Resource
			if _can_repeat_ability(slot_index, action, ability):
				var target_mgr: Node = get_tree().root.get_node_or_null("TargetSelectionManager")
				if is_instance_valid(target_mgr) and target_mgr.has_method("set_pending_ability"):
					target_mgr.call("set_pending_ability", ability)
				var resolved_target: int = _resolve_auto_ability_target(slot_index, ability, saved_target, alive_enemies)
				SignalBus.player_action_selected.emit(slot_index, action, resolved_target)
				return

		&"ITEM":
			var item_id: String = str(last.get("item_id", ""))
			var item_name: String = str(last.get("item_name", ""))
			var found: Dictionary = _find_inventory_item_for_auto(item_id, item_name)
			if not found.is_empty():
				var inv_item: ItemData = found["item"] as ItemData
				var inv_slot_idx: int = int(found["index"])
				var target_mgr: Node = get_tree().root.get_node_or_null("TargetSelectionManager")
				if is_instance_valid(target_mgr) and target_mgr.has_method("set_pending_item"):
					target_mgr.call("set_pending_item", inv_item, inv_slot_idx, slot_index)
				var resolved_target: int = _resolve_auto_item_target(slot_index, inv_item, saved_target, alive_enemies)
				SignalBus.player_action_selected.emit(slot_index, &"ITEM", resolved_target)
				return

		_:
			var resolved_enemy: int = saved_target if alive_enemies.has(saved_target) else fallback_enemy
			SignalBus.player_action_selected.emit(slot_index, ACTION_ATTACK, resolved_enemy)
			return

	# Fallback when ability is out of MP/silenced or item stack is depleted
	SignalBus.player_action_selected.emit(slot_index, ACTION_ATTACK, fallback_enemy)


func _can_repeat_ability(slot_index: int, action: StringName, ability: Resource) -> bool:
	if not is_instance_valid(ability):
		return false
	var combatant: Combatant = _get_combatant_for_slot(slot_index)
	if not is_instance_valid(combatant):
		return false
	if action == &"SPELL" and combatant.has_effect_type(&"LOCK_MAGIC"):
		return false
	# A setup or conditional signature cannot safely be replayed against a stale target.
	if ability is SkillData and ability.skill_id.begins_with("sig_"):
		return false
	if ability is SpellData:
		return combatant.current_mp >= CombatManager.signatures.spell_cost(combatant, ability, [])
	var cost: int = int(ability.get("energy_cost")) if "energy_cost" in ability else 0
	return combatant.current_mp >= cost


func _resolve_auto_ability_target(slot_index: int, ability: Resource, saved_target: int, alive_enemies: Array[int]) -> int:
	var raw_type: Variant = ability.get("target_type") if "target_type" in ability else (ability.get("target") if "target" in ability else "")
	var type_str: String = str(raw_type).to_upper()
	if "ALL_" in type_str or type_str == "SELF":
		return slot_index if type_str == "SELF" else -1
	var target_mgr: Node = get_tree().root.get_node_or_null("TargetSelectionManager")
	var targets_ally: bool = false
	if is_instance_valid(target_mgr) and target_mgr.has_method("is_ally_targeting"):
		target_mgr.call("set_pending_ability", ability)
		targets_ally = bool(target_mgr.call("is_ally_targeting", raw_type))
	if targets_ally:
		var ally: Combatant = _get_combatant_for_slot(saved_target)
		if is_instance_valid(ally) and ally.current_hp > 0:
			return saved_target
		return slot_index
	return saved_target if alive_enemies.has(saved_target) else (alive_enemies[0] if not alive_enemies.is_empty() else 0)


func _find_inventory_item_for_auto(item_id: String, item_name: String) -> Dictionary:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if not is_instance_valid(gs) or not ("inventory" in gs) or gs.inventory == null:
		return {}
	var inv: Inventory = gs.inventory as Inventory
	if not is_instance_valid(inv):
		return {}
	var items: Array = inv.get_items()
	for i: int in range(items.size()):
		var it: ItemData = items[i] as ItemData
		if not is_instance_valid(it) or it.quantity <= 0:
			continue
		if (not item_id.is_empty() and it.item_id == item_id) or (not item_name.is_empty() and it.item_name == item_name):
			return { "item": it, "index": i }
	return {}


func _resolve_auto_item_target(slot_index: int, item: ItemData, saved_target: int, alive_enemies: Array[int]) -> int:
	match item.get_battle_target_type():
		ItemData.TargetType.NONE, ItemData.TargetType.ALL_PARTY, ItemData.TargetType.ALL_ENEMIES:
			return -1
		ItemData.TargetType.SINGLE_ENEMY:
			return saved_target if alive_enemies.has(saved_target) else (alive_enemies[0] if not alive_enemies.is_empty() else 0)
		_:
			var ally: Combatant = _get_combatant_for_slot(saved_target)
			if is_instance_valid(ally):
				return saved_target
			return slot_index


func _get_alive_enemy_indices() -> Array[int]:
	var alive_indices: Array[int] = []
	for i in range(_enemy_current_hps.size()):
		var e_id: String = "enemy_%d" % i
		if _enemy_current_hps.get(e_id, 0) > 0:
			alive_indices.append(i)
	return alive_indices


func _on_combatant_turn_ready(combatant_id: String, slot_index: int) -> void:
	current_turn_slot_index = slot_index

	if not combatant_id.begins_with("party_slot_"):
		return

	if _is_auto_battle_on:
		_execute_auto_action(slot_index)
		return

	_state = CombatState.AWAITING_ACTION
	_active_slot_index = slot_index

	for i: int in range(portrait_slots.size()):
		if is_instance_valid(portrait_slots[i]) and portrait_slots[i].has_method("set_active"):
			portrait_slots[i].set_active(i == slot_index)

	var cat_res: Resource = _get_party_slot_resource(slot_index)
	var cat_name: String = "???"
	if is_instance_valid(cat_res):
		if "name" in cat_res and cat_res.get("name") != null:
			cat_name = str(cat_res.get("name")).to_upper()
		elif "character_name" in cat_res and cat_res.get("character_name") != null:
			cat_name = str(cat_res.get("character_name")).to_upper()

	if is_instance_valid(turn_character_label):
		turn_character_label.text = cat_name
	_set_active_portrait(cat_res)
	_set_turn_info_text(_build_turn_info_line(cat_res, slot_index))
	if is_instance_valid(action_bar):
		action_bar.show()


func _on_action_button_pressed(action_type: StringName, _button_name: String) -> void:
	if _state != CombatState.AWAITING_ACTION:
		return
		
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("hud-button-press")

	match action_type:
		&"SPELL", &"SKILL":
			var gs: Node = get_tree().root.get_node_or_null("GameState")
			var cm: Node = get_tree().root.get_node_or_null("CombatManager")

			var active_cat: CatCharacter = null
			if is_instance_valid(gs) and "current_party" in gs and gs.current_party:
				var slots: Array = gs.current_party.get("slots") as Array
				if _active_slot_index >= 0 and _active_slot_index < slots.size():
					active_cat = slots[_active_slot_index] as CatCharacter

			var combatants_list: Array = []
			if is_instance_valid(cm) and "combatants" in cm:
				combatants_list = cm.get("combatants") as Array

			SignalBus.popup_requested.emit(&"BATTLE_ABILITIES", { "character": active_cat, "slot_index": _active_slot_index, "combatants": combatants_list })

		&"ITEM":
			var gs: Node = get_tree().root.get_node_or_null("GameState")
			var inv: Inventory = gs.get("inventory") as Inventory if is_instance_valid(gs) and "inventory" in gs else null
			var cm: Node = get_tree().root.get_node_or_null("CombatManager")
			var combatants_list: Array = []
			if is_instance_valid(cm) and "combatants" in cm:
				combatants_list = cm.get("combatants") as Array

			GameLogger.combat("BATTLE ITEM ACTION triggered for slot %d" % [_active_slot_index])
			SignalBus.popup_requested.emit(&"BATTLE_ITEMS", { "slot_index": _active_slot_index, "inventory": inv, "combatants": combatants_list })

		&"DEFEND", &"GUARD", &"RUN", &"FLEED":
			var current_slot: int = _active_slot_index
			_reset_state()
			SignalBus.player_action_selected.emit(current_slot, action_type, -1)

		_: # Physical Attack
			var alive_enemies: Array[int] = _get_alive_enemy_indices()
			if alive_enemies.size() <= 1:
				var target_idx: int = alive_enemies[0] if not alive_enemies.is_empty() else 0
				var current_slot: int = _active_slot_index
				_reset_state()
				SignalBus.player_action_selected.emit(current_slot, action_type, target_idx)
			else:
				_start_target_selection(action_type, alive_enemies)


func _start_target_selection(action_type: StringName, alive_indices: Array[int]) -> void:
	_state = CombatState.SELECTING_TARGET
	_pending_target_action = action_type

	_set_turn_info_text("SELECT TARGET")

	_clear_target_buttons()

	if is_instance_valid(_target_button_container):
		_dim_actions(true)
		for enemy_idx: int in alive_indices:
			var btn: BarButton = BarButton.new()
			btn.palette = BarButton.Palette.ARC
			btn.size_tier = BarButton.SizeTier.SMALL
			btn.shape = BarButton.Shape.STRETCH
			btn.icon_kind = BarButton.IconKind.NONE
			btn.pressed.connect(_on_target_selected.bind(enemy_idx))
			_target_button_container.add_child(btn)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_add_target_text(btn, enemy_idx)

		var back_btn: BarButton = BarButton.new()
		back_btn.palette = BarButton.Palette.ARC
		back_btn.size_tier = BarButton.SizeTier.SMALL
		back_btn.shape = BarButton.Shape.SQUARE
		back_btn.label_text = ""
		back_btn.icon_kind = BarButton.IconKind.BACK
		back_btn.pressed.connect(_cancel_target_selection)
		_target_button_container.add_child(back_btn)

		_target_button_container.show()


## Leaves target picking and returns to the action bar for the same party member.
## (BACK button, Esc or right-click.)
func _cancel_target_selection() -> void:
	if _state != CombatState.SELECTING_TARGET:
		return
	_clear_target_buttons()
	_pending_target_action = &""
	_state = CombatState.AWAITING_ACTION
	_set_turn_info_text(_build_turn_info_line(_get_party_slot_resource(_active_slot_index), _active_slot_index))
	if is_instance_valid(action_bar):
		action_bar.show()


func _unhandled_input(event: InputEvent) -> void:
	if _state != CombatState.SELECTING_TARGET:
		return
	var is_right_click: bool = event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT
	if event.is_action_pressed("ui_cancel") or is_right_click:
		_cancel_target_selection()
		get_viewport().set_input_as_handled()


func _dim_actions(dimmed: bool) -> void:
	for button: BaseButton in action_bar.find_children("*", "BaseButton", true, false):
		button.disabled = dimmed
		var shader: ShaderMaterial = button.material as ShaderMaterial
		if shader != null:
			shader.set_shader_parameter("inactive", dimmed)


func _add_target_text(btn: BarButton, index: int) -> void:
	var enemy: Combatant = CombatTargeting.find_by_id(CombatManager.combatants, "enemy_%d" % index)
	var prefix: Label = Label.new()
	prefix.text = "%c|" % (65 + index)
	prefix.add_theme_font_override("font", TARGET_MONO)
	var title: String = _enemy_name_at(index)
	var detail: String = ""
	if enemy != null:
		var row: String = "FRONT" if enemy.is_front_row else "BACK"
		detail = "%s  %d/%d HP" % [row, enemy.current_hp, enemy.max_hp]
		if enemy.is_charging:
			prefix.text = "⚠ " + prefix.text
	btn.tooltip_text = prefix.text + title + "\n" + detail
	var heading: HBoxContainer = HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_theme_constant_override("separation", 0)
	btn.add_child(heading)
	heading.anchor_right = 1.0
	heading.anchor_bottom = 0.5
	heading.offset_left = 10
	heading.offset_right = -10
	var name_label: Label = Label.new()
	name_label.text = title
	name_label.add_theme_font_override("font", ShardsMenuStyle.BODY_FONT)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for part: Label in [prefix, name_label]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		part.add_theme_color_override("font_color", Color("061925"))
		heading.add_child(part)
	btn.resized.connect(_fit_target_heading.bind(btn, prefix, name_label))
	_fit_target_heading(btn, prefix, name_label)

	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = detail
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_override("font", ShardsMenuStyle.BODY_FONT)
	label.add_theme_color_override("font_color", Color("003e40"))
	btn.add_child(label)
	label.anchor_right = 1.0
	label.anchor_top = 0.5
	label.anchor_bottom = 1.0
	label.offset_left = 10
	label.offset_right = -10
	label.resized.connect(_fit_target_line.bind(label, btn, 17))
	_fit_target_line(label, btn, 17)


func _fit_target_heading(btn: BarButton, prefix: Label, name_label: Label) -> void:
	var width: float = maxf(0.0, btn.size.x - 20.0)
	var px: int = _target_font_size(name_label.text, width, 21, prefix.text)
	prefix.add_theme_font_size_override("font_size", px)
	name_label.add_theme_font_size_override("font_size", px)
	var available: float = maxf(0.0, width - prefix.get_combined_minimum_size().x)
	var measured: float = ShardsMenuStyle.BODY_FONT.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	name_label.custom_minimum_size.x = minf(available, ceilf(measured))


func _fit_target_line(label: Label, btn: BarButton, preferred: int) -> void:
	label.add_theme_font_size_override("font_size", _target_font_size(label.text, btn.size.x - 20, preferred))


func _target_font_size(value: String, width: float, preferred: int, prefix: String = "") -> int:
	var px: int = preferred
	while px > 14:
		var measured: float = ShardsMenuStyle.BODY_FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if not prefix.is_empty():
			measured += TARGET_MONO.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if measured <= width:
			break
		px -= 1
	return px


func _enemy_name_at(enemy_idx: int) -> String:
	if enemy_idx < 0 or enemy_idx >= _current_enemy_resources.size():
		return "Enemy"
	var res: Resource = _current_enemy_resources[enemy_idx]
	if is_instance_valid(res) and "enemy_name" in res and res.get("enemy_name") != null:
		var enemy_name: String = str(res.get("enemy_name")).strip_edges()
		if not enemy_name.is_empty():
			return enemy_name
	return "Enemy"


func _on_target_selected(enemy_idx: int) -> void:
	var current_slot: int = _active_slot_index
	var action: StringName = _pending_target_action
	_reset_state()
	SignalBus.player_action_selected.emit(current_slot, action, enemy_idx)


func _clear_target_buttons() -> void:
	if is_instance_valid(action_bar):
		_dim_actions(false)
	if is_instance_valid(_target_button_container):
		for child in _target_button_container.get_children():
			if child is KeyboardModal:
				continue
			child.queue_free()
		_target_button_container.hide()


func _reset_state() -> void:
	for slot in portrait_slots:
		if is_instance_valid(slot) and slot.has_method("set_active"):
			slot.set_active(false)

	_state = CombatState.IDLE
	_active_slot_index = -1
	_selected_action = &""
	_pending_target_action = &""

	_clear_target_buttons()

	if is_instance_valid(action_bar):
		action_bar.hide()
	_set_turn_info_text("WAITING")


func _get_party_slot_resource(slot_index: int) -> Resource:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if not is_instance_valid(gs) or not ("current_party" in gs) or gs.current_party == null:
		return null
	var slots: Array = gs.current_party.get("slots") as Array
	if slot_index < 0 or slot_index >= slots.size():
		return null
	return slots[slot_index] as Resource


func _get_combatant_for_slot(slot_index: int) -> Combatant:
	var cm: Node = get_tree().root.get_node_or_null("CombatManager")
	if not is_instance_valid(cm) or not ("combatants" in cm):
		return null
	var list: Array = cm.get("combatants") as Array
	for entry: Variant in list:
		if entry is Combatant:
			var c: Combatant = entry as Combatant
			if c.is_player and c.slot_index == slot_index:
				return c
	return null


func _build_turn_info_line(cat_res: Resource, slot_index: int) -> String:
	var attack_type: String = CombatMath.effective_attack_type_for_character(cat_res)
	var parts: PackedStringArray = PackedStringArray(["ATK: %s" % attack_type])

	var combatant: Combatant = _get_combatant_for_slot(slot_index)
	if is_instance_valid(combatant):
		var negatives: Array[String] = combatant.get_negative_status_names()
		if not negatives.is_empty():
			parts.append("STAT: %s" % ", ".join(negatives))

	return "  |  ".join(parts)


func _set_active_portrait(character: Resource) -> void:
	if not is_instance_valid(active_portrait):
		return
	var tex: Texture2D = _resolve_character_portrait(character)
	active_portrait.texture = tex if is_instance_valid(tex) else _active_portrait_default
	active_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	active_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	active_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _resolve_character_portrait(character: Resource) -> Texture2D:
	if not is_instance_valid(character):
		return null
	if "portrait" in character and character.get("portrait") is Texture2D:
		return character.get("portrait") as Texture2D
	if "portrait_path" in character:
		var path: String = str(character.get("portrait_path"))
		if not path.is_empty() and ResourceLoader.exists(path):
			return load(path) as Texture2D
	if "breed" in character and is_instance_valid(character.get("breed")):
		var breed: Resource = character.get("breed") as Resource
		if is_instance_valid(breed) and "portrait_path" in breed:
			var breed_path: String = str(breed.get("portrait_path"))
			if not breed_path.is_empty() and ResourceLoader.exists(breed_path):
				return load(breed_path) as Texture2D
	return null


func _setup_turn_info_scroller() -> void:
	if not is_instance_valid(turn_info_label):
		return
	turn_info_label.clip_contents = true
	turn_info_label.text = ""
	turn_info_label.clip_text = false

	_turn_info_scroll_label = Label.new()
	_turn_info_scroll_label.name = "TurnInfoScroll"
	_turn_info_scroll_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_info_scroll_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_turn_info_scroll_label.add_theme_color_override("font_color", turn_info_label.get_theme_color("font_color"))
	var info_font: Font = turn_info_label.get_theme_font("font")
	if is_instance_valid(info_font):
		_turn_info_scroll_label.add_theme_font_override("font", info_font)
	_turn_info_scroll_label.add_theme_font_size_override("font_size", turn_info_label.get_theme_font_size("font_size"))
	turn_info_label.add_child(_turn_info_scroll_label)


func _set_turn_info_text(message: String) -> void:
	if not is_instance_valid(turn_info_label):
		return
	if not is_instance_valid(_turn_info_scroll_label):
		_setup_turn_info_scroller()
	if not is_instance_valid(_turn_info_scroll_label):
		turn_info_label.text = message
		return

	if is_instance_valid(_turn_info_tween):
		_turn_info_tween.kill()
		_turn_info_tween = null

	turn_info_label.text = ""
	_turn_info_scroll_label.text = message
	_turn_info_scroll_label.position = Vector2.ZERO
	_turn_info_scroll_label.size = Vector2.ZERO
	_turn_info_scroll_label.reset_size()

	# Defer scroll setup so label minimum size is measured after layout.
	call_deferred("_start_turn_info_marquee_if_needed")


func _start_turn_info_marquee_if_needed() -> void:
	if not is_instance_valid(turn_info_label) or not is_instance_valid(_turn_info_scroll_label):
		return

	var avail: float = turn_info_label.size.x
	var needed: float = _turn_info_scroll_label.get_minimum_size().x
	_turn_info_scroll_label.size = Vector2(needed, turn_info_label.size.y)
	_turn_info_scroll_label.position = Vector2.ZERO

	if needed <= avail + 1.0:
		return

	var distance: float = needed - avail + 12.0
	var duration: float = maxf(1.5, distance / TURN_INFO_SCROLL_SPEED)
	_turn_info_tween = create_tween()
	_turn_info_tween.set_loops()
	_turn_info_tween.tween_interval(0.7)
	_turn_info_tween.tween_property(_turn_info_scroll_label, "position:x", -distance, duration) \
		.set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)
	_turn_info_tween.tween_interval(0.9)
	_turn_info_tween.tween_property(_turn_info_scroll_label, "position:x", 0.0, 0.35)


func _on_auto_button_toggled(is_on: bool) -> void:
	_is_auto_battle_on = is_on
	if is_instance_valid(auto_button):
		auto_button.modulate = Color.GREEN if is_on else Color.WHITE
	if is_on and _active_slot_index >= 0 and (_state == CombatState.AWAITING_ACTION or _state == CombatState.SELECTING_TARGET):
		var slot_to_act: int = _active_slot_index
		if _state == CombatState.SELECTING_TARGET:
			_cancel_target_selection()
		_execute_auto_action(slot_to_act)


func _on_chevron_flash(is_player_hit: bool) -> void:
	var flash_color: Color = Color.RED if is_player_hit else Color.ORANGE
	var tween: Tween = create_tween().set_parallel(true)
	if is_instance_valid(left_chevrons):
		left_chevrons.modulate = flash_color
		tween.tween_property(left_chevrons, "modulate", Color.WHITE, 0.4)
	if is_instance_valid(right_chevrons):
		right_chevrons.modulate = flash_color
		tween.tween_property(right_chevrons, "modulate", Color.WHITE, 0.4)


func _initialize_portrait_slots() -> void:
	portrait_slots.clear()
	portrait_slots.resize(6)

	var all_portraits: Array[Node] = []
	if is_instance_valid(party_left):
		all_portraits.append_array(party_left.get_children())
	if is_instance_valid(party_right):
		all_portraits.append_array(party_right.get_children())

	for portrait: Node in all_portraits:
		if "slot_index" in portrait:
			var idx: int = portrait.get("slot_index")
			if idx >= 0 and idx < 6:
				portrait_slots[idx] = portrait


func _resolve_enemy_resources(payload: Variant) -> Array[Resource]:
	var result: Array[Resource] = []

	if payload is Array:
		for item in (payload as Array):
			if item is Resource:
				result.append(item as Resource)
			elif is_instance_valid(item) and "enemy_group" in item:
				var group_array: Variant = item.get("enemy_group")
				if group_array is Array:
					for sub_item in (group_array as Array):
						if sub_item is Resource:
							result.append(sub_item as Resource)

	elif is_instance_valid(payload):
		if "enemy_group" in payload:
			var group_val: Variant = payload.get("enemy_group")
			if group_val is Array and not (group_val as Array).is_empty():
				for item in (group_val as Array):
					if item is Resource:
						result.append(item as Resource)

		if result.is_empty() and "members" in payload:
			var members_val: Variant = payload.get("members")
			if members_val is Array and not (members_val as Array).is_empty():
				for item in (members_val as Array):
					if item is Resource:
						result.append(item as Resource)

		if result.is_empty() and payload is Resource:
			var target_res: Resource = payload as Resource
			var best_node: Node3D = _find_nearest_world_enemy(target_res)

			if is_instance_valid(best_node) and ("enemy_group" in best_node):
				var grp: Variant = best_node.get("enemy_group")
				if grp is Array and not (grp as Array).is_empty():
					for item in (grp as Array):
						if item is Resource:
							result.append(item as Resource)

			if result.is_empty():
				var count: int = 1
				if is_instance_valid(best_node) and "pack_size" in best_node:
					count = max(1, int(best_node.get("pack_size")))
				elif "pack_size" in payload:
					count = max(1, int(payload.get("pack_size")))
				for i in range(count):
					result.append(target_res.duplicate(true) if count > 1 else target_res)

	return result


func _find_nearest_world_enemy(target_res: Resource) -> Node3D:
	var overworld_enemies: Array[Node] = get_tree().get_nodes_in_group(&"world_enemies")
	if overworld_enemies.is_empty():
		overworld_enemies = get_tree().root.find_children("*", "WorldEnemy", true, false)

	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var player_pos: Vector3 = player.global_position if is_instance_valid(player) else Vector3.ZERO
	var player_cell: Vector2i = player.current_grid_pos if is_instance_valid(player) and ("current_grid_pos" in player) else Vector2i(-9999, -9999)

	var best_node: Node3D = null
	var min_dist: float = INF

	for node in overworld_enemies:
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var enemy_node: Node3D = node as Node3D
		if not enemy_node.visible and not ("_is_in_active_combat" in enemy_node and bool(enemy_node.get("_is_in_active_combat"))):
			continue

		var grp: Variant = enemy_node.get("enemy_group") if "enemy_group" in enemy_node else null
		var n_data: Variant = enemy_node.get("data") if "data" in enemy_node else null
		var n_edata: Variant = enemy_node.get("enemy_data") if "enemy_data" in enemy_node else null

		var matches: bool = n_data == target_res or n_edata == target_res
		if not matches and grp is Array:
			matches = (grp as Array).has(target_res)
		if not matches:
			continue

		var dist: float = enemy_node.global_position.distance_to(player_pos)
		if enemy_node.has_method("get_grid_pos") and player_cell != Vector2i(-9999, -9999):
			var n_cell: Vector2i = enemy_node.get_grid_pos()
			dist = float(absi(n_cell.x - player_cell.x) + absi(n_cell.y - player_cell.y))

		if dist < min_dist:
			min_dist = dist
			best_node = enemy_node

	return best_node


func on_combat_started(enemy_payload: Variant, player_party: Array, _enemy_facing: String) -> void:
	# Built once per battle (the HUD may already be shown by GameState's BATTLE mode).
	if not _current_enemy_resources.is_empty():
		show()
		return
	show()
	_reset_state()
	_bind_action_buttons()
	setup_party_display(player_party)

	# Reset dropdown menu state
	_is_info_menu_open = false
	if is_instance_valid(_info_menu_panel):
		_info_menu_panel.custom_minimum_size.y = 0.0
		_info_menu_panel.hide()

	_current_enemy_resources = _resolve_enemy_resources(enemy_payload)
	_is_water_encounter = _detect_water_encounter(_current_enemy_resources)
	_enemy_max_hps.clear()
	_enemy_current_hps.clear()

	var total_max_hp: int = 0

	for i in range(_current_enemy_resources.size()):
		var res: Resource = _current_enemy_resources[i]
		var e_id: String = "enemy_%d" % i
		var hp: int = 30

		# Encounter scaling lives on the combat copy, not the shared sheet.
		var fighter: Combatant = CombatTargeting.find_by_id(CombatManager.combatants, e_id)
		if fighter != null:
			hp = fighter.max_hp
		elif is_instance_valid(res) and "max_health" in res:
			hp = CombatMath.enemy_max_health_at_level(res)

		_enemy_max_hps[e_id] = hp
		_enemy_current_hps[e_id] = hp
		total_max_hp += hp

	update_enemy_header_display(_current_enemy_resources)

	GameLogger.combat("BATTLE HUD Built for %d enemy(s)" % _current_enemy_resources.size())

	if is_instance_valid(enemy_hp_label):
		enemy_hp_label.text = "%d / %d" % [total_max_hp, total_max_hp]


## Called by the HUD when CombatManager's watchdog finds this HUD hidden during a battle.
## Rebuilds it if it was never built for this fight, otherwise just shows it again.
func recover(enemy_payload: Variant, player_party: Array) -> void:
	if _current_enemy_resources.is_empty():
		hide()
		on_combat_started(enemy_payload, player_party, "")
	else:
		show()
	GameLogger.combat("BATTLE HUD recovered by the combat watchdog.")


## Top bar: names and HP of the enemies still standing ("CORRUPTODON (X2) 104/104" ->
## "CORRUPTODON 52/52" once one dies). Called on every enemy HP change.
func _refresh_top_header() -> void:
	var alive: Array[Resource] = []
	var hp_now: int = 0
	var hp_max: int = 0
	for i: int in range(_current_enemy_resources.size()):
		var e_id: String = "enemy_%d" % i
		var cur: int = int(_enemy_current_hps.get(e_id, 0))
		if cur <= 0:
			continue
		alive.append(_current_enemy_resources[i])
		hp_now += cur
		hp_max += int(_enemy_max_hps.get(e_id, cur))
	if alive.is_empty():
		if is_instance_valid(enemy_hp_label):
			enemy_hp_label.text = "0 / 0"
		return
	update_enemy_header_display(alive)
	if is_instance_valid(enemy_hp_label):
		enemy_hp_label.text = "%d / %d" % [hp_now, hp_max]


func update_enemy_header_display(enemy_pack: Array[Resource]) -> void:
	if not is_instance_valid(enemy_name_label) or enemy_pack.is_empty():
		return

	var name_counts: Dictionary = {}
	for res in enemy_pack:
		var e_name: String = "..?..."
		if is_instance_valid(res):
			if "enemy_name" in res and res.get("enemy_name") != null:
				e_name = str(res.get("enemy_name")).to_upper()

		name_counts[e_name] = name_counts.get(e_name, 0) + 1

	var display_text: String = ""
	if name_counts.size() == 1:
		var sole_name: String = name_counts.keys()[0] as String
		var count: int = name_counts[sole_name] as int
		if count > 1:
			display_text = "%s (X%d)" % [sole_name, count]
		else:
			display_text = sole_name
	else:
		var formatted_names: Array[String] = []
		for e_name in name_counts.keys():
			var count: int = name_counts[e_name] as int
			if count > 1:
				formatted_names.append("%s (X%d)" % [e_name, count])
			else:
				formatted_names.append(e_name as String)
		display_text = " & ".join(formatted_names)

	enemy_name_label.text = display_text


func _on_enemy_health_changed(enemy_id: String, current_hp: int, max_hp: int) -> void:
	_enemy_current_hps[enemy_id] = current_hp
	_enemy_max_hps[enemy_id] = max_hp

	var total_current: int = 0
	var total_max: int = 0

	for id in _enemy_max_hps:
		total_current += _enemy_current_hps.get(id, 0)
		total_max += _enemy_max_hps.get(id, 0)

	_refresh_top_header()

	# CombatManager advances the back row after broadcasting lethal damage.
	if current_hp <= 0 and _is_info_menu_open:
		_refresh_enemy_rows.call_deferred()

	# Synchronize live HP in open info card row
	if _info_enemy_rows.has(enemy_id):
		var row: Dictionary = _info_enemy_rows[enemy_id]
		var hp_bar: ProgressBar = row.get("hp_bar") as ProgressBar
		var hp_lbl: Label = row.get("hp_label") as Label

		if is_instance_valid(hp_bar):
			hp_bar.value = current_hp
		if is_instance_valid(hp_lbl):
			hp_lbl.text = " %d/%d" % [max(0, current_hp), max_hp]


func _on_combat_ended(_victory: bool) -> void:
	hide()
	_reset_state()
	_last_actions.clear()
	_is_auto_battle_on = false
	if is_instance_valid(auto_button):
		auto_button.set_pressed_no_signal(false)
		auto_button.modulate = Color.WHITE
	_current_enemy_resources.clear()
	_is_water_encounter = false
	_is_info_menu_open = false
	if is_instance_valid(_info_menu_panel):
		_info_menu_panel.hide()
	if is_instance_valid(_slice_tween):
		_slice_tween.kill()
		_slice_tween = null
	if is_instance_valid(slice_overlay) and is_instance_valid(_default_slice_material):
		slice_overlay.material = _default_slice_material
		_default_slice_material.set_shader_parameter("progress", 0.0)
	if is_instance_valid(_water_slice_material):
		_water_slice_material.set_shader_parameter("progress", 0.0)


func setup_party_display(party_members: Array) -> void:
	if portrait_slots.is_empty():
		_initialize_portrait_slots()

	for i: int in range(portrait_slots.size()):
		var slot_node: Node = portrait_slots[i]
		if not is_instance_valid(slot_node):
			continue

		if i < party_members.size() and is_instance_valid(party_members[i]):
			if slot_node.has_method("setup_slot"):
				slot_node.call("setup_slot", party_members[i])
		else:
			if slot_node.has_method("setup_slot"):
				slot_node.call("setup_slot", null)


func _setup_slice_overlay() -> void:
	if not is_instance_valid(slice_overlay):
		slice_overlay = ColorRect.new()
		slice_overlay.name = "SliceOverlay"
		add_child(slice_overlay)

	slice_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	slice_overlay.offset_left = 0.0
	slice_overlay.offset_top = 0.0
	slice_overlay.offset_right = 0.0
	slice_overlay.offset_bottom = 0.0
	slice_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slice_overlay.z_index = 128
	slice_overlay.color = Color.WHITE

	_default_slice_material = slice_overlay.material as ShaderMaterial
	_water_slice_material = ShaderMaterial.new()
	_water_slice_material.shader = WATER_SLICE_SHADER
	_water_slice_material.set_shader_parameter("progress", 0.0)
	_water_slice_material.set_shader_parameter("line_width", 0.12)


func _detect_water_encounter(enemy_pack: Array[Resource]) -> bool:
	for res: Resource in enemy_pack:
		if not is_instance_valid(res):
			continue
		var e_id: String = str(res.get("enemy_id")) if "enemy_id" in res else ""
		var e_name: String = str(res.get("enemy_name")).to_lower() if "enemy_name" in res else ""
		var e_path: String = str(res.get("model_path")).to_lower() if "model_path" in res else ""
		if WATER_ENEMY_IDS.has(e_id) or "tentacle" in e_name or "sea monster" in e_name or "tentacle" in e_path or "sea_monster" in e_path:
			return true
	return false


func play_screen_slice() -> void:
	if not is_instance_valid(slice_overlay):
		_setup_slice_overlay()
	if not is_instance_valid(slice_overlay):
		return

	var mat: ShaderMaterial = _default_slice_material
	if _is_water_encounter and is_instance_valid(_water_slice_material):
		mat = _water_slice_material

	if mat == null:
		return

	# Restart cleanly: an older slice tween would otherwise keep writing "progress"
	# and its finished callback would zero out the new slice mid-swipe.
	if is_instance_valid(_slice_tween):
		_slice_tween.kill()

	slice_overlay.visible = true
	slice_overlay.move_to_front()
	slice_overlay.material = mat
	mat.set_shader_parameter("progress", 0.0)

	var tween: Tween = create_tween()
	_slice_tween = tween
	tween.tween_method(
		func(value: float) -> void:
			if is_instance_valid(mat):
				mat.set_shader_parameter("progress", value),
		0.0,
		1.0,
		0.45
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	tween.finished.connect(func() -> void:
		if _slice_tween == tween:
			_slice_tween = null
		if is_instance_valid(mat):
			mat.set_shader_parameter("progress", 0.0)
	, CONNECT_ONE_SHOT)
