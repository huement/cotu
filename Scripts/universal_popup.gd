# res://Scripts/universal_popup.gd
extends CanvasLayer
class_name UniversalPopup

@onready var panel_container: PanelContainer = $PanelContainer as PanelContainer
@onready var background_dimmer: ColorRect = $BackgroundDimmer as ColorRect
@onready var title_label: Label = %TitleLabel as Label
@onready var content_area: VBoxContainer = %ContentArea as VBoxContainer
@onready var confirm_button: TextureButton = %ConfirmButton as TextureButton
@export var shake_interval: float = 0.35
@export var shake_trauma_amount: float = 0.45 # Increased from 0.12 to yield noticeable camera wobble (0.45^2 = ~0.20 power)

var active_action_type: StringName = &""
var active_data: Dictionary = { }

# Standalone Items Modal State & UI Pointers
var _selected_item: ItemData = null
var _selected_slot_index: int = -1
var _preview_title_label: Label = null
var _preview_desc_label: Label = null
var _preview_icon: TextureRect = null
var _items_use_btn: Button = null
var _items_drop_btn: Button = null

## Overworld popups (opened from the character sheet, HUD toolbar or the map) that a starting battle
## closes. Battle / cutscene popups (BATTLE_VICTORY, BATTLE_ITEMS, BOSS_DIALOG, LORE_POPUP, chests)
## are left alone.
const CLOSE_ON_BATTLE_TYPES: Array[StringName] = [
	&"ITEMS", &"ITEM_ACTIONS", &"ALL_SKILLS", &"ALL_SPELLS", &"SPELLBOOK",
	&"REST", &"SEARCH", &"LEAVE_DUNGEON", &"CONFIRMATION",
]

const TITLE_FONT: Font = preload("res://resources/Fonts/PixeloidSans-Bold.ttf")
## Side of the square boss avatar on a BOSS_DIALOG popup (half of it hangs outside the panel).
const BOSS_AVATAR_SIZE: float = 112.0

const BATTLE_VICTORY_SCENE: PackedScene = preload("res://Scenes/UI/BattleVictoryPopup.tscn")
@export var skills_spells_popup_scene: PackedScene = preload("res://Scenes/UI/SkillsSpellsPopup.tscn")

# Aura Shader & Shake Control
var _aura_rect: ColorRect = null
var _aura_material: ShaderMaterial = null
var _is_aura_active: bool = false
var _shake_timer: float = 0.0


func _ready() -> void:
	if title_label:
		title_label.add_theme_font_override("font", TITLE_FONT)
		title_label.add_theme_font_size_override("font_size", 18) # Optional size adjustment
		title_label.add_theme_color_override("font_color", Color(0.0, 1.0, 1.0, 1.0))

	if panel_container:
		panel_container.visible = false
		panel_container.visibility_changed.connect(func() -> void:
			if active_action_type == &"BATTLE_ITEMS":
				SignalBus.battle_submenu_changed.emit(panel_container.visible)
		)
	if background_dimmer:
		background_dimmer.visible = false

	if get_tree().root.has_node("SignalBus"):
		var bus: Node = get_tree().root.get_node("SignalBus")
		bus.popup_requested.connect(_on_popup_requested)
		bus.battle_victory_popup_requested.connect(_on_popup_requested.bind(&"BATTLE_VICTORY"))
		if bus.has_signal("combat_started"):
			bus.combat_started.connect(_on_combat_started)

	if confirm_button:
		confirm_button.pressed.connect(_on_confirm_pressed)

	# Keyboard: Tab / arrows / Enter inside every popup, Esc = cancel (see KeyboardModal).
	if panel_container:
		KeyboardModal.attach(panel_container, _on_cancel_pressed)


## Catches incoming event requests and builds custom menus on the fly
func _on_popup_requested(action_type: StringName, data: Dictionary = { }) -> void:
	GameLogger.ui(str("[DEBUG] UniversalPopup: Received request for action: ", action_type))

	# Dedicated ability popups handle these without clearing the current modal.
	if action_type in [&"ABILITY_INFO", &"BATTLE_ABILITIES"]:
		return

	# Intercept item selection when the Standalone ITEMS Modal is already open
	if action_type == &"ITEM_ACTIONS" and (active_action_type == &"ITEMS" or active_action_type == &"BATTLE_ITEMS"):
		_update_items_preview(data)
		return

	if action_type == &"REST":
		var gs: Node = get_tree().root.get_node_or_null("GameState")
		if is_instance_valid(gs) and gs.has_method(&"can_party_rest"):
			var rest_check: Dictionary = gs.call(&"can_party_rest", true) as Dictionary
			if not bool(rest_check.get("allowed", false)):
				if get_tree().root.has_node("SignalBus"):
					SignalBus.show_toast.emit(str(rest_check.get("reason", "You cannot rest here!")), true)
				return

	active_action_type = action_type
	active_data = data
	_clear_content_area()

	match action_type:
		&"BATTLE_VICTORY":
			title_label.text = "VICTORY ACHIEVED"
			_build_battle_victory_ui(data)
		&"SEARCH":
			title_label.text = "Scanning System Corridors"
			_build_search_ui()
		&"REST":
			title_label.text = "Rest"
			_build_rest_ui()
		&"ITEMS", &"BATTLE_ITEMS":
			title_label.text = "Useable Items"
			_build_items_inventory_ui()
		&"ITEM_ACTIONS":
			title_label.text = "Item Action Protocol"
			_build_item_actions_ui(data)
		&"ALL_SKILLS", &"ALL_SPELLS", &"SPELLBOOK":
			title_label.text = ""
			_build_skills_spells_popup_ui(action_type, data)
		&"CHEST_LOOT":
			title_label.text = "Container Contents"
			_build_chest_loot_ui(data)
		&"LOCKED_CHEST":
			title_label.text = "Locked Container"
			_build_locked_chest_ui(data)
		&"LORE_POPUP":
			var title_str: String = str(data.get("title", "Archive Log")).to_upper()
			title_label.text = title_str
			_build_lore_popup_ui(data)
		&"BOSS_DIALOG":
			title_label.text = ""
			_build_boss_dialog_ui(data)
		&"LEAVE_DUNGEON":
			_build_leave_dungeon_ui(data)
		&"CONFIRMATION":
			var title_str: String = str(data.get("title", ""))
			title_label.text = title_str.to_upper() if not title_str.is_empty() else "CONFIRM"
			_build_confirmation_ui(data)
		_:
			push_warning("UniversalPopup: Unknown action type requested: " + String(action_type))
			return

	if background_dimmer:
		background_dimmer.visible = true
	if panel_container:
		panel_container.visible = true
		GameLogger.ui("[DEBUG] UniversalPopup: Panel container visible.")
		_center_popup()


func _on_confirm_pressed() -> void:
	var payload: Dictionary = { }
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-confirm")
	if active_action_type == &"REST":
		var slider := content_area.get_node_or_null("RestSlider") as HSlider
		if slider:
			payload["hours"] = int(slider.value)
		var fire: CheckBox = content_area.get_node_or_null("UseCampfire") as CheckBox
		payload["nearby_fire"] = fire != null and fire.button_pressed and fire.disabled
		payload["use_campfire"] = fire != null and fire.button_pressed and not fire.disabled

	_emit_confirmation(active_action_type, payload)


func _clear_content_area() -> void:
	if confirm_button:
		confirm_button.visible = false
	if title_label:
		title_label.visible = true
	_apply_popup_margins(false)
	
	for child in content_area.get_children():
		content_area.remove_child(child)
		child.queue_free()


