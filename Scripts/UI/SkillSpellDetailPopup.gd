# res://Scripts/UI/SkillSpellDetailPopup.gd
extends CanvasLayer
class_name SkillSpellDetailPopup

@onready var background_dimmer: ColorRect = %BackgroundDimmer as ColorRect
@onready var panel_container: PanelContainer = %PanelContainer as PanelContainer

# Page 1 Nodes (Detail View)
@onready var page_detail: VBoxContainer = %PageDetail as VBoxContainer
@onready var icon_rect: TextureRect = %IconRect as TextureRect
@onready var name_label: Label = %NameLabel as Label
@onready var desc_label: Label = %DescLabel as Label
@onready var cost_label: Label = %CostLabel as Label
@onready var elem_label: Label = %ElemLabel as Label
@onready var duration_label: Label = %DurationLabel as Label
@onready var scales_with_label: Label = %ScaleLabel as Label
@onready var effect_label: Label = %EffectLabel as Label
@onready var target_label: Label = %TargetLabel as Label
@onready var status_effect: Label = %StatusLabel as Label
@onready var cast_button: Button = %CastButton as Button
@onready var requirement_badge: PanelContainer = %RequirementBadge as PanelContainer
@onready var requirement_label: Label = %RequirementLabel as Label
@onready var close_button: Button = %CloseButton as Button

# Page 2 Nodes (Target Selection View)
@onready var page_target: VBoxContainer = %PageTarget as VBoxContainer
@onready var target_header_label: Label = %TargetHeaderLabel as Label
@onready var target_grid_container: GridContainer = %TargetGridContainer as GridContainer
@onready var target_back_btn: Button = %TargetBackBtn as Button
@onready var target_confirm_btn: Button = %TargetConfirmBtn as Button

var _active_resource: Resource = null
var _active_cat: CatCharacter = null
var _selected_target_cat: CatCharacter = null


func _ready() -> void:
	_hide_popup()
	if panel_container:
		KeyboardModal.attach(panel_container, _hide_popup)

	if close_button and not close_button.pressed.is_connected(_hide_popup):
		close_button.pressed.connect(
			func():
				if is_instance_valid(AudioManager):
					AudioManager.play_ui_sound("button-close")
				_hide_popup()
		)
	if cast_button and not cast_button.pressed.is_connected(_go_to_target_page):
		cast_button.pressed.connect(
			func():
				if is_instance_valid(AudioManager):
					AudioManager.play_button_press()
				_go_to_target_page()
		)
	if target_back_btn and not target_back_btn.pressed.is_connected(_go_to_detail_page):
		target_back_btn.pressed.connect(
			func():
				if is_instance_valid(AudioManager):
					AudioManager.play_button_press()
				_go_to_detail_page()
		)
	if target_confirm_btn and not target_confirm_btn.pressed.is_connected(_execute_field_ability):
		target_confirm_btn.pressed.connect(
			func():
				_execute_field_ability()
		)

	if get_tree().root.has_node("SignalBus"):
		var bus: Node = get_tree().root.get_node("SignalBus")
		bus.popup_requested.connect(_on_popup_requested)
		# Opened from the character sheet: a battle that starts closes it with the sheet.
		if bus.has_signal("combat_started"):
			bus.combat_started.connect(func(_a: Variant, _b: Array, _c: String) -> void:
				if visible:
					_hide_popup())


func _on_popup_requested(action_type: StringName, data: Dictionary = { }) -> void:
	if action_type == &"ABILITY_INFO":
		var res: Resource = data.get("resource", null) as Resource
		var cat: CatCharacter = data.get("character", null) as CatCharacter
		if is_instance_valid(res):
			if bool(data.get("cast_now", false)):
				cast_now(res, cat, data.get("target", null) as CatCharacter)
			else:
				open_detail(res, cat)


