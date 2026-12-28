# res://Scripts/UI/character_sheet_menu.gd
extends CanvasLayer
class_name CharacterSheetMenu

@onready var overlay_panel: Control = %OverlayPanel as Control
@onready var stats_panel: CharacterStatsPanel = %CharacterStatsPanel as CharacterStatsPanel
@onready var loadout_panel: CharacterLoadoutPanel = %CharacterLoadoutPanel as CharacterLoadoutPanel
@onready var inventory_grid: CharacterInventoryGrid = %CharacterInventoryGrid as CharacterInventoryGrid
@onready var skills_spells_panel: SkillsSpellsPanel = %SkillsSpellsPanel as SkillsSpellsPanel
@onready var char_name_label: Label = %CharNameLabel as Label
@onready var breed_label: Label = %BreedLabel as Label
@onready var profession_label: Label = %ProfessionLabel as Label
@onready var level_val_label: Label = %LevelValLabel as Label

# SceneUniqueNodes for XP Display
@onready var exp_label: Label = %ExpLabel as Label
@onready var xp_progress_bar: ProgressBar = %XPProgressBar as ProgressBar

@onready var hp_val_label: Label = %HPValLabel as Label
@onready var energy_val_label: Label = %EnergyValLabel as Label
@onready var close_button: Button = %CloseButton as Button
@onready var spend_points_button: Button = %SpendPointsButton as Button
## Opens the Auto Battler menu on the character being shown.
@onready var auto_battler_button: Button = %AutoBattlerButton as Button
@onready var portrait_texture: TextureRect = %PortraitTexture as TextureRect

# SceneUniqueNodes for Attack Type and Row Toggle
@onready var attack_val_label: Label = %AttackValLabel as Label
@onready var row_toggle_button: Button = %RowToggleButton as Button

# SceneUniqueNodes for Paginator
@onready var prev_character_button: TextureButton = %PrevCharacterButton as TextureButton
@onready var next_character_button: TextureButton = %NextCharacterButton as TextureButton
@onready var index_label: Label = %IndexLabel as Label

# Default path for incapacitated state
const DOWNED_PORTRAIT_PATH: String = "res://ui/portrait-down.png"

var _current_character: CatCharacter = null
var _current_slot_index: int = -1
## Touch-screen layout (tabs instead of everything at once). See CharacterSheetMobile.
var mobile_layout: CharacterSheetMobile = null
## Tree pause state from before the sheet opened (restored on close). The world is paused while the
## sheet is up: no clock, no enemy moves, no encounters.
var _was_paused: bool = false
## True while this sheet is the one holding the tree paused.
var _holding_pause: bool = false


func _ready() -> void:
	# The world pauses while the sheet is open, so the sheet (and its KeyboardModal) must keep running.
	process_mode = Node.PROCESS_MODE_ALWAYS
	if overlay_panel:
		overlay_panel.visible = false
		overlay_panel.visibility_changed.connect(_on_overlay_visibility_changed)
	mobile_layout = CharacterSheetMobile.new()
	mobile_layout.name = "MobileLayout"
	add_child(mobile_layout)
	mobile_layout.setup(self)

	if get_tree().root.has_node("SignalBus"):
		var bus: Node = get_tree().root.get_node("SignalBus")
		bus.portrait_clicked.connect(_on_portrait_clicked)
		if bus.has_signal("character_xp_changed"):
			bus.character_xp_changed.connect(_on_character_xp_changed)
		if bus.has_signal("character_health_changed"):
			bus.character_health_changed.connect(_on_character_stats_changed)
		if bus.has_signal("character_mana_changed"):
			bus.character_mana_changed.connect(_on_character_stats_changed)
		# Safety net: a battle that still starts (contact in the same frame the sheet opened) closes it.
		if bus.has_signal("combat_started"):
			bus.combat_started.connect(_on_combat_started)

	if close_button:
		close_button.pressed.connect(_on_close_button_pressed)
	# Keyboard: Tab / arrows / Enter, Esc closes, 1-6 switch character (DungeonHUD party hotkeys).
	if overlay_panel:
		KeyboardModal.attach(overlay_panel, _on_close_button_pressed)
		overlay_panel.set_meta(KeyboardModal.META_ALLOW_PARTY_KEYS, true)
		KeyboardModal.set_default(close_button) # Enter on open = close, never an accidental row swap
	if spend_points_button:
		spend_points_button.pressed.connect(_on_spend_points_pressed)
	if auto_battler_button:
		auto_battler_button.pressed.connect(open_auto_battler)

	if prev_character_button:
		prev_character_button.pressed.connect(_on_prev_character_pressed)
	if next_character_button:
		next_character_button.pressed.connect(_on_next_character_pressed)

	if row_toggle_button:
		row_toggle_button.toggle_mode = true
		row_toggle_button.toggled.connect(_on_row_toggle_toggled)
		row_toggle_button.add_theme_color_override("font_color", Color.BLACK)
		row_toggle_button.add_theme_color_override("font_hover_color", Color.BLACK)
		row_toggle_button.add_theme_color_override("font_pressed_color", Color.BLACK)
		row_toggle_button.add_theme_color_override("font_focus_color", Color.BLACK)