func display_popup(title_text: String, content_node: Control, options: Dictionary = { }) -> void:
	# 1. Hide TitleLabel when empty so VBoxContainer collapses the top 20px separation
	var title_lbl := %TitleLabel as Label
	if title_lbl:
		title_lbl.text = title_text
		title_lbl.visible = not title_text.is_empty()

	# 2. Hide ConfirmButton if the popup provides its own action/close buttons
	var show_confirm: bool = options.get("show_confirm", true)
	var confirm_btn := %ConfirmButton as TextureButton
	if confirm_btn:
		confirm_btn.visible = show_confirm

	# 3. Dynamically adjust outer margins for full-bleed UI popups
	var is_flush_ui: bool = options.get("flush_margins", false)
	var main_margin := $PanelContainer/MarginContainer as MarginContainer
	if main_margin:
		var top_margin: int = 0 if (is_flush_ui or title_text.is_empty()) else 15
		var side_margin: int = 0 if is_flush_ui else 15
		main_margin.add_theme_constant_override("margin_top", top_margin)
		main_margin.add_theme_constant_override("margin_left", side_margin)
		main_margin.add_theme_constant_override("margin_right", side_margin)
		main_margin.add_theme_constant_override("margin_bottom", side_margin)

	# Attach content_node to %ContentArea as normal
	# var content_area := %ContentArea as VBoxContainer
	if content_area and content_node:
		content_area.add_child(content_node)
		_center_popup()
		call_deferred("_center_popup")


func _emit_confirmation(action_type: StringName, extra_data: Dictionary) -> void:
	if get_tree().root.has_node("SignalBus"):
		var bus: Node = get_tree().root.get_node("SignalBus")
		bus.popup_confirmed.emit(action_type, extra_data)

	_close_modal()


## Safety net: an overworld popup left open when a battle starts would sit over the battle HUD.
func _on_combat_started(_enemy_data_or_group: Variant = null, _player_party: Array = [], _enemy_facing: String = "") -> void:
	if panel_container and panel_container.visible and active_action_type in CLOSE_ON_BATTLE_TYPES:
		GameLogger.ui("[UniversalPopup] Battle started - closing overworld popup %s." % active_action_type)
		_reset_items_preview()
		_close_modal()


func _close_modal() -> void:
	_stop_aura_effect()
	if background_dimmer:
		background_dimmer.visible = false
	if panel_container:
		panel_container.visible = false
	active_action_type = &""
	active_data.clear()


func _on_cancel_pressed() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-close")
	# Lore popups report closing however they were dismissed (see BossStatue)
	if active_action_type == &"LORE_POPUP":
		_emit_confirmation(&"LORE_POPUP", active_data.duplicate())
		return
	# A boss's dialog can't be skipped past its cutscene: Esc closes it the same way as its button
	if active_action_type == &"BOSS_DIALOG":
		_emit_confirmation(&"BOSS_DIALOG", active_data.duplicate())
		return
	_close_modal()


## USED with Both Chest and HypeChest
func _build_chest_loot_ui(data: Dictionary) -> void:
	var aura_preset: String = str(data.get("aura_type", "none"))
	if aura_preset != "none":
		_start_aura_effect(aura_preset)

	var chest_node: Node3D = data.get("chest", null) as Node3D
	var loot_items: Array[ItemData] = []
	if data.has("loot") and data["loot"] is Array:
		for item in (data["loot"] as Array):
			if item is ItemData:
				loot_items.append(item as ItemData)
	var gold: int = int(data.get("gold", 0))

	var loot_popup := LootPopup.new()
	content_area.add_child(loot_popup)
	loot_popup.setup_loot_display(chest_node, loot_items, gold)
	loot_popup.closed.connect(_close_modal)


func _build_locked_chest_ui(data: Dictionary) -> void:
	var chest: DungeonChest = data.get("chest", null) as DungeonChest
	if not is_instance_valid(chest):
		_close_modal()
		return

	var party_slots: Array = GameState.current_party.slots if is_instance_valid(GameState) and GameState.current_party != null else []
	var disarm_info: Dictionary = chest.compute_disarm_chance(party_slots)
	var chance: int = int(disarm_info.get("chance", 55))
	var actor_name: String = str(disarm_info.get("actor_name", "Party"))
	var trap_hint: String = "Suspicious mechanism detected — could be trapped." if chest.trap_type != "NONE" and not chest.trap_disarmed else "A simple lock secures the lid."

	var info_lbl := Label.new()
	info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.custom_minimum_size = Vector2(300, 0)
	info_lbl.text = "This chest is locked (Tier %d).\n%s\n\nBest candidate: %s (%d%% chance)" % [
		maxi(1, chest.lock_difficulty), trap_hint, actor_name, chance
	]
	content_area.add_child(info_lbl)

	_add_action_button("[ PICK LOCK & DISARM (%d%%) ]" % chance, func() -> void:
		_close_modal()
		chest.attempt_pick_and_disarm()
	)
	_add_action_button("[ FORCE OPEN ]", func() -> void:
		_close_modal()
		chest.force_open()
	)
	_add_action_button("[ LEAVE ]", func() -> void:
		_on_cancel_pressed()
	)
	call_deferred("_center_popup")