## False for skills that work on the party's supplies or surroundings instead of a party member (no target page).
static func needs_target(res: Resource) -> bool:
	if res is SkillData:
		var sid: String = str((res as SkillData).skill_id)
		return not (sid in [
			"sk_craft_ammo",
			"sk_flask_brew",
			"sk_craft_throwable",
			"sk_alchemy",
			"sk_lockpicking",
			"sk_stealth_search",
		])
	return true


## Uses the ability right away without showing the popup. The touch character sheet picks the
## target on the sheet itself (CharacterSheetMobile) and sends ABILITY_INFO with "cast_now".
func cast_now(res: Resource, cat: CatCharacter, target: CatCharacter) -> void:
	_active_resource = res
	_active_cat = cat
	_selected_target_cat = target
	if res is SkillData and _try_execute_direct_skill(res as SkillData):
		_hide_popup()
		return
	_execute_field_ability()
	_hide_popup()


## Displays detailed specifications for a SpellData or SkillData resource
func open_detail(res: Resource, cat: CatCharacter = null) -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("open-menu")
	_active_resource = res
	_active_cat = cat
	_selected_target_cat = null

	_go_to_detail_page()
	_populate_ability_stats()

	show()
	if background_dimmer:
		background_dimmer.show()
	if panel_container:
		panel_container.show()


func _go_to_detail_page() -> void:
	if page_detail:
		page_detail.show()
	if page_target:
		page_target.hide()


func _populate_ability_stats() -> void:
	if not is_instance_valid(_active_resource):
		return

	var char_class_name: String = ""
	var char_race_name: String = ""
	var char_level: int = 1

	if is_instance_valid(_active_cat):
		char_level = _active_cat.level
		if "profession" in _active_cat and _active_cat.profession:
			char_class_name = _active_cat.profession.profession_name
		elif "character_class" in _active_cat and _active_cat.character_class:
			char_class_name = _active_cat.character_class.class_name

		if "breed" in _active_cat and _active_cat.breed:
			char_race_name = _active_cat.breed.breed_name
		elif "character_race" in _active_cat and _active_cat.character_race:
			char_race_name = _active_cat.character_race.race_name

	if _active_resource is SpellData:
		var spell := _active_resource as SpellData
		if name_label:
			name_label.text = spell.spell_name.to_upper()
		if desc_label:
			desc_label.text = spell.description
		if icon_rect and spell.icon:
			icon_rect.texture = spell.icon

		if cost_label:
			cost_label.text = "CAST COST: %d MP" % spell.energy_cost
		if elem_label:
			elem_label.text = "ELEMENT: %s" % ItemData.ElementalBase.keys()[spell.element]
		if duration_label:
			duration_label.text = "DURATION: %d TURNS" % spell.duration
		if scales_with_label:
			scales_with_label.text = "SCALES WITH: %s" % spell.stat_scaling
		if effect_label:
			effect_label.text = "DAMAGE EFFECT: %s" % SpellData.EffectType.keys()[spell.effect_type]
		if target_label:
			target_label.text = "TARGET: %s" % SpellData.TargetType.keys()[spell.target_type]

		_render_status_effect_ui(spell.status_effect)

		var is_allowed: bool = spell.is_class_allowed(char_class_name)
		var meets_req: bool = char_level >= spell.requirement
		var is_field_castable: bool = spell.effect_type in [SpellData.EffectType.HEAL, SpellData.EffectType.BUFF, SpellData.EffectType.UTILITY]

		_configure_bottom_bar(is_allowed, meets_req, is_field_castable, spell.requirement, "[ CAST ]")

	elif _active_resource is SkillData:
		var skill := _active_resource as SkillData
		if name_label:
			name_label.text = skill.skill_name.to_upper()
		if desc_label:
			desc_label.text = skill.description
		if icon_rect and skill.icon:
			icon_rect.texture = skill.icon

		if cost_label:
			cost_label.text = "CAST COST: %d MP" % skill.energy_cost
		if elem_label:
			elem_label.text = "BASE TYPE: %s" % (ItemData.EffectElement.keys()[skill.element] if "element" in skill else "NONE")
		if duration_label:
			duration_label.text = "ACCURACY: %d%%" % skill.accuracy
		if effect_label:
			effect_label.text = "EFFECT TYPE: %s" % SkillData.EffectType.keys()[skill.effect_type]

		if skill.skill_id.begins_with("sig_"):
			elem_label.text = "CLASS SIGNATURE"
			duration_label.text = "AUTO-LEARNED"
			effect_label.text = "PASSIVE" if skill.skill_type == SkillData.SkillType.PASSIVE else "BATTLE"
		_render_status_effect_ui(skill.status_effect if "status_effect" in skill else "NONE")

		var is_class_ok: bool = skill.is_class_allowed(char_class_name)
		var is_race_ok: bool = skill.is_race_allowed(char_race_name)
		var is_field_castable: bool = skill.skill_type in [SkillData.SkillType.ENVIRONMENT, SkillData.SkillType.INVENTORY]

		_configure_bottom_bar(is_class_ok and is_race_ok, true, is_field_castable, 1, "[ USE ]")


