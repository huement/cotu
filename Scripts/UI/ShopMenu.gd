# res://Scripts/UI/ShopMenu.gd
extends CanvasLayer
class_name ShopMenu

## Buy / sell shop UI driven by SignalBus.shop_requested.
## Supports VendingMachine nodes (per-item finite or unlimited stock, custom gold prices,
## persistent remaining stock), direct ShopStockEntry arrays, and legacy stock_paths.

const _ShopStockEntry := preload("res://Scripts/Resources/ShopStockEntry.gd")
const _VendingMachine := preload("res://Scripts/Environment/VendingMachine.gd")

const COLOR_TEXT: Color = Color(0.0, 1.0, 0.784, 1.0)
const COLOR_MUTED: Color = Color(0.45, 0.7, 0.65, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.85, 0.25, 1.0)
const COLOR_ERROR: Color = Color(1.0, 0.35, 0.35, 1.0)
const COLOR_SOLD_OUT: Color = Color(0.5, 0.52, 0.55, 1.0)
const SELL_RATIO: float = 0.5

const DEFAULT_STOCK: Array[String] = [
	"res://Data/Items/Consumables/PotHealthVial.tres",
	"res://Data/Items/Consumables/PotManaVial.tres",
	"res://Data/Items/Consumables/CatnipPotion.tres",
	"res://Data/Items/Consumables/PotGroupHp25.tres",
	"res://Data/Items/Consumables/PotAntidote.tres",
	"res://Data/Items/Consumables/PotBurnSalve.tres",
	"res://Data/Items/Consumables/PotPanacea.tres",
	"res://Data/Items/Consumables/ItemCampKit.tres",
	"res://Data/Items/Equipment/Broadsword.tres",
	"res://Data/Items/Equipment/IronBodyArmor.tres",
	"res://Data/Items/Equipment/Crossbow.tres",
	"res://Data/Items/Equipment/ElderStaff.tres",
	"res://Data/Items/Equipment/ArmorShieldBuckler.tres",
	"res://Data/Items/Equipment/ArmorShieldIron.tres",
	"res://Data/Items/Equipment/ArmorShieldRiot.tres",
]

@onready var overlay_panel: Control = %OverlayPanel as Control
@onready var title_label: Label = %TitleLabel as Label
@onready var subtitle_label: Label = %SubtitleLabel as Label
@onready var gold_label: Label = %GoldLabel as Label
@onready var buy_list: VBoxContainer = %BuyList as VBoxContainer
@onready var sell_list: VBoxContainer = %SellList as VBoxContainer
@onready var close_button: Button = %CloseButton as Button
@onready var buy_tab: Button = %BuyTab as Button
@onready var sell_tab: Button = %SellTab as Button
@onready var buy_scroll: ScrollContainer = %BuyScroll as ScrollContainer
@onready var sell_scroll: ScrollContainer = %SellScroll as ScrollContainer
@onready var detail_icon: TextureRect = %DetailIcon as TextureRect
@onready var detail_name: Label = %DetailName as Label
@onready var detail_stats: Label = %DetailStats as Label
@onready var detail_owned: Label = %DetailOwned as Label
@onready var detail_desc: Label = %DetailDesc as Label

