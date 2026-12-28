# res://Scripts/UI/character_inventory_grid.gd
extends VBoxContainer
class_name CharacterInventoryGrid

## What the grid lists (the touch character sheet has buttons for these; desktop shows ALL).
enum Filter { ALL, GEAR, CONSUMABLES }

## 12 columns show a full 48 slot pack as 12 x 4 without scrolling.
const COLUMNS: int = 12
const SLOT_GAP: int = 4
## Touch layout (phones): fewer, bigger slots so they are easy to hit with a finger.
const TOUCH_COLUMNS: int = 5
const TOUCH_SLOT_GAP: int = 8
## Slots may shrink to this share of the full width size if that avoids scrolling.
const MIN_FIT_SHRINK: float = 0.8
const MIN_SLOT_SIDE: float = 32.0
const SCROLL_BAR_WIDTH: float = 10.0

@onready var grid_container: GridContainer = %GridContainer as GridContainer
@onready var scroll_container: ScrollContainer = %ScrollContainer as ScrollContainer

var filter: Filter = Filter.ALL
var touch_layout: bool = false

var _connected_inventory: Inventory = null


func _ready() -> void:
	_apply_columns()
	scroll_container.resized.connect(_fit_slots)


func _apply_columns() -> void:
	var gap: int = TOUCH_SLOT_GAP if touch_layout else SLOT_GAP
	grid_container.columns = TOUCH_COLUMNS if touch_layout else COLUMNS
	grid_container.add_theme_constant_override("h_separation", gap)
	grid_container.add_theme_constant_override("v_separation", gap)


## Makes every slot a square that fills the width, or slightly smaller if then no scrolling is needed.
func _fit_slots() -> void:
	var slots: Array[InventorySlot] = []
	for child: Node in grid_container.get_children():
		if child is InventorySlot and not child.is_queued_for_deletion():
			slots.append(child as InventorySlot)
	var side: float = slot_side(scroll_container.size, slots.size(), grid_container.columns,
			TOUCH_SLOT_GAP if touch_layout else SLOT_GAP)
	for slot: InventorySlot in slots:
		slot.set_side(side)


static func slot_side(area: Vector2, slot_count: int, columns: int, gap: int) -> float:
	var rows: int = ceili(float(slot_count) / float(columns))
	var gaps: Vector2 = Vector2(gap * (columns - 1), gap * maxi(0, rows - 1))
	var side: float = floorf((area.x - gaps.x) / float(columns))
	if rows > 0 and side * rows + gaps.y > area.y:
		var fit: float = floorf((area.y - gaps.y) / float(rows))
		if fit >= side * MIN_FIT_SHRINK:
			side = fit
		else:
			side = floorf((area.x - SCROLL_BAR_WIDTH - gaps.x) / float(columns))
	return maxf(MIN_SLOT_SIDE, side)


## Switched on by CharacterSheetMobile while the phone layout is active.
func set_touch_layout(on: bool) -> void:
	if touch_layout == on:
		return
	touch_layout = on
	if not on:
		filter = Filter.ALL
	_apply_columns()
	_render_grid()


func set_filter(value: Filter) -> void:
	if filter == value:
		return
	filter = value
	_render_grid()


func _matches_filter(item: ItemData) -> bool:
	match filter:
		Filter.GEAR:
			return item.equipment_slot != ItemData.EquipmentSlot.NONE \
				or item.item_type in [ItemData.ItemType.WEAPON, ItemData.ItemType.ARMOR, ItemData.ItemType.EQUIPMENT]
		Filter.CONSUMABLES:
			return item.is_consumable or item.is_throwable \
				or item.item_type in [ItemData.ItemType.POTION, ItemData.ItemType.CONSUMABLE]
	return true


func display_inventory(inventory: Inventory) -> void:
	if not grid_container:
		push_error("CharacterInventoryGrid: %GridContainer reference is missing!")
		return

	if is_instance_valid(_connected_inventory):
		if _connected_inventory.item_added.is_connected(_on_inventory_changed):
			_connected_inventory.item_added.disconnect(_on_inventory_changed)
		if _connected_inventory.item_removed.is_connected(_on_inventory_changed):
			_connected_inventory.item_removed.disconnect(_on_inventory_changed)

	_connected_inventory = inventory

	if is_instance_valid(_connected_inventory):
		_connected_inventory.item_added.connect(_on_inventory_changed)
		_connected_inventory.item_removed.connect(_on_inventory_changed)

	_render_grid()


func _on_inventory_changed(_item: ItemData) -> void:
	_render_grid()


func _render_grid() -> void:
	if not grid_container:
		return

	for child: Node in grid_container.get_children():
		grid_container.remove_child(child)
		child.queue_free()

	var item_list: Array[ItemData] = []
	var max_capacity: int = 24

	if is_instance_valid(_connected_inventory):
		item_list = _connected_inventory.get_items()
		max_capacity = _connected_inventory.max_slots

	# Stacks get one slot each (they are already limited to Inventory.MAX_STACK).
	# Gear is stored one piece per entry, so identical pieces share a slot with a count.
	var unique_items: Array[ItemData] = []
	var item_counts: Dictionary = {}

	for item in item_list:
		if not is_instance_valid(item) or not _matches_filter(item):
			continue

		var existing: ItemData = null
		var is_stack: bool = _connected_inventory.is_stackable(item)
		for u: ItemData in unique_items:
			if is_stack:
				break
			if not item.item_id.is_empty() and u.item_id == item.item_id:
				existing = u
				break
			elif u.item_name == item.item_name:
				existing = u
				break

		# Count real stack quantities, not entries
		var qty: int = maxi(1, item.quantity)
		if existing != null:
			item_counts[existing] += qty
		else:
			unique_items.append(item)
			item_counts[item] = qty

	# 1. Render occupied slots with icons and quantity badges
	for i in range(unique_items.size()):
		var item: ItemData = unique_items[i]
		var count: int = item_counts.get(item, 1)
		var original_idx: int = item_list.find(item)
		_create_slot_button(item, original_idx, count)

	# 2. Draw empty placeholder slots (a filtered list only pads out its last row)
	var empty_slots: int = max(0, max_capacity - unique_items.size())
	if filter != Filter.ALL:
		var columns: int = maxi(1, grid_container.columns)
		empty_slots = (columns - unique_items.size() % columns) % columns
	for _i: int in range(empty_slots):
		var empty_slot: InventorySlot = InventorySlot.new()
		empty_slot.disabled = true
		grid_container.add_child(empty_slot)
	_fit_slots()


func _create_slot_button(item: ItemData, slot_idx: int, count: int = 1) -> void:
	var slot: InventorySlot = InventorySlot.new()
	slot.show_item(item, count, touch_layout)
	slot.tooltip_text = "%s (x%d)\n%s" % [item.item_name, count, item.description]
	slot.pressed.connect(func() -> void:
		AudioManager.play_ui_sound("hud-button-press")
		SignalBus.popup_requested.emit("ITEM_ACTIONS", {
			"item": item,
			"index": slot_idx,
			"count": count,
			"character": GameState.get_active_cat()
		})
	)
	grid_container.add_child(slot)