func _on_portrait_clicked(slot_index: int) -> void:
	# Battle portraits share this signal (ally targeting). Gear stays locked until the fight is over.
	if GameState.current_mode == GameState.Mode.BATTLE or GameState.is_battle_in_progress():
		return
	if not GameState.current_party or slot_index >= GameState.current_party.slots.size():
		return

	var character: CatCharacter = GameState.current_party.slots[slot_index] as CatCharacter
	if not is_instance_valid(character):
		return

	GameState.current_mode = GameState.Mode.MANAGEMENT
	_current_slot_index = slot_index
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-press")

	if "active_character_index" in GameState:
		GameState.active_character_index = slot_index

	# Phones get the tabbed layout; a sheet that was closed starts on its MAIN tab.
	mobile_layout.sync(not overlay_panel.visible)
	_render_character_sheet(character)
	overlay_panel.visible = true


## Re-draws the sheet for the character it is showing (e.g. after a field cast).
func refresh() -> void:
	if is_instance_valid(_current_character):
		_render_character_sheet(_current_character)


## Switches the open sheet to the party member in `slot_index` (mobile character picker).
func show_slot(slot_index: int) -> void:
	if not GameState.current_party or slot_index < 0 or slot_index >= GameState.current_party.slots.size():
		return
	var character: CatCharacter = GameState.current_party.slots[slot_index] as CatCharacter
	if not is_instance_valid(character):
		return
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-press")
	_render_character_sheet(character)