## Active normalized catalog rows: [{ "item": ItemData, "price": int, "stock": int, "slot_index": int }]
## stock == -1 means unlimited.
var _catalog: Array[Dictionary] = []
var _active_machine: _VendingMachine = null
var _allow_selling: bool = true
var _sell_ratio: float = SELL_RATIO
var _was_paused: bool = false
var _mode: String = "buy"
var _inspected_item: ItemData = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if is_instance_valid(overlay_panel):
		overlay_panel.visible = false
		KeyboardModal.attach(overlay_panel, _on_close_pressed)

	if is_instance_valid(close_button) and not close_button.pressed.is_connected(_on_close_pressed):
		close_button.pressed.connect(_on_close_pressed)
	if is_instance_valid(buy_tab) and not buy_tab.pressed.is_connected(_show_buy):
		buy_tab.pressed.connect(_show_buy)
	if is_instance_valid(sell_tab) and not sell_tab.pressed.is_connected(_show_sell):
		sell_tab.pressed.connect(_show_sell)

	var sb: Node = SignalBus
	if is_instance_valid(sb) and sb.has_signal(&"shop_requested"):
		if not sb.shop_requested.is_connected(_on_shop_requested):
			sb.shop_requested.connect(_on_shop_requested)
	# Safety net: never leave the paused shop over a battle that started anyway.
	if is_instance_valid(sb) and sb.has_signal(&"combat_started"):
		sb.combat_started.connect(func(_a: Variant, _b: Array, _c: String) -> void:
			if visible:
				close())
	if is_instance_valid(sb) and sb.has_signal(&"party_gold_changed"):
		if not sb.party_gold_changed.is_connected(_on_gold_changed):
			sb.party_gold_changed.connect(_on_gold_changed)


func _on_shop_requested(data: Dictionary = {}) -> void:
	open(data)


func open(data: Dictionary = {}) -> void:
	_active_machine = data.get("vending_machine", null) as _VendingMachine
	_allow_selling = bool(data.get("allow_selling", true))
	_sell_ratio = clampf(float(data.get("sell_ratio", SELL_RATIO)), 0.05, 1.0)
	_inspected_item = null

	if is_instance_valid(title_label):
		var default_title: String = _active_machine.machine_name if is_instance_valid(_active_machine) else "VENDING MACHINE"
		title_label.text = str(data.get("title", default_title))

	if is_instance_valid(subtitle_label):
		var default_sub: String = _active_machine.greeting_text if is_instance_valid(_active_machine) else ""
		var sub_text: String = str(data.get("subtitle", default_sub)).strip_edges()
		subtitle_label.text = sub_text
		subtitle_label.visible = not sub_text.is_empty()

	if is_instance_valid(sell_tab):
		sell_tab.visible = _allow_selling

	_load_stock(data)
	_refresh_gold()
	_show_buy()

	if not visible:
		_was_paused = get_tree().paused
	get_tree().paused = true
	visible = true
	if is_instance_valid(overlay_panel):
		overlay_panel.visible = true
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-press")


func close() -> void:
	visible = false
	if is_instance_valid(overlay_panel):
		overlay_panel.visible = false
	_active_machine = null
	get_tree().paused = _was_paused


func _on_close_pressed() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-confirm")
	close()


func _on_gold_changed(_new_total: int, _amount_changed: int) -> void:
	if visible:
		_refresh_gold()


func _refresh_gold() -> void:
	if is_instance_valid(gold_label):
		gold_label.text = "GOLD: %d G" % GameState.party_gold


func _load_stock(data: Dictionary) -> void:
	_catalog.clear()

	# 1. VendingMachine with per-slot ShopStockEntry resources + live remaining stock
	if is_instance_valid(_active_machine):
		for i: int in range(_active_machine.stock_entries.size()):
			var entry: _ShopStockEntry = _active_machine.stock_entries[i]
			if not is_instance_valid(entry) or not is_instance_valid(entry.item):
				continue
			_catalog.append({
				"item": entry.item,
				"price": entry.get_price(),
				"stock": _active_machine.get_remaining_stock(i),
				"slot_index": i,
			})
		return

	# 2. Direct array of ShopStockEntry resources passed in data["entries"]
	if data.has("entries") and data["entries"] is Array:
		var entries_arr: Array = data["entries"] as Array
		for i: int in range(entries_arr.size()):
			var entry: _ShopStockEntry = entries_arr[i] as _ShopStockEntry
			if not is_instance_valid(entry) or not is_instance_valid(entry.item):
				continue
			_catalog.append({
				"item": entry.item,
				"price": entry.get_price(),
				"stock": entry.stock,
				"slot_index": i,
			})
		return

	# 3. Legacy stock_paths (Quartermaster / DEFAULT_STOCK): unlimited stock, credit_value price
	var paths: Array = data.get("stock_paths", DEFAULT_STOCK) as Array
	for i: int in range(paths.size()):
		var path: String = str(paths[i])
		if path.is_empty() or not ResourceLoader.exists(path):
			continue
		var item: ItemData = load(path) as ItemData
		if is_instance_valid(item):
			_catalog.append({
				"item": item,
				"price": maxi(1, item.credit_value),
				"stock": -1,
				"slot_index": i,
			})