func _render_status_effect_ui(status_effect_id: String) -> void:
	var status_label := %StatusLabel as Label
	var status_icon := %StatusIconRect as TextureRect if has_node("%StatusIconRect") else null

	if status_effect_id.is_empty() or status_effect_id.to_upper() == "NONE":
		if status_label:
			status_label.text = "STATUS EFFECT:\nNONE"
			status_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5, 0.6))
		if status_icon:
			status_icon.visible = false
	else:
		var info: Dictionary = StatusEffectDatabase.get_effect_info(status_effect_id)
		if not info.is_empty():
			if status_label:
				status_label.text = "STATUS EFFECT:\n%s (%dT)" % [info["name"].to_upper(), info["duration"]]
				var text_color: Color = Color(0.27, 0.90, 0.53, 1.0) if info["is_positive"] else Color(1.0, 0.35, 0.35, 1.0)
				status_label.add_theme_color_override("font_color", text_color)

			if status_icon and info["icon"] != null:
				status_icon.texture = info["icon"] as Texture2D
				status_icon.visible = true
		else:
			if status_label:
				status_label.text = "STATUS EFFECT:\n%s" % status_effect_id.to_upper()
				status_label.add_theme_color_override("font_color", Color(0, 0.95, 1, 1))


func _configure_bottom_bar(is_allowed: bool, meets_req: bool, is_field_usable: bool, req_level: int, button_text: String) -> void:
	if not is_allowed:
		if cast_button:
			cast_button.hide()
		if requirement_badge:
			requirement_badge.show()
		if requirement_label:
			requirement_label.text = "CLASS RESTRICTED"
	elif not meets_req:
		if cast_button:
			cast_button.hide()
		if requirement_badge:
			requirement_badge.show()
		if requirement_label:
			requirement_label.text = "AVAILABLE | LVL %d" % req_level
	elif not is_field_usable:
		if cast_button:
			cast_button.hide()
		if requirement_badge:
			requirement_badge.show()
		if requirement_label:
			requirement_label.text = "COMBAT ONLY"
	else:
		if cast_button:
			cast_button.text = button_text
			cast_button.show()
		if requirement_badge:
			requirement_badge.hide()


## Page 2: Target Selection Page
func _go_to_target_page() -> void:
	if _active_resource is SkillData and _try_execute_direct_skill(_active_resource as SkillData):
		return

	if page_detail:
		page_detail.hide()
	if page_target:
		page_target.show()

	for child in target_grid_container.get_children():
		child.queue_free()

	if target_header_label:
		target_header_label.text = "SELECT TARGET FOR %s" % (name_label.text if name_label else "ABILITY")

	if get_tree().root.has_node("GameState"):
		var gs: Node = get_tree().root.get_node("GameState")
		if "current_party" in gs and gs.current_party:
			for member in gs.current_party.slots:
				if is_instance_valid(member):
					var card := _create_target_card(member)
					target_grid_container.add_child(card)

	_update_confirm_button()