# When Player uses SearchButton to scan the area around them
func _build_search_ui() -> void:
	# Trigger search scan SFX (res://Audio/Player/search.mp3)
	if is_instance_valid(AudioManager):
		AudioManager.play_search_sound()

	var info_text := Label.new()
	info_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Search penalty: randomly deduct 1 Energy from a living party member with Energy > 0
	var spent_by_name: String = ""
	if is_instance_valid(GameState) and GameState.current_party != null:
		var eligible: Array[int] = []
		var slots: Array = GameState.current_party.slots
		for i: int in range(slots.size()):
			var cat: CatCharacter = slots[i] as CatCharacter
			if is_instance_valid(cat) and cat.current_hp > 0 and cat.current_energy > 0:
				eligible.append(i)
		if eligible.is_empty():
			info_text.text = "Your party is too exhausted to search!\n(No living party member has Energy remaining.)"
			content_area.add_child(info_text)
			var exhaust_close := _create_modal_button("CLOSE", Color(0.5, 0.5, 0.5, 1.0))
			exhaust_close.pressed.connect(_on_cancel_pressed)
			var exhaust_box := HBoxContainer.new()
			exhaust_box.alignment = BoxContainer.ALIGNMENT_CENTER
			exhaust_box.add_child(exhaust_close)
			content_area.add_child(exhaust_box)
			return
		var chosen_slot: int = eligible.pick_random()
		var chosen_cat: CatCharacter = slots[chosen_slot] as CatCharacter
		chosen_cat.current_energy = maxi(0, chosen_cat.current_energy - 1)
		spent_by_name = chosen_cat.name
		if is_instance_valid(SignalBus):
			SignalBus.character_mana_changed.emit(chosen_slot, chosen_cat.current_energy, chosen_cat.max_energy)

	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var nearby_details: Array[String] = []
	var revealed_secrets: Array[String] = []

	if is_instance_valid(player) and "current_grid_pos" in player:
		var p_cell: Vector2i = player.get("current_grid_pos")

		# Reveal any hidden SecretWall within 2 tiles
		for wall_node: Node in get_tree().get_nodes_in_group(&"secret_walls"):
			if not is_instance_valid(wall_node) or bool(wall_node.get("is_revealed")):
				continue
			if not wall_node.has_method("get_grid_pos") or not wall_node.has_method("reveal"):
				continue
			var w_cell: Vector2i = wall_node.call("get_grid_pos") as Vector2i
			var w_dist: int = absi(w_cell.x - p_cell.x) + absi(w_cell.y - p_cell.y)
			if w_dist <= 2:
				if bool(wall_node.call("reveal")):
					revealed_secrets.append("SECRET PASSAGE REVEALED! (%s)" % str(wall_node.get("reveal_message")))

		var interactables: Array[Node] = get_tree().get_nodes_in_group(&"dungeon_interactables")
		for obj in interactables:
			if is_instance_valid(obj) and obj.has_method("get_grid_pos"):
				if obj.is_in_group(&"secret_walls") and not bool(obj.get("is_revealed")):
					continue
				var o_cell: Vector2i = obj.call("get_grid_pos") as Vector2i
				var dist: int = absi(o_cell.x - p_cell.x) + absi(o_cell.y - p_cell.y)
				if dist <= 2:
					var obj_name: String = obj.name
					if "object_id" in obj and not str(obj.get("object_id")).is_empty():
						obj_name = str(obj.get("object_id")).capitalize()
					nearby_details.append("- %s detected (%d tiles away)" % [obj_name, dist])

	var cost_line: String = ("\n\n(-1 Energy spent by %s)" % spent_by_name) if not spent_by_name.is_empty() else ""
	if not revealed_secrets.is_empty():
		info_text.text = "\n".join(revealed_secrets) + ("\n\n" + "\n".join(nearby_details) if not nearby_details.is_empty() else "") + cost_line
	elif nearby_details.is_empty():
		info_text.text = "Searching corridors for hidden compartments...\nNo immediate micro-vibrations or anomalies detected." + cost_line
	else:
		info_text.text = "SCAN RESULTS:\n" + "\n".join(nearby_details) + "\n\nFace object and press '/' on keyboard or the 'SEARCH' HUD icon to interact." + cost_line

	content_area.add_child(info_text)

	var close_btn := _create_modal_button("CLOSE", Color(0.5, 0.5, 0.5, 1.0))
	close_btn.pressed.connect(_on_cancel_pressed)

	var btn_center := HBoxContainer.new()
	btn_center.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_center.add_child(close_btn)
	content_area.add_child(btn_center)


func _build_rest_ui() -> void:
	var info_text := Label.new()
	info_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_text.text = "How long will you sleep?"
	content_area.add_child(info_text)

	var slider := HSlider.new()
	slider.name = "RestSlider"
	slider.min_value = 1
	slider.max_value = 12
	slider.value = 4
	slider.step = 1
	slider.custom_minimum_size = Vector2(200, 24)

	var value_label := Label.new()
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.text = "4 Hours"

	slider.value_changed.connect(
		func(val: float) -> void:
			value_label.text = str(int(val)) + (" Hour" if val == 1 else " Hours"),
	)

	content_area.add_child(slider)
	content_area.add_child(value_label)

	var btn_hbox := HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 16)

	var rest_btn := _create_modal_button("REST", Color(0.0, 0.9, 0.8, 1.0))
	# Keyboard: focus starts on the slider (left/right = hours), Enter rests.
	KeyboardModal.set_default(rest_btn)
	KeyboardModal.set_default(slider)
	rest_btn.pressed.connect(_on_confirm_pressed)

	var fire: CheckBox = CheckBox.new()
	fire.name = "UseCampfire"
	fire.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content_area.add_child(fire)
	var craft: Button = _create_modal_button("CREATE CAMPFIRE", Color.GOLD)
	craft.name = "CraftCampfire"
	content_area.add_child(craft)
	var warning: Label = Label.new()
	warning.name = "RestWarning"
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.add_theme_font_size_override("font_size", 14)
	var refresh: Callable = func() -> void:
		var check: Dictionary = GameState.can_party_rest()
		var nearby: bool = bool(check.near_campfire)
		var count: int = GameState.camp_kit_count()
		var crafter: CatCharacter = GameState.camp_crafter()
		fire.text = "Campfire nearby" if nearby else "Use a campfire (%d)" % count
		fire.disabled = nearby or count == 0
		if fire.disabled:
			fire.set_pressed_no_signal(nearby)
		craft.visible = not nearby and count == 0 and crafter != null
		if craft.visible:
			var cost: int = GameState.CAMP_SKILL.energy_cost
			craft.text = "CREATE CAMPFIRE  ·  %s  ·  %d Energy" % [crafter.name, cost]
			craft.disabled = crafter.current_energy < cost
		var protected_rest: bool = nearby or fire.button_pressed
		rest_btn.disabled = not bool(check.allowed) and not protected_rest
		warning.modulate = Color.AQUAMARINE if protected_rest else Color.SANDY_BROWN
		if rest_btn.disabled:
			warning.text = str(check.reason)
		elif protected_rest:
			warning.text = "Safe from ambush." if nearby else "Safe from ambush. Uses 1 kit on rest."
		else:
			warning.text = "Without a fire, you may be ambushed."
	fire.toggled.connect(func(_on: bool) -> void: refresh.call())
	craft.pressed.connect(func() -> void:
		if GameState.craft_camp_kit():
			fire.set_pressed_no_signal(true)
			refresh.call()
			_center_popup()
	)
	refresh.call()

	var cancel_btn := _create_modal_button("CANCEL", Color(0.5, 0.5, 0.5, 1.0))
	cancel_btn.pressed.connect(_on_cancel_pressed)

	btn_hbox.add_child(rest_btn)
	btn_hbox.add_child(cancel_btn)
	content_area.add_child(btn_hbox)
	content_area.add_child(warning)

	call_deferred("_center_popup")


func _build_items_inventory_ui() -> void:
	var popup_instance := ItemsInventoryPopup.new()
	content_area.add_child(popup_instance)
	popup_instance.setup(active_action_type, active_data)
	
	popup_instance.close_requested.connect(_on_cancel_pressed)
	popup_instance.target_selection_requested.connect(
		func(item_to_use: ItemData, inv_slot_idx: int, acting_slot_idx: int) -> void:
			match item_to_use.get_battle_target_type() if acting_slot_idx >= 0 else item_to_use.target_type:
				ItemData.TargetType.NONE, ItemData.TargetType.ALL_PARTY, ItemData.TargetType.ALL_ENEMIES:
					_execute_item_use_direct(item_to_use, inv_slot_idx, acting_slot_idx, -1)
					_close_modal()
				ItemData.TargetType.SINGLE_PARTY_MEMBER, ItemData.TargetType.SINGLE_ENEMY:
					_build_item_target_selection_ui(item_to_use, inv_slot_idx, acting_slot_idx)
	)

	call_deferred("_center_popup")