func _show_buy() -> void:
	_mode = "buy"
	if is_instance_valid(buy_scroll):
		buy_scroll.visible = true
	if is_instance_valid(sell_scroll):
		sell_scroll.visible = false
	_rebuild_buy_list()
	_style_tabs()


func _show_sell() -> void:
	if not _allow_selling:
		return
	_mode = "sell"
	if is_instance_valid(buy_scroll):
		buy_scroll.visible = false
	if is_instance_valid(sell_scroll):
		sell_scroll.visible = true
	_rebuild_sell_list()
	_style_tabs()


func _style_tabs() -> void:
	if is_instance_valid(buy_tab):
		buy_tab.modulate = COLOR_TEXT if _mode == "buy" else COLOR_MUTED
	if is_instance_valid(sell_tab):
		sell_tab.modulate = COLOR_TEXT if _mode == "sell" else COLOR_MUTED


func _rebuild_buy_list() -> void:
	_clear_children(buy_list)
	var first_item: ItemData = null

	for idx: int in range(_catalog.size()):
		var row_data: Dictionary = _catalog[idx]
		var item: ItemData = row_data["item"] as ItemData
		if not is_instance_valid(item):
			continue
		if first_item == null:
			first_item = item

		var price: int = int(row_data["price"])
		var stock: int = _get_live_stock(idx)
		var is_sold_out: bool = stock == 0
		var stock_text: String = "∞" if stock < 0 else ("SOLD OUT" if is_sold_out else "x%d" % stock)
		var action_text: String = "OUT" if is_sold_out else "BUY"

		var row: PanelContainer = _make_row(item, item.item_name, stock_text, "%d G" % price, action_text, is_sold_out)
		var btn: Button = row.find_child("ActionButton", true, false) as Button
		if is_instance_valid(btn):
			btn.pressed.connect(_buy_catalog_index.bind(idx))
			if is_sold_out:
				btn.disabled = true
				btn.modulate = COLOR_SOLD_OUT
			elif GameState.party_gold < price:
				btn.disabled = true
				btn.modulate = COLOR_ERROR
		buy_list.add_child(row)

	if buy_list.get_child_count() == 0:
		var empty: Label = Label.new()
		empty.text = "This vending machine is empty."
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_theme_color_override("font_color", COLOR_MUTED)
		buy_list.add_child(empty)
		_show_item_details(null)
	elif is_instance_valid(_inspected_item):
		_show_item_details(_inspected_item)
	else:
		_show_item_details(first_item)


func _rebuild_sell_list() -> void:
	_clear_children(sell_list)
	var inv: Inventory = GameState.inventory as Inventory
	if not is_instance_valid(inv):
		_show_item_details(null)
		return

	var first_item: ItemData = null
	for item: ItemData in inv.get_items():
		# A Maester brews flasks for free, so selling them would be endless gold.
		if not is_instance_valid(item) or item.credit_value <= 0 or FlaskBrewing.is_flask(item):
			continue
		if first_item == null:
			first_item = item
		var price: int = maxi(1, int(round(float(item.credit_value) * _sell_ratio)))
		var stock_text: String = "x%d" % maxi(1, item.quantity)
		var row: PanelContainer = _make_row(item, item.item_name, stock_text, "+%d G" % price, "SELL", false)
		var btn: Button = row.find_child("ActionButton", true, false) as Button
		if is_instance_valid(btn):
			btn.pressed.connect(_sell_item.bind(item, price))
		sell_list.add_child(row)

	if sell_list.get_child_count() == 0:
		var empty: Label = Label.new()
		empty.text = "Nothing in your pack to sell."
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_theme_color_override("font_color", COLOR_MUTED)
		sell_list.add_child(empty)
		_show_item_details(null)
	else:
		_show_item_details(first_item)