func _create_target_card(cat: CatCharacter) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(180, 48)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var text_val: String = "%s\nHP: %d/%d" % [cat.name.to_upper(), cat.current_hp, cat.max_hp]
	if cat.has_method("has_persistent_status") and cat.has_persistent_status("eff_poison"):
		text_val += " [POISON]"
	btn.text = text_val
	btn.add_theme_font_size_override("font_size", 11)

	btn.pressed.connect(
		func() -> void:
			if is_instance_valid(AudioManager):
				AudioManager.play_button_press()
			_selected_target_cat = cat
			_highlight_target_card(btn)
			_update_confirm_button(),
	)
	return btn


func _highlight_target_card(selected_btn: Button) -> void:
	for child in target_grid_container.get_children():
		if child is Button:
			child.modulate = Color(1.0, 1.0, 1.0, 1.0) if child == selected_btn else Color(0.5, 0.5, 0.5, 0.6)


func _update_confirm_button() -> void:
	if target_confirm_btn:
		target_confirm_btn.disabled = not is_instance_valid(_selected_target_cat)


func _execute_field_ability() -> void:
	if not is_instance_valid(_active_resource) or not is_instance_valid(_selected_target_cat):
		return

	var cost: int = _active_resource.energy_cost if "energy_cost" in _active_resource else 0
	if is_instance_valid(_active_cat):
		_active_cat.current_energy = max(0, _active_cat.current_energy - cost)

	if _active_resource is SpellData:
		var spell := _active_resource as SpellData
		if spell.effect_type == SpellData.EffectType.HEAL:
			var stat_key: String = spell.stat_scaling.to_lower() if not spell.stat_scaling.is_empty() else "intelligence"
			var caster_stat: int = CombatMath.cat_attribute(_active_cat, StringName(stat_key), 10) if is_instance_valid(_active_cat) else 10
			var rank: int = _active_cat.get_ability_rank(spell.spell_id) if is_instance_valid(_active_cat) and _active_cat.has_method("get_ability_rank") else 1
			var heal_amount: int = maxi(1, roundi(float(spell.calculate_potency(caster_stat)) * CombatMath.ability_rank_multiplier(rank)))
			_selected_target_cat.current_hp = min(_selected_target_cat.max_hp, _selected_target_cat.current_hp + heal_amount)
			if spell.spell_id == "sp_nano_repair" and _selected_target_cat.has_method("cure_persistent_statuses"):
				var cured_poison: Array[String] = _selected_target_cat.cure_persistent_statuses("ANTIDOTE")
				if not cured_poison.is_empty():
					_emit_toast("Cured %s on %s!" % [", ".join(cured_poison), _selected_target_cat.name], false)
			if spell.spell_id == "sp_stimulant_mist":
				var mp_gain: int = maxi(1, roundi(float(heal_amount) * 0.5))
				_selected_target_cat.current_energy = clampi(_selected_target_cat.current_energy + mp_gain, 0, _selected_target_cat.max_energy)
		elif spell.spell_id == "sp_cleanse" and _selected_target_cat.has_method("cure_persistent_statuses"):
			var cured: Array[String] = _selected_target_cat.cure_persistent_statuses("CLEANSE")
			if cured.is_empty():
				_emit_toast("%s has no ailments to cleanse." % _selected_target_cat.name, false)
			else:
				_emit_toast("Cleansed %s from %s!" % [", ".join(cured), _selected_target_cat.name], false)

		if is_instance_valid(AudioManager):
			AudioManager.play_spell_sound(spell.animation if not spell.animation.is_empty() else spell.spell_name)

	elif _active_resource is SkillData:
		var skill := _active_resource as SkillData
		if skill.effect_type == SkillData.EffectType.ENCHANT_EQUIPMENT or skill.skill_id == "sk_enchant_gear":
			_execute_enchant_gear(skill, _selected_target_cat)
		elif is_instance_valid(AudioManager):
			AudioManager.play_skill_sound(skill.skill_name)

	# Determine edge flash color based on element or skill type
	var flash_color := Color("46e689") # Default Healing / Life (Green)

	if "element" in _active_resource:
		match str(_active_resource.element).to_upper():
			"MAGIC", "ARCANE":
				flash_color = Color("9b59b6") # Arcane Magic (Purple)
			"LIFE", "HEAL":
				flash_color = Color("46e689") # Healing (Green)
			"FIRE", "PLASMA":
				flash_color = Color("ff5533") # Fire (Orange/Red)
			"LOCKPICK", "UTILITY", "DEX":
				flash_color = Color("f1c40f") # Lockpick / Utility (Gold)

	# Emit the edge flash + vitals signals so HUD & CharacterSheet stay in sync
	if is_instance_valid(SignalBus):
		SignalBus.edge_flash_requested.emit(flash_color, 0.4)
		if is_instance_valid(GameState) and GameState.current_party != null:
			var caster_slot: int = GameState.current_party.slots.find(_active_cat)
			if caster_slot >= 0 and is_instance_valid(_active_cat):
				SignalBus.character_mana_changed.emit(caster_slot, _active_cat.current_energy, _active_cat.max_energy)
			var target_slot: int = GameState.current_party.slots.find(_selected_target_cat)
			if target_slot >= 0 and is_instance_valid(_selected_target_cat):
				SignalBus.character_health_changed.emit(target_slot, _selected_target_cat.current_hp)
				SignalBus.character_mana_changed.emit(target_slot, _selected_target_cat.current_energy, _selected_target_cat.max_energy)

	_emit_field_action_log()
	_hide_popup()