func _render_character_sheet(character: CatCharacter) -> void:
	if not is_instance_valid(character):
		return

	_current_character = character
	if GameState.current_party:
		_current_slot_index = GameState.current_party.slots.find(character)
		if _current_slot_index != -1 and "active_character_index" in GameState:
			GameState.active_character_index = _current_slot_index

	var is_downed: bool = character.current_hp <= 0

	# 1. Load Portrait Texture (Downed Override vs Normal Portrait)
	if portrait_texture:
		if is_downed and ResourceLoader.exists(DOWNED_PORTRAIT_PATH):
			portrait_texture.texture = load(DOWNED_PORTRAIT_PATH) as Texture2D
		else:
			var tex: Texture2D = null
			if "portrait_path" in character and not str(character.portrait_path).is_empty():
				if ResourceLoader.exists(character.portrait_path):
					tex = load(character.portrait_path) as Texture2D
			elif "portrait" in character and character.portrait is Texture2D:
				tex = character.portrait
			elif character.breed and "portrait_path" in character.breed and not str(character.breed.portrait_path).is_empty():
				if ResourceLoader.exists(character.breed.portrait_path):
					tex = load(character.breed.portrait_path) as Texture2D

			portrait_texture.texture = tex

	# 2. Update Left Identity Column
	if char_name_label:
		char_name_label.text = character.name.to_upper()
	if breed_label:
		var breed_str: String = character.breed.breed_name.to_upper() if character.breed else "UNKNOWN"
		breed_label.text = "INCAPACITATED" if is_downed else breed_str
	if hp_val_label:
		hp_val_label.text = "%d / %d" % [character.current_hp, character.max_hp]
	if energy_val_label:
		energy_val_label.text = "%d / %d" % [character.current_energy, character.max_energy]

	# 3. Apply Downed Grayscale & Tint Modifications
	_apply_downed_visual_effects(is_downed)

	# 4. Update Level & XP Progression
	if character.max_xp <= 0 and character.has_method("get_required_xp_for_level"):
		character.max_xp = character.get_required_xp_for_level(character.level)

	if level_val_label:
		level_val_label.text = str(character.level)

	if exp_label:
		exp_label.text = "%d / %d" % [character.current_xp, character.max_xp]

	if xp_progress_bar:
		xp_progress_bar.min_value = 0
		xp_progress_bar.max_value = character.max_xp
		xp_progress_bar.value = character.current_xp

	# 5. Update Attack Type Label
	if attack_val_label:
		var attack_type: String = character.get_attack_type_string() if character.has_method("get_attack_type_string") else "UNARMED"
		attack_val_label.text = attack_type.to_upper()

	# 6. Update Row Position Toggle Button UI
	if row_toggle_button:
		row_toggle_button.set_block_signals(true)
		var is_front: bool = character.is_front_row if "is_front_row" in character else true
		var in_battle: bool = SessionFlow.is_in_battle()
		row_toggle_button.button_pressed = not is_front
		row_toggle_button.disabled = in_battle
		row_toggle_button.tooltip_text = "Can only change rows outside of battle" if in_battle else ""
		_update_row_button_text(is_front)
		row_toggle_button.set_block_signals(false)

	if profession_label:
		var prof_title: String = "UNASSIGNED"
		if is_instance_valid(character.profession) and not character.profession.profession_name.is_empty():
			prof_title = character.profession.profession_name
		profession_label.text = prof_title.to_upper()

	# 7. Update Paginator Index Label & Buttons
	_update_paginator()

	# 8. Delegate Sub-Panel Displays
	if stats_panel:
		stats_panel.display_character_stats(character)
	if loadout_panel:
		loadout_panel.display_loadout(character)
	if inventory_grid and "inventory" in GameState:
		inventory_grid.display_inventory(GameState.inventory)
	if skills_spells_panel:
		skills_spells_panel.display_character_abilities(character)

	_update_spend_points_button(character)
	_update_status_effects_display(character)
	mobile_layout.refresh(character)


func _update_spend_points_button(character: CatCharacter) -> void:
	if not is_instance_valid(spend_points_button):
		return
	var has_points: bool = character.has_method("has_unspent_points") and character.has_unspent_points()
	spend_points_button.visible = has_points
	if has_points:
		spend_points_button.text = "[ SPEND POINTS: %d/%d/%d ]" % [
			character.unspent_stat_points,
			character.unspent_skill_points,
			character.unspent_spell_points,
		]


func open_auto_battler() -> void:
	if is_instance_valid(_current_character) and GameState.current_party != null:
		SignalBus.auto_battle_menu_requested.emit(GameState.current_party.slots.find(_current_character))


func _on_spend_points_pressed() -> void:
	if not is_instance_valid(_current_character):
		return
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-press")
	# Close the sheet first so LevelUpMenu owns pause/input.
	_hide_sheet()
	if is_instance_valid(SignalBus) and SignalBus.has_signal(&"level_up_screen_requested"):
		SignalBus.level_up_screen_requested.emit(_current_character)