func _build_item_target_selection_ui(item: ItemData, inv_slot_idx: int, acting_slot_idx: int) -> void:
	_clear_content_area()

	var header_lbl := Label.new()
	header_lbl.text = "Select Target For %s" % item.item_name
	header_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_lbl.add_theme_font_override("font", TITLE_FONT)
	header_lbl.add_theme_color_override("font_color", Color(0.0, 1.0, 0.8, 1.0))
	header_lbl.add_theme_font_size_override("font_size", 16)
	content_area.add_child(header_lbl)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 180)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)

	content_area.add_child(scroll)

	var is_in_battle: bool = (acting_slot_idx >= 0)

	if is_in_battle:
		var combatants: Array = active_data.get("combatants", [])
		var battle_target: ItemData.TargetType = item.get_battle_target_type()
		var is_ally_target: bool = (battle_target == ItemData.TargetType.SINGLE_PARTY_MEMBER or battle_target == ItemData.TargetType.ALL_PARTY)

		var valid_targets: Array = []
		for c in combatants:
			var is_player: bool = c.get("is_player") if "is_player" in c else false
			var hp: int = c.get("current_hp") if "current_hp" in c else 0
			if is_ally_target and is_player and hp > 0:
				valid_targets.append(c)
			elif not is_ally_target and not is_player and hp > 0:
				valid_targets.append(c)

		if valid_targets.is_empty():
			valid_targets = combatants

		for c in valid_targets:
			var c_name: String = str(c.get("name")).to_upper() if "name" in c else "TARGET"
			var c_hp: int = int(c.get("current_hp")) if "current_hp" in c else 0
			var c_max_hp: int = int(c.get("max_hp")) if "max_hp" in c else 1
			var c_slot: int = int(c.get("slot_index")) if "slot_index" in c else 0
			var c_ref: Resource = c.get("ref") as Resource if "ref" in c else null

			var btn := _create_target_card_button(c_name, c_hp, c_max_hp, c_ref)
			btn.pressed.connect(
				func() -> void:
					_execute_item_use_direct(item, inv_slot_idx, acting_slot_idx, c_slot)
					_close_modal(),
			)
			grid.add_child(btn)
	else:
		var gs: Node = get_tree().root.get_node_or_null("GameState")
		if is_instance_valid(gs) and "current_party" in gs and gs.current_party:
			var party_slots: Array = gs.current_party.get("slots") as Array
			for idx in range(party_slots.size()):
				var cat: Resource = party_slots[idx] as Resource
				if is_instance_valid(cat):
					var c_name: String = (
						str(cat.get("character_name")).to_upper()
						if "character_name" in cat and not str(cat.get("character_name")).is_empty()
						else (str(cat.get("name")).to_upper() if "name" in cat else "PARTY MEMBER")
					)
					var c_hp: int = int(cat.get("current_hp")) if "current_hp" in cat else 0
					var c_max_hp: int = int(cat.get("max_hp")) if "max_hp" in cat else 1

					var btn := _create_target_card_button(c_name, c_hp, c_max_hp, cat)
					var target_idx: int = idx
					btn.pressed.connect(
						func() -> void:
							_execute_item_use_direct(item, inv_slot_idx, -1, target_idx)
							_close_modal(),
					)
					grid.add_child(btn)

	var cancel_btn := _create_modal_button("CANCEL", Color(0.5, 0.5, 0.5, 1.0))
	cancel_btn.pressed.connect(_on_cancel_pressed)

	var btn_hbox := HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_child(cancel_btn)
	content_area.add_child(btn_hbox)


func _create_target_card_button(c_name: String, c_hp: int, c_max_hp: int, portrait_res: Resource) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(170, 52)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	btn.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	margin.add_child(hbox)

	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(40, 40)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

	if is_instance_valid(portrait_res):
		if "portrait" in portrait_res and portrait_res.get("portrait") is Texture2D:
			icon_rect.texture = portrait_res.get("portrait")
		elif "portrait_texture" in portrait_res and portrait_res.get("portrait_texture") is Texture2D:
			icon_rect.texture = portrait_res.get("portrait_texture")
		elif "portrait_path" in portrait_res and ResourceLoader.exists(str(portrait_res.get("portrait_path"))):
			icon_rect.texture = load(str(portrait_res.get("portrait_path"))) as Texture2D

	hbox.add_child(icon_rect)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER

	var title_lbl := Label.new()
	title_lbl.text = c_name
	title_lbl.add_theme_color_override("font_color", Color(0.0, 1.0, 0.8, 1.0))
	title_lbl.add_theme_font_size_override("font_size", 11)
	vbox.add_child(title_lbl)

	var hp_lbl := Label.new()
	hp_lbl.text = "HP: %d / %d" % [c_hp, c_max_hp]
	hp_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3, 1.0))
	hp_lbl.add_theme_font_size_override("font_size", 10)
	vbox.add_child(hp_lbl)

	hbox.add_child(vbox)

	var style_normal := StyleBoxFlat.new()
	style_normal.bg_color = Color(0.06, 0.1, 0.14, 0.9)
	style_normal.border_width_left = 1
	style_normal.border_width_top = 1
	style_normal.border_width_right = 1
	style_normal.border_width_bottom = 1
	style_normal.border_color = Color(0.0, 0.8, 0.7, 0.4)

	var style_hover := style_normal.duplicate() as StyleBoxFlat
	style_hover.bg_color = Color(0.12, 0.25, 0.3, 0.9)
	style_hover.border_color = Color(0.0, 1.0, 0.8, 0.9)

	btn.add_theme_stylebox_override("normal", style_normal)
	btn.add_theme_stylebox_override("hover", style_hover)

	return btn


func _execute_item_use_direct(item: ItemData, inv_slot_idx: int, acting_slot_idx: int, target_slot_idx: int) -> void:
	if acting_slot_idx >= 0:
		GameLogger.combat("UniversalPopup: Direct Item Use in Battle (Acting Slot %d, Item: %s, Target: %d)" % [acting_slot_idx, item.item_name, target_slot_idx])
		var target_mgr: Node = get_tree().root.get_node_or_null("TargetSelectionManager")
		if is_instance_valid(target_mgr) and target_mgr.has_method("start_item_target_selection"):
			target_mgr.call("start_item_target_selection", item, inv_slot_idx, acting_slot_idx)

		if get_tree().root.has_node("SignalBus"):
			SignalBus.player_action_selected.emit(acting_slot_idx, &"ITEM", max(0, target_slot_idx))
		# The target was picked on this popup's cards - don't leave the manager waiting for a portrait click.
		if is_instance_valid(target_mgr) and target_mgr.has_method("finish_selection"):
			target_mgr.call("finish_selection")
	else:
		var gs: Node = get_tree().root.get_node_or_null("GameState")
		if is_instance_valid(gs) and "inventory" in gs and gs.inventory != null \
				and (item.item_id == "item_camp_kit" or item.effects == "SpawnCampfire"):
			_use_campfire_kit_item(gs, inv_slot_idx, item)
			return
		if item.is_torch():
			GameState.select_torch(item.item_id)
			GameState.set_torch_lit(true)
			SignalBus.show_toast.emit("%s lit." % item.item_name, false)
			return
		# Group items (e.g. Group Heal Potion): ONE item applied to the whole party.
		if item.target_type == ItemData.TargetType.ALL_PARTY and is_instance_valid(gs) \
				and "inventory" in gs and gs.inventory != null and "current_party" in gs and gs.current_party:
			var party_slots: Array = gs.current_party.get("slots") as Array
			if is_instance_valid(AudioManager):
				AudioManager.play_ui_sound("button-confirm")
			var group_ok: bool = gs.inventory.use_item_on_targets(inv_slot_idx, party_slots)
			GameLogger.info("UniversalPopup: Field group item use result = %s" % str(group_ok))
			if group_ok and get_tree().root.has_node("SignalBus"):
				for idx: int in range(party_slots.size()):
					var cat: Resource = party_slots[idx] as Resource
					if not is_instance_valid(cat):
						continue
					if cat.get("current_hp") != null:
						SignalBus.character_health_changed.emit(idx, cat.get("current_hp"))
					if cat.get("current_energy") != null:
						SignalBus.character_mana_changed.emit(idx, cat.get("current_energy"), cat.get("max_energy") if cat.get("max_energy") != null else 0)
			return
		if is_instance_valid(gs) and "inventory" in gs and gs.inventory != null:
			var target_cat: Resource = null
			var resolved_target_idx: int = target_slot_idx

			if resolved_target_idx < 0:
				resolved_target_idx = gs.get("active_cat_index") if "active_cat_index" in gs else 0

			if "current_party" in gs and gs.current_party:
				var slots: Array = gs.current_party.get("slots") as Array
				if resolved_target_idx >= 0 and resolved_target_idx < slots.size():
					target_cat = slots[resolved_target_idx] as Resource

			if not is_instance_valid(target_cat) and gs.has_method("get_active_cat"):
				target_cat = gs.get_active_cat()

			if is_instance_valid(target_cat):
				if is_instance_valid(AudioManager):
					AudioManager.play_ui_sound("button-confirm")
				var success: bool = gs.inventory.use_item(inv_slot_idx, target_cat)
				GameLogger.info("UniversalPopup: Direct Field Item Use result = %s" % [str(success)])
				if success and get_tree().root.has_node("SignalBus"):
					if target_cat.get("current_hp") != null:
						SignalBus.character_health_changed.emit(resolved_target_idx, target_cat.get("current_hp"))
					if target_cat.get("current_energy") != null:
						SignalBus.character_mana_changed.emit(resolved_target_idx, target_cat.get("current_energy"), target_cat.get("max_energy") if target_cat.get("max_energy") != null else 0)