func _emit_field_action_log() -> void:
	if get_tree().root.has_node("SignalBus"):
		var action_name: String = _active_resource.spell_name if _active_resource is SpellData else _active_resource.skill_name
		GameLogger.info("Casted %s on %s!" % [action_name.to_upper(), _selected_target_cat.name.to_upper()])


func _hide_popup() -> void:
	hide()
	if background_dimmer:
		background_dimmer.hide()
	if panel_container:
		panel_container.hide()
	_active_resource = null
	_active_cat = null
	_selected_target_cat = null


func _execute_craft_ammo(skill: SkillData) -> void:
	var cost: int = skill.energy_cost if "energy_cost" in skill else 0

	if is_instance_valid(_active_cat) and "current_energy" in _active_cat:
		if _active_cat.current_energy < cost:
			if get_tree().root.has_node("SignalBus"):
				GameLogger.info("%s does not have enough Energy!" % _active_cat.name)
			return
		_active_cat.current_energy -= cost

	if is_instance_valid(AudioManager):
		AudioManager.play_skill_sound(skill.skill_name)

	var ammo_item: ItemData = load("res://Data/Items/Consumables/IronArrow.tres") as ItemData if ResourceLoader.exists("res://Data/Items/Consumables/IronArrow.tres") else null

	if not is_instance_valid(ammo_item):
		ammo_item = ItemData.new()
		ammo_item.item_id = "itm_iron_arrow"
		ammo_item.item_name = "Iron Arrow"
		ammo_item.description = "Standard iron-tipped projectile for bows."
		ammo_item.item_type = ItemData.ItemType.EQUIPMENT
		ammo_item.equipment_slot = ItemData.EquipmentSlot.LEFT_HAND

	var amount: int = skill.effect_amount if ("effect_amount" in skill and skill.effect_amount > 0) else 10
	
	if "inventory" in GameState and is_instance_valid(GameState.inventory):
		GameState.inventory.add_item(ammo_item, amount)

	if get_tree().root.has_node("SignalBus"):
		GameLogger.info("%s fabricated %d x %s!" % [_active_cat.name.to_upper(), amount, ammo_item.item_name])

	_hide_popup()