## Tints and desaturates UI elements when character is downed
func _apply_downed_visual_effects(is_downed: bool) -> void:
	# Keep MainHBox at full opacity so pagination, tabs, and inventory remain interactive
	var main_hbox: Control = $OverlayPanel/MarginContainer/MainHBox as Control
	if is_instance_valid(main_hbox):
		main_hbox.modulate = Color.WHITE

	# Toggle the downed alert TextureRect overlay over the stats
	var downed_alert: TextureRect = %DownedAlertTexture as TextureRect # Adjust node path or Scene Unique Node name
	if is_instance_valid(downed_alert):
		downed_alert.visible = is_downed

	if hp_val_label:
		if is_downed:
			hp_val_label.add_theme_color_override("font_color", Color.WHITE)
		else:
			hp_val_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.4, 1.0))

	if breed_label:
		if is_downed:
			breed_label.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2, 1.0))
		else:
			breed_label.remove_theme_color_override("font_color")


## Refreshes status effect badges inside %CurrentStatusEffects
func _update_status_effects_display(cat_character: Resource) -> void:
	var container: Control = %CurrentStatusEffects
	if not is_instance_valid(container):
		return
		
	# Clear previous badge instances
	for child in container.get_children():
		if child is StatusEffectBadge:
			child.queue_free()
			
	if not is_instance_valid(cat_character):
		return

	var equipped_items: Array[Resource] = []
	
	# 1. Collect equipment across all storage patterns
	if cat_character.has_method("get_all_equipped_items"):
		var res: Variant = cat_character.call("get_all_equipped_items")
		if res is Array:
			for item in (res as Array):
				if item is Resource:
					equipped_items.append(item as Resource)
	elif "equipment" in cat_character and cat_character.get("equipment") is Dictionary:
		var eq_dict: Dictionary = cat_character.get("equipment") as Dictionary
		for item in eq_dict.values():
			if is_instance_valid(item) and item is Resource:
				equipped_items.append(item as Resource)
	elif cat_character.has_method("get_equipped_item"):
		var slots: Array[String] = ["RIGHT_HAND", "LEFT_HAND", "HEAD", "BODY", "ARMS", "LEGS", "FEET", "ACCESSORY_1", "ACCESSORY_2"]
		for slot in slots:
			var item: Resource = cat_character.call("get_equipped_item", slot) as Resource
			if is_instance_valid(item):
				equipped_items.append(item)

	# 2. Count granted_status_effects IDs across equipped pieces (stacks for set bonuses)
	var effect_stacks: Dictionary = {}
	var effect_order: Array[String] = []
	for item in equipped_items:
		if is_instance_valid(item) and "granted_status_effects" in item:
			var effects: Array = item.get("granted_status_effects") as Array
			for eff_id in effects:
				if not (eff_id is String):
					continue
				var id_str: String = eff_id as String
				if id_str.is_empty():
					continue
				if not effect_stacks.has(id_str):
					effect_order.append(id_str)
					effect_stacks[id_str] = 0
				effect_stacks[id_str] = int(effect_stacks[id_str]) + 1

	# 2b. Include persistent post-battle status ailments (Poison, Burn, Silence...)
	if "persistent_statuses" in cat_character and cat_character.get("persistent_statuses") is Array:
		for p_eff_var: Variant in (cat_character.get("persistent_statuses") as Array):
			var p_id: String = str(p_eff_var).strip_edges()
			if p_id.is_empty():
				continue
			if not effect_stacks.has(p_id):
				effect_order.append(p_id)
				effect_stacks[p_id] = 1

	# 3. Instantiate badge scenes for each granted equipment status effect
	var badge_scene: PackedScene = load("res://Scenes/UI/StatusEffectBadge.tscn")
	for eff_id: String in effect_order:
		var info: Dictionary = StatusEffectDatabase.get_effect_info(eff_id)
		if not info.is_empty():
			var badge_inst := badge_scene.instantiate() as StatusEffectBadge
			container.add_child(badge_inst)
			# Pass 0 so equipment status effects are recognized as permanent (no "2t" label)
			badge_inst.setup(info, 0, int(effect_stacks[eff_id]))


# ==============================================================================
# UI FUNCTIONS AND HELPERS
# ==============================================================================
func _on_prev_character_pressed() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-press")
	_navigate_character(-1)


func _on_next_character_pressed() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-press")	
	_navigate_character(1)