func _use_campfire_kit_item(gs: Node, inv_slot_idx: int, item: ItemData) -> void:
	var tree: SceneTree = get_tree()
	var sb: Node = tree.root.get_node_or_null("SignalBus")
	var player: Node3D = tree.get_first_node_in_group(&"player") as Node3D
	if not is_instance_valid(player):
		if sb and sb.has_signal("show_toast"):
			sb.show_toast.emit("Cannot pitch a campfire here.", true)
		return

	var map_mgr: Node = tree.root.find_child("MapManager", true, false)
	var forward: Vector3 = -player.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var right: Vector3 = Vector3(-forward.z, 0.0, forward.x)
	var candidate_dirs: Array[Vector3] = [forward, right, -right, -forward]

	var chosen_pos: Vector3 = Vector3.ZERO
	var found_spot: bool = false
	for dir: Vector3 in candidate_dirs:
		var raw_pos: Vector3 = player.global_position + dir * 2.0
		var test_pos: Vector3 = raw_pos
		if is_instance_valid(map_mgr) and map_mgr.has_method(&"world_to_grid"):
			var cell: Vector3i = map_mgr.call(&"world_to_grid", raw_pos) as Vector3i
			if map_mgr.has_method(&"is_tile_blocked") and bool(map_mgr.call(&"is_tile_blocked", cell)):
				continue
			if map_mgr.has_method(&"nav_cell_to_world"):
				test_pos = map_mgr.call(&"nav_cell_to_world", cell) as Vector3
		test_pos.y = player.global_position.y
		var too_close_camp: bool = false
		for camp: Node in tree.get_nodes_in_group(&"campfires"):
			if camp is Node3D and is_instance_valid(camp):
				if (camp as Node3D).global_position.distance_to(test_pos) < 1.8:
					too_close_camp = true
					break
		if too_close_camp:
			continue
		chosen_pos = test_pos
		found_spot = true
		break

	if not found_spot:
		if sb and sb.has_signal("show_toast"):
			sb.show_toast.emit("No open space nearby to set up %s!" % item.item_name, true)
		return

	var campfire_scene: PackedScene = load("res://Scenes/Objects/Campfire.tscn") as PackedScene
	if campfire_scene == null:
		GameLogger.error("UniversalPopup: Failed to load res://Scenes/Objects/Campfire.tscn")
		return

	var campfire := campfire_scene.instantiate() as Node3D
	campfire.set("is_player_placed", true)
	campfire.set("provides_safe_rest_zone", true)

	var parent_node: Node = null
	if is_instance_valid(map_mgr):
		parent_node = map_mgr.get("active_map_instance") as Node
	if not is_instance_valid(parent_node):
		parent_node = player.get_parent()
	parent_node.add_child(campfire)
	campfire.global_position = chosen_pos

	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-confirm")
	if gs.inventory.has_method(&"consume_one"):
		gs.inventory.consume_one(inv_slot_idx)

	if background_dimmer:
		background_dimmer.visible = false
	if panel_container:
		panel_container.visible = false
	active_action_type = &""
	_reset_items_preview()

	if sb and sb.has_signal("show_toast"):
		sb.show_toast.emit("Campfire lit! Safe to rest nearby (lasts 2 min or one rest).", false)


func _update_items_preview(data: Dictionary) -> void:
	var item: ItemData = data.get("item", null) as ItemData
	var slot_idx: int = data.get("index", -1)

	for child in content_area.get_children():
		if child is ItemsInventoryPopup:
			(child as ItemsInventoryPopup).update_preview(item, slot_idx)


func _reset_items_preview() -> void:
	_selected_item = null
	_selected_slot_index = -1
	if _preview_title_label:
		_preview_title_label.text = "SELECT AN ITEM"
	if _preview_desc_label:
		_preview_desc_label.text = "Click any item in the grid below to inspect its details or use it."
	if _preview_icon:
		_preview_icon.texture = null
	if _items_use_btn:
		_items_use_btn.disabled = true
	if _items_drop_btn:
		_items_drop_btn.disabled = true


## Renders the styled popup scene inside the universal popup modal
func _build_skills_spells_popup_ui(action_type: StringName, data: Dictionary) -> void:
	var cat: CatCharacter = data.get("character", null) as CatCharacter
	GameLogger.ui(str("UniversalPopup: Building Skills/Spells Popup for character: ", cat.name if is_instance_valid(cat) else "null", " with action_type: ", action_type))

	# 1. Determine initial tab mode
	var initial_mode: SkillsSpellsPopup.Mode = SkillsSpellsPopup.Mode.SPELLS
	if data.has("mode"):
		initial_mode = data["mode"] as SkillsSpellsPopup.Mode
	elif action_type == &"ALL_SKILLS":
		initial_mode = SkillsSpellsPopup.Mode.SKILLS
	else:
		initial_mode = SkillsSpellsPopup.Mode.SPELLS

	# 2. Hide default confirm button and title label to collapse VBoxContainer gaps
	if confirm_button:
		confirm_button.visible = false

	var title_lbl := %TitleLabel as Label
	if title_lbl:
		title_lbl.text = ""
		title_lbl.visible = false

	# 3. Apply flush margins directly to the parent containers
	_apply_popup_margins(true)

	if not skills_spells_popup_scene:
		return

	var popup_node: Control = skills_spells_popup_scene.instantiate() as Control
	content_area.add_child(popup_node)

	if popup_node is SkillsSpellsPopup:
		var popup_instance := popup_node as SkillsSpellsPopup
		if is_instance_valid(cat):
			popup_instance.display_character_abilities(cat, initial_mode)

		popup_instance.closed.connect(_close_modal)


func _center_popup() -> void:
	if not is_instance_valid(panel_container):
		return

	panel_container.reset_size()

	# Set center anchor point
	panel_container.anchor_left = 0.5
	panel_container.anchor_top = 0.5
	panel_container.anchor_right = 0.5
	panel_container.anchor_bottom = 0.5

	# Grow symmetrically from the anchor point
	panel_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel_container.grow_vertical = Control.GROW_DIRECTION_BOTH

	# Zero out stale offsets so GROW_DIRECTION_BOTH handles centering
	panel_container.offset_left = 0
	panel_container.offset_top = 0
	panel_container.offset_right = 0
	panel_container.offset_bottom = 0

	GameLogger.ui(str("[DEBUG] UniversalPopup Centered -> Position: ", panel_container.position, " | Size: ", panel_container.size))

		