## Crush one battle gem into gunpowder and refill Alchemy Flasks.
func _execute_flask_brew(skill: SkillData) -> void:
	var cost: int = skill.energy_cost if "energy_cost" in skill else 0
	if is_instance_valid(_active_cat) and "current_energy" in _active_cat:
		if _active_cat.current_energy < cost:
			GameLogger.info("%s does not have enough Energy!" % _active_cat.name)
			return

	var inv: Inventory = GameState.inventory if is_instance_valid(GameState) else null
	if not is_instance_valid(inv):
		GameLogger.info("No inventory — cannot crush gems.")
		return

	var gem: ItemData = null
	for stack: ItemData in inv.get_items():
		if is_instance_valid(stack) and stack.item_id.begins_with("gem_"):
			gem = stack
			break
	if not is_instance_valid(gem):
		GameLogger.info("%s has no battle gems to crush!" % (_active_cat.name if is_instance_valid(_active_cat) else "Maester"))
		return

	if is_instance_valid(_active_cat) and "current_energy" in _active_cat and cost > 0:
		_active_cat.current_energy -= cost

	var gem_name: String = gem.item_name
	inv.remove_item(gem, 1)

	var flask_path: String = "res://Data/Items/Equipment/WeapMaesterRegularPrimary.tres"
	var flask: ItemData = load(flask_path) as ItemData if ResourceLoader.exists(flask_path) else null
	if not is_instance_valid(flask):
		flask = ItemData.new()
		flask.item_id = "weap_maester_regular_primary"
		flask.item_name = "Alchemy Flasks"
		flask.item_type = ItemData.ItemType.WEAPON
		flask.equipment_slot = ItemData.EquipmentSlot.RIGHT_HAND
		flask.weapon_type = ItemData.WeaponType.RANGED

	var amount: int = skill.effect_amount if ("effect_amount" in skill and skill.effect_amount > 0) else 5
	inv.add_item(flask, amount)

	if is_instance_valid(AudioManager):
		AudioManager.play_skill_sound(skill.skill_name)
	GameLogger.info("%s crushed %s into gunpowder and brewed %d flasks!" % [
		_active_cat.name.to_upper() if is_instance_valid(_active_cat) else "MAESTER", gem_name, amount])
	_hide_popup()


func _try_execute_direct_skill(skill: SkillData) -> bool:
	if not is_instance_valid(skill):
		return false
	var sid: String = str(skill.skill_id)
	match sid:
		"sk_craft_ammo":
			_execute_craft_ammo(skill)
			return true
		"sk_flask_brew":
			_execute_flask_brew(skill)
			return true
		"sk_craft_throwable":
			_execute_craft_throwable(skill)
			return true
		"sk_alchemy":
			_execute_alchemy(skill)
			return true
		"sk_stealth_search":
			_execute_stealth_search(skill)
			return true
		"sk_lockpicking":
			_execute_lockpicking(skill)
			return true
	return false


func _spend_skill_energy(skill: SkillData) -> bool:
	var cost: int = skill.energy_cost if "energy_cost" in skill else 0
	if cost <= 0 or not is_instance_valid(_active_cat):
		return true
	if _active_cat.current_energy < cost:
		_emit_toast("%s does not have enough Energy!" % _active_cat.name, true)
		return false
	_active_cat.current_energy -= cost
	if is_instance_valid(SignalBus) and is_instance_valid(GameState) and GameState.current_party != null:
		var slot: int = GameState.current_party.slots.find(_active_cat)
		if slot >= 0:
			SignalBus.character_mana_changed.emit(slot, _active_cat.current_energy, _active_cat.max_energy)
	return true


func _emit_toast(msg: String, is_error: bool) -> void:
	GameLogger.info(msg)
	if is_instance_valid(SignalBus) and SignalBus.has_signal(&"show_toast"):
		SignalBus.show_toast.emit(msg, is_error)