func _make_row(item: ItemData, name_text: String, stock_text: String, price_text: String, action_text: String, is_sold_out: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.1, 0.125, 0.65) if not is_sold_out else Color(0.04, 0.05, 0.06, 0.45)
	style.border_color = Color(0.0, 0.55, 0.48, 0.35) if not is_sold_out else Color(0.3, 0.32, 0.35, 0.3)
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_entered.connect(_show_item_details.bind(item))

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 4)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(28, 28)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.texture = item.icon
	if is_sold_out:
		icon_rect.modulate = Color(0.45, 0.45, 0.45, 0.7)
	row.add_child(icon_rect)

	var name_label := Label.new()
	name_label.text = name_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_color_override("font_color", COLOR_SOLD_OUT if is_sold_out else COLOR_TEXT)
	row.add_child(name_label)

	var stock_label := Label.new()
	stock_label.text = stock_text
	stock_label.custom_minimum_size = Vector2(72, 0)
	stock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stock_label.add_theme_color_override("font_color", COLOR_ERROR if is_sold_out else COLOR_MUTED)
	row.add_child(stock_label)

	var price_label := Label.new()
	price_label.text = price_text
	price_label.custom_minimum_size = Vector2(76, 0)
	price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price_label.add_theme_color_override("font_color", COLOR_SOLD_OUT if is_sold_out else COLOR_GOLD)
	row.add_child(price_label)

	var btn := Button.new()
	btn.name = "ActionButton"
	btn.text = action_text
	btn.custom_minimum_size = Vector2(72, 28)
	btn.focus_entered.connect(_show_item_details.bind(item))
	row.add_child(btn)

	return panel


func _show_item_details(item: ItemData) -> void:
	_inspected_item = item
	if not is_instance_valid(detail_name):
		return
	if not is_instance_valid(item):
		if is_instance_valid(detail_icon):
			detail_icon.texture = null
		detail_name.text = "No item selected"
		if is_instance_valid(detail_stats):
			detail_stats.text = ""
		if is_instance_valid(detail_owned):
			detail_owned.text = ""
		if is_instance_valid(detail_desc):
			detail_desc.text = ""
		return

	if is_instance_valid(detail_icon):
		detail_icon.texture = item.icon
	detail_name.text = item.item_name
	if is_instance_valid(detail_stats):
		detail_stats.text = _format_item_summary(item)
	if is_instance_valid(detail_owned):
		var inv: Inventory = GameState.inventory as Inventory
		var owned: int = inv.get_item_count(item) if is_instance_valid(inv) else 0
		detail_owned.text = "In Bag: %d" % owned
	if is_instance_valid(detail_desc):
		detail_desc.text = item.description if not item.description.is_empty() else "No description available."


func _format_item_summary(item: ItemData) -> String:
	var parts: Array[String] = []
	var heal: int = maxi(item.heal_amount, item.health_restore)
	if heal == 0 and item.stat_effect.has("heal"):
		heal = int(item.stat_effect["heal"])
	var energy: int = maxi(item.energy_restore, item.mana_restore)
	if energy == 0 and item.stat_effect.has("energy"):
		energy = int(item.stat_effect["energy"])
	if heal > 0:
		parts.append("HP +%d" % heal)
	if energy > 0:
		parts.append("EN +%d" % energy)
	if item.attack_bonus != 0:
		parts.append("ATK %+d" % item.attack_bonus)
	if item.defense_bonus != 0:
		parts.append("DEF %+d" % item.defense_bonus)
	if item.speed_bonus != 0:
		parts.append("SPD %+d" % item.speed_bonus)
	if item.evasion_bonus != 0:
		parts.append("EVA %+d" % item.evasion_bonus)
	if item.is_throwable:
		parts.append("THROWABLE")
	if parts.is_empty():
		match item.item_type:
			ItemData.ItemType.POTION:
				parts.append("Potion")
			ItemData.ItemType.CONSUMABLE:
				parts.append("Consumable")
			ItemData.ItemType.WEAPON:
				parts.append("Weapon")
			ItemData.ItemType.ARMOR:
				parts.append("Armor")
			ItemData.ItemType.EQUIPMENT:
				parts.append("Equipment")
			ItemData.ItemType.QUEST:
				parts.append("Key Item")
			_:
				parts.append("Loot / Misc")
	return " | ".join(parts)