## Helper method to adjust container margins for standard vs flush modals
func _apply_popup_margins(is_flush: bool) -> void:
	var main_margin := $PanelContainer/MarginContainer as MarginContainer
	if main_margin:
		var pad: int = 0 if is_flush else 15
		main_margin.add_theme_constant_override("margin_top", pad)
		main_margin.add_theme_constant_override("margin_left", pad)
		main_margin.add_theme_constant_override("margin_right", pad)
		main_margin.add_theme_constant_override("margin_bottom", pad)

	var content_margin := $PanelContainer/MarginContainer/VBoxContainer/MarginContainer as MarginContainer
	if content_margin:
		var inner_pad: int = 0 if is_flush else 5
		content_margin.add_theme_constant_override("margin_top", inner_pad)
		content_margin.add_theme_constant_override("margin_bottom", inner_pad)


## INDIVIDUAL ITEM ACTIONS MODAL (From Character Sheet)
func _build_item_actions_ui(data: Dictionary) -> void:
	var item: ItemData = data.get("item", null) as ItemData
	var slot_name: String = data.get("slot", "")
	var slot_idx: int = data.get("index", -1)

	# Top Margin Container for the label
	var top_margin := MarginContainer.new()
	top_margin.add_theme_constant_override("margin_top", 12) # Adjust top margin pixels as needed
	content_area.add_child(top_margin)

	var name_label := Label.new()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var cat: Resource = data.get("character", null) as Resource
	if not is_instance_valid(cat) and GameState.has_method("get_active_cat"):
		cat = GameState.get_active_cat() as Resource

	var two_hand_occupier: ItemData = null
	if not is_instance_valid(item) and slot_name == "LEFT_HAND" and is_instance_valid(cat) and cat.has_method("is_wielding_two_handed") and bool(cat.call("is_wielding_two_handed")):
		two_hand_occupier = cat.call("get_equipped_item", "RIGHT_HAND") as ItemData

	if is_instance_valid(item):
		name_label.text = item.item_name.to_upper() + "\n" + item.description
	elif is_instance_valid(two_hand_occupier):
		name_label.text = "SLOT: LEFT_HAND (2H OCCUPIED)\nHeld by two-handed weapon: %s" % two_hand_occupier.item_name
	elif not slot_name.is_empty():
		name_label.text = "SLOT: " + slot_name + " (EMPTY)"
	else:
		name_label.text = "NO ITEM SELECTED"

	top_margin.add_child(name_label)

	var inv: Resource = GameState.get("inventory") if "inventory" in GameState else null

	if not is_instance_valid(item) and is_instance_valid(two_hand_occupier):
		var unequip_2h_action := func() -> void:
			if is_instance_valid(cat) and cat.has_method("unequip_item"):
				var unequipped_2h: ItemData = cat.unequip_item("RIGHT_HAND") as ItemData
				if is_instance_valid(inv) and is_instance_valid(unequipped_2h) and inv.has_method("add_item"):
					inv.add_item(unequipped_2h)
			_emit_confirmation(&"ITEM_ACTIONS", { "sub_action": "UNEQUIP", "slot": "RIGHT_HAND", "item": two_hand_occupier })
			_refresh_party_ui()

		_add_action_button("[ UNEQUIP 2H WEAPON ]", unequip_2h_action)

	if is_instance_valid(item):
		if not slot_name.is_empty():
			# 🛡️ UNEQUIP Action (Clicked from CharacterLoadoutPanel)
			var unequip_action := func() -> void:
				if is_instance_valid(cat) and cat.has_method("unequip_item"):
					var unequipped: ItemData = cat.unequip_item(slot_name) as ItemData
					if is_instance_valid(inv) and is_instance_valid(unequipped) and inv.has_method("add_item"):
						inv.add_item(unequipped)
				_emit_confirmation(&"ITEM_ACTIONS", { "sub_action": "UNEQUIP", "slot": slot_name, "item": item })
				_refresh_party_ui()

			_add_action_button("[ UNEQUIP ]", unequip_action)
		else:
			# ⚔️ EQUIP Action (Clicked from CharacterInventoryGrid)
			var is_equippable: bool = item.equipment_slot != ItemData.EquipmentSlot.NONE or \
					item.item_type in [ItemData.ItemType.EQUIPMENT, ItemData.ItemType.WEAPON, ItemData.ItemType.ARMOR]

			if is_equippable:
				var perform_equip := func(explicit_slot: String = "") -> void:
					if is_instance_valid(cat):
						if cat.has_method("can_equip_item") and not bool(cat.call("can_equip_item", item)):
							var type_name: String = ItemData.WeaponType.keys()[item.weapon_type]
							var prof_name: String = "this class"
							if "profession" in cat and is_instance_valid(cat.profession) and "profession_name" in cat.profession:
								prof_name = str(cat.profession.profession_name)
							if is_instance_valid(SignalBus) and SignalBus.has_signal(&"show_toast"):
								SignalBus.show_toast.emit(
									"%s cannot equip %s weapons." % [prof_name, type_name], true
								)
							_close_modal()
							return

						# The slot comes from the EQUIP button (see get_equip_slot_options below).
						var target_slot: String = explicit_slot if not explicit_slot.is_empty() else item.get_slot_string()
						if target_slot.is_empty():
							target_slot = "LEFT_HAND"

						# Ammo / throwables: merge matching stacks into the equipped hand.
						# Weapons / armor: equip only this one piece (never merge duplicates).
						var stackable: bool = inv != null and inv.has_method("is_stackable") and bool(inv.call("is_stackable", item))
						if is_instance_valid(inv):
							if stackable:
								var total_qty: int = 0
								var items_to_remove: Array[ItemData] = []
								for inv_item in inv.get_items():
									if is_instance_valid(inv_item) and (
										(not item.item_id.is_empty() and inv_item.item_id == item.item_id) or
										(inv_item.item_name == item.item_name)
									):
										total_qty += inv_item.quantity
										items_to_remove.append(inv_item)
								for r_item in items_to_remove:
									inv.remove_item(r_item)
								# A hand holds one full stack at most; the rest stays in the pack.
								item.quantity = clampi(total_qty, 1, Inventory.MAX_STACK)
								if total_qty > item.quantity:
									var rest: ItemData = item.duplicate() as ItemData
									rest.quantity = total_qty - item.quantity
									inv.add_item(rest)
							else:
								item.quantity = 1
								inv.remove_item(item)

						# Swap equipment in loadout (respecting BOTH_HANDS <-> LEFT_HAND conflicts)
						var conflict_slots: Array[String] = []
						if cat.has_method("get_conflicting_slots"):
							conflict_slots = cat.call("get_conflicting_slots", target_slot, item) as Array[String]
						else:
							conflict_slots = [target_slot]

						var displaced: Array[Dictionary] = []
						if cat.has_method("unequip_item"):
							for c_slot: String in conflict_slots:
								var prev_item: ItemData = cat.unequip_item(c_slot) as ItemData
								if is_instance_valid(prev_item):
									displaced.append({ "slot": c_slot, "item": prev_item })

						var equipped_ok: bool = true
						if cat.has_method("equip_item"):
							equipped_ok = bool(cat.equip_item(target_slot, item))
						if not equipped_ok:
							if is_instance_valid(inv):
								inv.add_item(item)
							if cat.has_method("equip_item"):
								for entry: Dictionary in displaced:
									cat.equip_item(str(entry["slot"]), entry["item"] as ItemData)
							_close_modal()
							return
						if is_instance_valid(inv):
							for entry: Dictionary in displaced:
								inv.add_item(entry["item"] as ItemData)

					_emit_confirmation(&"ITEM_ACTIONS", { "sub_action": "EQUIP", "index": slot_idx, "item": item })	
					if is_instance_valid(AudioManager):
						AudioManager.play_ui_sound("button-confirm")
					_refresh_party_ui()

				# One shared rule for both hands and both accessory slots: fill the free slot,
				# or, when every slot the item fits is taken, let the player pick which to replace.
				var slot_options: Array[String] = []
				if is_instance_valid(cat) and cat.has_method("get_equip_slot_options"):
					slot_options = cat.call("get_equip_slot_options", item) as Array[String]
				if slot_options.size() > 1:
					for option_slot: String in slot_options:
						var held: ItemData = cat.call("get_equipped_item", option_slot) as ItemData
						var label: String = "[ EQUIP: %s ]" % CatCharacter.slot_display_name(option_slot)
						if is_instance_valid(held):
							label = "[ %s: REPLACE %s ]" % [CatCharacter.slot_display_name(option_slot), held.item_name.to_upper()]
						_add_action_button(label, perform_equip.bind(option_slot))
				else:
					var only_slot: String = slot_options[0] if slot_options.size() == 1 else ""
					_add_action_button("[ EQUIP ]", perform_equip.bind(only_slot))

			# 🧪 USE Action (Consumables / Potions)
			elif item.item_type == ItemData.ItemType.CONSUMABLE or item.item_type == ItemData.ItemType.POTION or item.is_consumable or item.is_torch():
				if is_instance_valid(AudioManager):
					AudioManager.play_ui_sound("hud-button-press")
				var use_action := func() -> void:
					match item.target_type:
						ItemData.TargetType.NONE, ItemData.TargetType.ALL_PARTY, ItemData.TargetType.ALL_ENEMIES:
							_execute_item_use_direct(item, slot_idx, -1, -1)
							_close_modal()
						ItemData.TargetType.SINGLE_PARTY_MEMBER, ItemData.TargetType.SINGLE_ENEMY:
							_build_item_target_selection_ui(item, slot_idx, -1)

				_add_action_button("[ USE ]", use_action)

			# 🗑️ DROP Action
			var drop_action := func() -> void:
				if is_instance_valid(inv) and inv.has_method("remove_item"):
					inv.remove_item(item)
				_emit_confirmation(&"ITEM_ACTIONS", { "sub_action": "DROP", "index": slot_idx, "item": item })
				_refresh_party_ui()

			_add_action_button("[ DROP ]", drop_action)

	var cancel_action := func() -> void:
		_on_cancel_pressed()

	_add_action_button("[ CANCEL ]", cancel_action)

	call_deferred("_center_popup")