func _execute_craft_throwable(skill: SkillData) -> void:
	if not _spend_skill_energy(skill):
		return
	var inv: Inventory = GameState.inventory if is_instance_valid(GameState) else null
	if not is_instance_valid(inv):
		return
	var rank: int = _active_cat.get_ability_rank(skill.skill_id) if is_instance_valid(_active_cat) else 1
	var item_path: String = "res://Data/Items/Equipment/WeapKunai.tres" if rank >= 2 else "res://Data/Items/Equipment/WeapThrowingKnife.tres"
	var crafted: ItemData = load(item_path) as ItemData if ResourceLoader.exists(item_path) else null
	if not is_instance_valid(crafted):
		return
	var amount: int = maxi(1, skill.effect_amount) + (rank - 1)
	crafted = crafted.duplicate() as ItemData
	crafted.crafted_throwable = true
	if inv.add_item(crafted, amount):
		if is_instance_valid(AudioManager):
			AudioManager.play_skill_sound(skill.skill_name)
		_emit_toast("%s crafted %d x %s!" % [_active_cat.name if is_instance_valid(_active_cat) else "Party", amount, crafted.item_name], false)
	else:
		_emit_toast("Inventory full — could not craft %s." % crafted.item_name, true)
	_hide_popup()


func _execute_alchemy(skill: SkillData) -> void:
	if not _spend_skill_energy(skill):
		return
	var inv: Inventory = GameState.inventory if is_instance_valid(GameState) else null
	if not is_instance_valid(inv):
		return
	var rank: int = _active_cat.get_ability_rank(skill.skill_id) if is_instance_valid(_active_cat) else 1
	var item_path: String = "res://Data/Items/Consumables/PotHp50.tres" if rank >= 3 else "res://Data/Items/Consumables/PotCatnip.tres"
	var brewed: ItemData = load(item_path) as ItemData if ResourceLoader.exists(item_path) else null
	if not is_instance_valid(brewed):
		return
	var amount: int = maxi(1, skill.effect_amount) + ((rank - 1) / 2)
	if inv.add_item(brewed, amount):
		if is_instance_valid(AudioManager):
			AudioManager.play_skill_sound(skill.skill_name)
		_emit_toast("%s brewed %d x %s!" % [_active_cat.name if is_instance_valid(_active_cat) else "Alchemist", amount, brewed.item_name], false)
	else:
		_emit_toast("Inventory full — could not brew %s." % brewed.item_name, true)
	_hide_popup()


## Permanently imbues a target character's equipped weapon (+ATK) or body armor (+DEF) once.
## Returns a user-facing result message (empty string on failure).
static func enchant_character_gear(target_cat: CatCharacter, bonus: int) -> String:
	if not is_instance_valid(target_cat) or bonus <= 0:
		return ""
	for slot_name: String in ["RIGHT_HAND", "BODY", "LEFT_HAND"]:
		var item: ItemData = target_cat.get_equipped_item(slot_name) as ItemData
		if not is_instance_valid(item):
			continue
		if "(Runed)" in item.item_name:
			continue
		if item.item_type not in [ItemData.ItemType.WEAPON, ItemData.ItemType.ARMOR, ItemData.ItemType.EQUIPMENT]:
			continue
		if CombatMath.is_ammo_item(item):
			continue
		var imbued: ItemData = item.duplicate(true) as ItemData
		imbued.item_name = "%s (Runed)" % imbued.item_name
		var stat_text: String = ""
		if imbued.is_weapon():
			imbued.attack_bonus += bonus
			stat_text = "+%d ATK" % bonus
		else:
			imbued.defense_bonus += bonus
			stat_text = "+%d DEF" % bonus
		target_cat.equipment[slot_name] = imbued
		target_cat._recalculate_equipment_stats()
		return "Imbued %s on %s (%s)!" % [imbued.item_name, target_cat.name, stat_text]
	return ""


func _execute_enchant_gear(skill: SkillData, target_cat: CatCharacter) -> void:
	if not is_instance_valid(target_cat):
		return
	var rank: int = _active_cat.get_ability_rank(skill.skill_id) if is_instance_valid(_active_cat) else 1
	var bonus: int = maxi(1, skill.effect_amount) + (rank - 1)
	var msg: String = enchant_character_gear(target_cat, bonus)
	if msg.is_empty():
		_emit_toast("%s has no un-enchanted weapon or armor equipped." % target_cat.name, true)
	else:
		if is_instance_valid(AudioManager):
			AudioManager.play_skill_sound(skill.skill_name)
		if is_instance_valid(GameState) and GameState.has_method("save_game"):
			GameState.save_game()
		_emit_toast(msg, false)