func _get_live_stock(catalog_idx: int) -> int:
	if catalog_idx < 0 or catalog_idx >= _catalog.size():
		return 0
	var row_data: Dictionary = _catalog[catalog_idx]
	if is_instance_valid(_active_machine):
		var slot_idx: int = int(row_data.get("slot_index", catalog_idx))
		return _active_machine.get_remaining_stock(slot_idx)
	return int(row_data.get("stock", -1))


func _buy_catalog_index(catalog_idx: int) -> void:
	if catalog_idx < 0 or catalog_idx >= _catalog.size():
		return
	var row_data: Dictionary = _catalog[catalog_idx]
	var item: ItemData = row_data["item"] as ItemData
	var price: int = int(row_data["price"])
	var slot_idx: int = int(row_data.get("slot_index", catalog_idx))
	if not is_instance_valid(item):
		return

	var live_stock: int = _get_live_stock(catalog_idx)
	if live_stock == 0:
		if is_instance_valid(SignalBus):
			SignalBus.show_toast.emit("%s is sold out." % item.item_name, true)
		_rebuild_buy_list()
		return

	if not GameState.spend_gold(price):
		if is_instance_valid(SignalBus):
			SignalBus.show_toast.emit("Not enough gold.", true)
		_rebuild_buy_list()
		return

	# Deduct stock from the vending machine first so we can cleanly refund on full inventory
	if is_instance_valid(_active_machine):
		if not _active_machine.consume_stock(slot_idx, 1):
			GameState.add_gold(price)
			_rebuild_buy_list()
			return

	var single_copy: ItemData = item.duplicate() as ItemData
	single_copy.quantity = 1
	var inv: Inventory = GameState.inventory as Inventory
	if not is_instance_valid(inv) or not inv.add_item(single_copy, 1):
		GameState.add_gold(price) # refund gold
		if is_instance_valid(_active_machine):
			_active_machine.refund_stock(slot_idx, 1) # refund stock
		if is_instance_valid(SignalBus):
			SignalBus.show_toast.emit("Inventory full.", true)
		_rebuild_buy_list()
		return

	if not is_instance_valid(_active_machine) and live_stock > 0:
		row_data["stock"] = live_stock - 1

	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-confirm")
	if is_instance_valid(SignalBus):
		SignalBus.show_toast.emit("Bought %s (-%d G)" % [item.item_name, price], false)
	if GameState.session_active and GameState.has_method("save_game"):
		GameState.save_game()
	_inspected_item = item
	_refresh_gold()
	_rebuild_buy_list()


func _sell_item(item: ItemData, price: int) -> void:
	var inv: Inventory = GameState.inventory as Inventory
	if not is_instance_valid(inv):
		return
	if not inv.remove_item(item, 1):
		return
	GameState.add_gold(price)
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-confirm")
	if is_instance_valid(SignalBus):
		SignalBus.show_toast.emit("Sold %s (+%d G)" % [item.item_name, price], false)
	if GameState.session_active and GameState.has_method("save_game"):
		GameState.save_game()
	_refresh_gold()
	_rebuild_sell_list()


func _clear_children(node: Node) -> void:
	if not is_instance_valid(node):
		return
	for child: Node in node.get_children():
		child.queue_free()