func _refresh_party_ui() -> void:
	# 🎯 Save session whenever item actions (equip, unequip, drop, use) occur!
	if GameState.has_method("save_game"):
		GameState.save_game()

	if get_tree().root.has_node("SignalBus"):
		var bus: Node = get_tree().root.get_node("SignalBus")
		var active_idx: int = GameState.get("active_character_index") if "active_character_index" in GameState else 0
		bus.portrait_clicked.emit(active_idx)


func _add_action_button(label_text: String, action_callable: Callable) -> void:
	var btn := Button.new()
	btn.text = label_text
	btn.pressed.connect(action_callable)
	content_area.add_child(btn)


func _create_modal_button(text_val: String, color_val: Color) -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.custom_minimum_size = Vector2(100, 36)
	btn.focus_mode = Control.FOCUS_NONE

	var style := StyleBoxFlat.new()
	style.bg_color = color_val
	style.corner_radius_top_left = 2
	style.corner_radius_bottom_right = 2

	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_color_override("font_color", Color.BLACK)
	btn.add_theme_font_size_override("font_size", 14)
	return btn


func _build_battle_victory_ui(data: Dictionary) -> void:
	# Instantiates the dedicated component scene
	var victory_popup: BattleVictoryPopup = BATTLE_VICTORY_SCENE.instantiate() as BattleVictoryPopup
	content_area.add_child(victory_popup)

	# Initialize data and connect confirmation signal
	victory_popup.setup_victory_display(data)
	victory_popup.victory_confirmed.connect(
		func() -> void:
			_emit_confirmation(&"BATTLE_VICTORY", data),
	)


func _build_lore_popup_ui(data: Dictionary) -> void:
	var body_text: String = str(data.get("body", "No legible data decoded."))
	var aura_preset: String = str(data.get("aura_type", "bad"))

	if aura_preset != "none":
		_start_aura_effect(aura_preset)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 160)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var lbl := Label.new()
	lbl.text = body_text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	lbl.add_theme_font_size_override("font_size", 13)
	scroll.add_child(lbl)

	content_area.add_child(scroll)

	var close_btn := _create_modal_button(str(data.get("button_text", "CLOSE")), Color(0.0, 0.7, 0.8, 1.0))
	# Confirm (not just close) so scripted objects like BossStatue know the player read it
	close_btn.pressed.connect(func() -> void: _emit_confirmation(&"LORE_POPUP", data))

	var btn_hbox := HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_child(close_btn)
	content_area.add_child(btn_hbox)
	
	
## A boss talks to the party (BossVillainCutscene). Same glass panel as every popup, with the
## boss's avatar hanging off the top-left corner and the text beside it.
## data: "body" (text), "speaker" (name line, optional), "avatar" (Texture2D, optional),
##       "button_text" (optional), "dialog_id" (echoed back in popup_confirmed).
func _build_boss_dialog_ui(data: Dictionary) -> void:
	if title_label:
		title_label.visible = false # no title bar: the speaker's name sits above the text

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var avatar: Texture2D = data.get("avatar", null) as Texture2D
	if is_instance_valid(avatar):
		# The slot only reserves the half of the picture that sits inside the panel; the frame
		# itself is shifted left past the panel's 15 px margin so it straddles the panel edge.
		var slot := Control.new()
		slot.custom_minimum_size = Vector2(BOSS_AVATAR_SIZE * 0.5 - 15.0, BOSS_AVATAR_SIZE)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(slot)

		var frame := Panel.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.position = Vector2(-BOSS_AVATAR_SIZE * 0.5 - 15.0, 0.0)
		frame.size = Vector2(BOSS_AVATAR_SIZE, BOSS_AVATAR_SIZE)
		var frame_style := StyleBoxFlat.new()
		frame_style.bg_color = Color.BLACK
		frame_style.set_border_width_all(3)
		frame_style.border_color = Color.BLACK
		frame.add_theme_stylebox_override("panel", frame_style)
		slot.add_child(frame)

		var picture := TextureRect.new()
		picture.texture = avatar
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		picture.position = Vector2(3.0, 3.0)
		picture.size = Vector2(BOSS_AVATAR_SIZE - 6.0, BOSS_AVATAR_SIZE - 6.0)
		frame.add_child(picture)

	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 8)
	row.add_child(text_column)

	var speaker: String = str(data.get("speaker", "")).strip_edges()
	if not speaker.is_empty():
		var name_lbl := Label.new()
		name_lbl.text = speaker.to_upper()
		name_lbl.add_theme_font_override("font", TITLE_FONT)
		name_lbl.add_theme_font_size_override("font_size", 16)
		name_lbl.add_theme_color_override("font_color", Color(1.0, 0.16, 0.16))
		text_column.add_child(name_lbl)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(380, 170)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	text_column.add_child(scroll)

	var body_lbl := Label.new()
	body_lbl.text = str(data.get("body", ""))
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_lbl.add_theme_color_override("font_color", Color.WHITE)
	body_lbl.add_theme_font_size_override("font_size", 15)
	scroll.add_child(body_lbl)

	content_area.add_child(row)

	var close_btn := _create_modal_button(str(data.get("button_text", "...")), Color(0.78, 0.08, 0.08, 1.0))
	close_btn.pressed.connect(func() -> void: _emit_confirmation(&"BOSS_DIALOG", data.duplicate()))
	var btn_hbox := HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_child(close_btn)
	content_area.add_child(btn_hbox)

	call_deferred("_center_popup")