func _execute_stealth_search(skill: SkillData) -> void:
	if not _spend_skill_energy(skill):
		return
	var rank: int = _active_cat.get_ability_rank(skill.skill_id) if is_instance_valid(_active_cat) else 1
	var stealth_duration: float = 25.0 + float(rank) * 5.0
	if is_instance_valid(GameState) and GameState.has_method("lock_encounters"):
		GameState.lock_encounters(stealth_duration)

	var found: Array[String] = []
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if is_instance_valid(player) and "current_grid_pos" in player:
		var p_cell: Vector2i = player.get("current_grid_pos") as Vector2i
		for wall_node: Node in get_tree().get_nodes_in_group(&"secret_walls"):
			if is_instance_valid(wall_node) and not bool(wall_node.get("is_revealed")) and wall_node.has_method("get_grid_pos") and wall_node.has_method("reveal"):
				var w_cell: Vector2i = wall_node.call("get_grid_pos") as Vector2i
				if absi(w_cell.x - p_cell.x) + absi(w_cell.y - p_cell.y) <= 3:
					if bool(wall_node.call("reveal")):
						found.append("Secret Passage")
		for obj: Node in get_tree().get_nodes_in_group(&"dungeon_interactables"):
			if is_instance_valid(obj) and obj.has_method("get_grid_pos"):
				var o_cell: Vector2i = obj.call("get_grid_pos") as Vector2i
				var dist: int = absi(o_cell.x - p_cell.x) + absi(o_cell.y - p_cell.y)
				if dist <= 4:
					var label: String = str(obj.get("object_id")).capitalize() if "object_id" in obj else obj.name
					found.append("%s (%d tiles)" % [label, dist])

	if is_instance_valid(AudioManager):
		AudioManager.play_skill_sound(skill.skill_name)
	var scan_summary: String = (" Detected: " + ", ".join(found)) if not found.is_empty() else " No hidden objects nearby."
	_emit_toast("Silent Scan active (%ds stealth).%s" % [int(stealth_duration), scan_summary], false)
	_hide_popup()


func _execute_lockpicking(skill: SkillData) -> void:
	if not _spend_skill_energy(skill):
		return
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var target_obj: Node = null
	if is_instance_valid(player) and "current_grid_pos" in player:
		var p_cell: Vector2i = player.get("current_grid_pos") as Vector2i
		for obj: Node in get_tree().get_nodes_in_group(&"dungeon_interactables"):
			if not is_instance_valid(obj) or not ("is_locked" in obj) or not bool(obj.get("is_locked")):
				continue
			if obj.has_method("get_grid_pos"):
				var o_cell: Vector2i = obj.call("get_grid_pos") as Vector2i
				if absi(o_cell.x - p_cell.x) + absi(o_cell.y - p_cell.y) <= 2:
					target_obj = obj
					break

	if not is_instance_valid(target_obj):
		_emit_toast("No locked door or chest within reach.", true)
		_hide_popup()
		return

	var rank: int = _active_cat.get_ability_rank(skill.skill_id) if is_instance_valid(_active_cat) else 1
	var dex: int = CombatMath.cat_attribute(_active_cat, &"dexterity", 10) if is_instance_valid(_active_cat) else 10
	var chance: int = clampi(skill.accuracy + (dex - 10) * 2 + (rank - 1) * 5, 25, 100)
	if is_instance_valid(AudioManager):
		AudioManager.play_skill_sound(skill.skill_name)
	if randi_range(1, 100) <= chance:
		if target_obj.has_method("unlock"):
			target_obj.call("unlock")
		else:
			target_obj.set("is_locked", false)
		_emit_toast("%s picked the lock!" % (_active_cat.name if is_instance_valid(_active_cat) else "Party"), false)
	else:
		_emit_toast("%s failed to pick the lock (%d%% chance)." % [_active_cat.name if is_instance_valid(_active_cat) else "Party", chance], true)
	_hide_popup()