func _navigate_character(direction: int) -> void:
	if not GameState.current_party or GameState.current_party.slots.is_empty():
		return

	var valid_characters: Array = GameState.current_party.slots.filter(
		func(c):
			return is_instance_valid(c),
	)

	if valid_characters.is_empty():
		return

	var current_idx: int = valid_characters.find(_current_character)
	if current_idx == -1:
		current_idx = 0

	var next_idx: int = (current_idx + direction + valid_characters.size()) % valid_characters.size()
	var target_character: CatCharacter = valid_characters[next_idx] as CatCharacter

	_current_slot_index = GameState.current_party.slots.find(target_character)
	if "active_character_index" in GameState:
		GameState.active_character_index = _current_slot_index

	_render_character_sheet(target_character)


func _update_paginator() -> void:
	if not GameState.current_party:
		return

	var valid_characters: Array = GameState.current_party.slots.filter(
		func(c):
			return is_instance_valid(c),
	)

	var total_count: int = valid_characters.size()
	var current_pos: int = valid_characters.find(_current_character) + 1 if _current_character in valid_characters else 0

	if index_label:
		index_label.text = "%d | %d" % [current_pos, total_count]

	var can_cycle: bool = total_count > 1
	if prev_character_button:
		prev_character_button.disabled = not can_cycle
	if next_character_button:
		next_character_button.disabled = not can_cycle


func _on_row_toggle_toggled(button_pressed: bool) -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-press")	
	if not is_instance_valid(_current_character) or not GameState.current_party:
		return

	if SessionFlow.is_in_battle():
		var cur_front: bool = _current_character.is_front_row if "is_front_row" in _current_character else true
		row_toggle_button.set_block_signals(true)
		row_toggle_button.button_pressed = not cur_front
		_update_row_button_text(cur_front)
		row_toggle_button.set_block_signals(false)
		var sb_lock: Node = get_tree().root.get_node_or_null("SignalBus")
		if sb_lock and sb_lock.has_signal("show_toast"):
			sb_lock.show_toast.emit("Rows can only be changed after battle!", true)
		return

	var target_front: bool = not button_pressed

	if not target_front:
		var living_front: int = GameState.current_party.get_living_front_row_count() if GameState.current_party.has_method("get_living_front_row_count") else GameState.current_party.get_front_row_count()
		var cur_alive: bool = int(_current_character.get("current_hp")) > 0 if "current_hp" in _current_character else true
		var back_count: int = GameState.current_party.get_back_row_count() if GameState.current_party.has_method("get_back_row_count") else 0
		if (cur_alive and living_front <= 1 and _current_character.is_front_row) or (not cur_alive and GameState.current_party.get_front_row_count() <= 1 and _current_character.is_front_row):
			row_toggle_button.set_block_signals(true)
			row_toggle_button.button_pressed = false
			_update_row_button_text(true)
			row_toggle_button.set_block_signals(false)
			var sb: Node = get_tree().root.get_node_or_null("SignalBus")
			if sb and sb.has_signal("show_toast"):
				sb.show_toast.emit("Cannot move: At least 1 living party member must be in Front Row!", true)
			return
		if back_count >= 3 and _current_character.is_front_row:
			row_toggle_button.set_block_signals(true)
			row_toggle_button.button_pressed = false
			_update_row_button_text(true)
			row_toggle_button.set_block_signals(false)
			var sb_full: Node = get_tree().root.get_node_or_null("SignalBus")
			if sb_full and sb_full.has_signal("show_toast"):
				sb_full.show_toast.emit("Back Row is full (max 3)!", true)
			return
	else:
		if GameState.current_party.get_front_row_count() >= 3 and not _current_character.is_front_row:
			row_toggle_button.set_block_signals(true)
			row_toggle_button.button_pressed = true
			_update_row_button_text(false)
			row_toggle_button.set_block_signals(false)
			var sb_ffull: Node = get_tree().root.get_node_or_null("SignalBus")
			if sb_ffull and sb_ffull.has_signal("show_toast"):
				sb_ffull.show_toast.emit("Front Row is full (max 3)!", true)
			return

	GameState.current_party.set_character_row(_current_character, target_front)

	_current_slot_index = GameState.current_party.slots.find(_current_character)
	if "active_character_index" in GameState:
		GameState.active_character_index = _current_slot_index

	_update_row_button_text(target_front)
	_update_paginator()

	if GameState.has_method("save_game"):
		GameState.call("save_game")