func _process(delta: float) -> void:
	if _is_aura_active:
		_shake_timer += delta
		if _shake_timer >= shake_interval:
			_shake_timer = 0.0
			if get_tree().root.has_node("SignalBus"):
				SignalBus.camera_shake_requested.emit(shake_trauma_amount)


func _configure_aura_preset(preset_type: String) -> void:
	_ensure_aura_rect_exists()
	if not is_instance_valid(_aura_material):
		return

	match preset_type.to_lower():
		"good":
			_aura_material.set_shader_parameter("albedo_color_a", Color(0.0, 0.5, 0.9, 0.85))
			_aura_material.set_shader_parameter("albedo_color_b", Color(0.0, 0.85, 0.45, 0.85))
			_aura_material.set_shader_parameter("emission_color", Color(0.1, 1.0, 0.8, 0.6))
		"shard":
			# Arcanum Shard: purple with a green highlight.
			_aura_material.set_shader_parameter("albedo_color_a", ArcanumShard.AURA_COLOR_A)
			_aura_material.set_shader_parameter("albedo_color_b", ArcanumShard.AURA_COLOR_B)
			_aura_material.set_shader_parameter("emission_color", ArcanumShard.AURA_EMISSION)
		"bad", _:
			_aura_material.set_shader_parameter("albedo_color_a", Color(0.8, 0.05, 0.1, 0.85))
			_aura_material.set_shader_parameter("albedo_color_b", Color(0.35, 0.0, 0.5, 0.85))
			_aura_material.set_shader_parameter("emission_color", Color(1.0, 0.1, 0.15, 0.6))


func _ensure_aura_rect_exists() -> void:
	if is_instance_valid(_aura_rect):
		_aura_rect.size = get_viewport().get_visible_rect().size
		return

	_aura_rect = ColorRect.new()
	_aura_rect.name = "AuraOverlay"
	_aura_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aura_rect.position = Vector2.ZERO
	_aura_rect.size = get_viewport().get_visible_rect().size
	_aura_rect.modulate.a = 0.0

	add_child(_aura_rect)
	if is_instance_valid(panel_container):
		move_child(_aura_rect, max(0, panel_container.get_index()))

	var shader_res: Shader = load("res://Shaders/lore_aura_overlay.gdshader") as Shader
	if not is_instance_valid(shader_res):
		push_error("UniversalPopup: Could not load shader resource at 'res://Shaders/lore_aura_overlay.gdshader'. Verify file exists.")
		return

	_aura_material = ShaderMaterial.new()
	_aura_material.shader = shader_res
	_aura_rect.material = _aura_material


func _start_aura_effect(preset_type: String) -> void:
	_configure_aura_preset(preset_type)

	if is_instance_valid(_aura_rect):
		_aura_rect.size = get_viewport().get_visible_rect().size
		_aura_rect.visible = true

		var tween: Tween = create_tween()
		tween.tween_property(_aura_rect, "modulate:a", 1.0, 0.35) \
				.set_trans(Tween.TRANS_SINE) \
				.set_ease(Tween.EASE_OUT)

	_is_aura_active = true
	_shake_timer = 0.0


func _stop_aura_effect() -> void:
	_is_aura_active = false
	if is_instance_valid(_aura_rect):
		var tween: Tween = create_tween()
		tween.tween_property(_aura_rect, "modulate:a", 0.0, 0.25) \
				.set_trans(Tween.TRANS_SINE) \
				.set_ease(Tween.EASE_IN)
		tween.finished.connect(func() -> void:
			if is_instance_valid(_aura_rect) and not _is_aura_active:
				_aura_rect.visible = false
		)


func _build_leave_dungeon_ui(data: Dictionary) -> void:
	var prompt_text: String = str(data.get("message", "Ascend the stairs and leave the dungeon?"))
	var target_scene: String = str(data.get("target_scene", "res://Scenes/Overworld.tscn"))

	# 1. Prompt Text Label
	var lbl := Label.new()
	lbl.text = prompt_text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	lbl.add_theme_font_size_override("font_size", 14)
	content_area.add_child(lbl)

	# 2. Action Buttons (Confirm & Cancel)
	var btn_hbox := HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 16)

	# Leave / Confirm Button
	var leave_btn := _create_modal_button("LEAVE", Color(0.8, 0.2, 0.2, 1.0))
	leave_btn.pressed.connect(func() -> void:
		_close_modal()
		if not target_scene.is_empty():
			get_tree().change_scene_to_file(target_scene)
	)

	# Cancel Button
	var cancel_btn := _create_modal_button("CANCEL", Color(0.5, 0.5, 0.5, 1.0))
	cancel_btn.pressed.connect(_close_modal)

	btn_hbox.add_child(leave_btn)
	btn_hbox.add_child(cancel_btn)
	content_area.add_child(btn_hbox)


func _build_confirmation_ui(data: Dictionary) -> void:
	var prompt_text: String = str(data.get("message", "Are you sure?"))
	var confirm_str: String = str(data.get("confirm_text", "YES")).to_upper()
	var cancel_str: String = str(data.get("cancel_text", "NO")).to_upper()
	var on_confirm_cb: Callable = data.get("on_confirm", Callable())
	var on_cancel_cb: Callable = data.get("on_cancel", Callable())

	# 1. Prompt Text Label
	var lbl := Label.new()
	lbl.text = prompt_text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	lbl.add_theme_font_size_override("font_size", 14)
	content_area.add_child(lbl)

	# 2. Action Buttons (Yes / No)
	var btn_hbox := HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 16)

	# Confirm / Yes Button
	var confirm_btn := _create_modal_button(confirm_str, Color(0.0, 0.8, 0.4, 1.0))
	confirm_btn.pressed.connect(func() -> void:
		if on_confirm_cb.is_valid():
			on_confirm_cb.call()
		_emit_confirmation(&"CONFIRMATION", data)
	)

	# Cancel / No Button
	var cancel_btn := _create_modal_button(cancel_str, Color(0.5, 0.5, 0.5, 1.0))
	cancel_btn.pressed.connect(func() -> void:
		if on_cancel_cb.is_valid():
			on_cancel_cb.call()
		_on_cancel_pressed()
	)

	btn_hbox.add_child(confirm_btn)
	btn_hbox.add_child(cancel_btn)
	cancel_btn.visible = not bool(data.get("hide_cancel", false)) # message-only popups: just OK
	content_area.add_child(btn_hbox)

	call_deferred("_center_popup")