func _update_row_button_text(is_front: bool) -> void:
	if not row_toggle_button:
		return

	var bg_color: Color
	if is_front:
		row_toggle_button.text = "⚔️ FRONT ROW"
		bg_color = Color("#00ffc8")
	else:
		row_toggle_button.text = "🛡️ BACK ROW"
		bg_color = Color("#fd6644")

	var style_box: StyleBoxFlat = StyleBoxFlat.new()
	style_box.bg_color = bg_color
	style_box.set_corner_radius_all(4)

	row_toggle_button.add_theme_stylebox_override("normal", style_box)
	row_toggle_button.add_theme_stylebox_override("hover", style_box)
	row_toggle_button.add_theme_stylebox_override("pressed", style_box)


func _on_character_xp_changed(_slot_index: int, _current_xp: int, _max_xp: int) -> void:
	if overlay_panel and overlay_panel.visible:
		var active_cat: CatCharacter = GameState.get_active_cat() as CatCharacter
		if is_instance_valid(active_cat):
			_render_character_sheet(active_cat)


func _on_character_stats_changed(slot_index: int, _current: int, _max: int = -1) -> void:
	if overlay_panel.visible and slot_index == _current_slot_index:
		if is_instance_valid(_current_character):
			_render_character_sheet(_current_character)


func _on_close_button_pressed() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-confirm")
	_hide_sheet()


## True while the sheet is on screen.
func is_open() -> bool:
	return is_instance_valid(overlay_panel) and overlay_panel.visible


## Hides the sheet (the pause is released by _on_overlay_visibility_changed). Only leaves MANAGEMENT:
## closing the sheet must never drop a running battle back to EXPLORING (that hides the battle HUD).
func _hide_sheet() -> void:
	if overlay_panel:
		overlay_panel.visible = false
	if GameState.current_mode == GameState.Mode.MANAGEMENT:
		GameState.current_mode = GameState.Mode.EXPLORING


## Battle started while the sheet was open: close it so the player is never stuck behind the battle HUD.
func close_for_battle() -> void:
	if not is_open():
		return
	GameLogger.ui("[CharacterSheetMenu] Battle started with the sheet open - closing it.")
	# Mode is left alone: GameState switches it to BATTLE on combat_started. Setting EXPLORING here
	# would flash the exploration HUD over the battle.
	if overlay_panel:
		overlay_panel.visible = false


func _on_combat_started(_enemy_data_or_group: Variant = null, _player_party: Array = [], _enemy_facing: String = "") -> void:
	close_for_battle()


## Pauses the world while the sheet is visible and restores the previous pause state when it hides,
## however it was opened or closed (close button, Esc, spend points, battle safety net).
func _on_overlay_visibility_changed() -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if overlay_panel.visible and not _holding_pause:
		_was_paused = tree.paused
		_holding_pause = true
		tree.paused = true
	elif not overlay_panel.visible and _holding_pause:
		_holding_pause = false
		tree.paused = _was_paused


func _exit_tree() -> void:
	if _holding_pause and is_inside_tree():
		_holding_pause = false
		get_tree().paused = _was_paused


## Keys 1-6 switch the open sheet to that party member. The HUD normally handles these, but it is
## paused while the sheet is up.
func _unhandled_input(event: InputEvent) -> void:
	if not is_open() or not get_tree().paused:
		return
	if not (event is InputEventKey) or event.is_echo() or not event.is_pressed():
		return
	if not KeyboardModal.party_hotkeys_allowed():
		return
	for i: int in 6:
		if event.is_action_pressed(StringName("party_slot_%d" % (i + 1))):
			get_viewport().set_input_as_handled()
			show_slot(i)
			return
