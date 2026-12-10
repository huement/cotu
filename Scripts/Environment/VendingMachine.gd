# res://Scripts/Environment/VendingMachine.gd
class_name VendingMachine
extends DungeonInteractable

const _ShopStockEntry := preload("res://Scripts/Resources/ShopStockEntry.gd")

## Interactive vending machine shop. Works like DungeonChest in the Inspector:
## add ShopStockEntry resources to `stock_entries`, drag any ItemData (potions,
## equipment, or loot) into each entry, set its stock count (-1 = unlimited),
## and optionally override its gold price. Remaining stock persists per save.

@export_group("Vending Machine")
## Header title shown at the top of the shop menu.
@export var machine_name: String = "VENDING MACHINE"

## Optional short line shown under the header inside the shop menu.
@export_multiline var greeting_text: String = "Select an item to dispense."

## Products stocked in this machine. Each entry holds an ItemData, stock count, and optional price.
@export var stock_entries: Array[_ShopStockEntry] = []

## If true, the party can also sell items & loot back to this machine for gold.
@export var allow_selling: bool = true

## Fraction of an item's credit_value paid when selling back to this machine.
@export_range(0.1, 1.0, 0.05) var sell_price_ratio: float = 0.5

## Live remaining stock counts aligned 1:1 with `stock_entries` (-1 = unlimited).
var _remaining_stock: Array[int] = []
var _stock_initialized: bool = false


func _ready() -> void:
	super._ready()
	_ensure_stock_initialized()
	_load_saved_state()


## Ensures `_remaining_stock` mirrors `stock_entries` even before `_ready()` (e.g. in tests).
func _ensure_stock_initialized() -> void:
	if _stock_initialized and _remaining_stock.size() == stock_entries.size():
		return
	_remaining_stock.clear()
	for entry: _ShopStockEntry in stock_entries:
		if is_instance_valid(entry):
			_remaining_stock.append(entry.stock)
		else:
			_remaining_stock.append(0)
	_stock_initialized = true


## Restores remaining stock counts from GameState.environment_states.
func _load_saved_state() -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState") if is_inside_tree() else null
	if not is_instance_valid(gs) or not gs.has_method("get_object_state"):
		return

	var map_id: String = _get_current_map_id()
	var state: Dictionary = gs.get_object_state(map_id, object_id) as Dictionary
	if not state.has("stock_remaining"):
		return

	var saved_map: Variant = state["stock_remaining"]
	if not (saved_map is Dictionary):
		return
	var saved_dict: Dictionary = saved_map as Dictionary

	_ensure_stock_initialized()
	for i: int in range(stock_entries.size()):
		var entry: _ShopStockEntry = stock_entries[i]
		if not is_instance_valid(entry) or entry.is_unlimited():
			continue
		var key: String = entry.get_slot_key(i)
		if saved_dict.has(key):
			_remaining_stock[i] = maxi(0, int(saved_dict[key]))


## Saves current finite stock counts into GameState.environment_states.
func _save_stock_state() -> void:
	if not is_inside_tree():
		return
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if not is_instance_valid(gs) or not gs.has_method("set_object_state_flag"):
		return

	var saved_dict: Dictionary = {}
	for i: int in range(stock_entries.size()):
		var entry: _ShopStockEntry = stock_entries[i]
		if not is_instance_valid(entry) or entry.is_unlimited():
			continue
		var key: String = entry.get_slot_key(i)
		saved_dict[key] = _remaining_stock[i]

	var map_id: String = _get_current_map_id()
	gs.set_object_state_flag(map_id, object_id, "stock_remaining", saved_dict)


## Triggered when the player interacts with this vending machine.
func interact(_player: Node3D) -> void:
	_ensure_stock_initialized()
	if is_instance_valid(SignalBus) and SignalBus.has_signal(&"shop_requested"):
		SignalBus.shop_requested.emit(build_shop_payload())


## Builds the payload dictionary passed to SignalBus.shop_requested.
func build_shop_payload() -> Dictionary:
	_ensure_stock_initialized()
	return {
		"title": machine_name,
		"subtitle": greeting_text,
		"vending_machine": self,
		"allow_selling": allow_selling,
		"sell_ratio": sell_price_ratio,
	}


## Returns remaining stock for slot `index` (-1 = unlimited, 0 = sold out).
func get_remaining_stock(index: int) -> int:
	_ensure_stock_initialized()
	if index < 0 or index >= _remaining_stock.size():
		return 0
	return _remaining_stock[index]


## Returns true if slot `index` has a valid item and at least `amount` in stock.
func can_purchase(index: int, amount: int = 1) -> bool:
	_ensure_stock_initialized()
	if amount <= 0 or index < 0 or index >= stock_entries.size():
		return false
	var entry: _ShopStockEntry = stock_entries[index]
	if not is_instance_valid(entry) or not is_instance_valid(entry.item):
		return false
	var remaining: int = _remaining_stock[index]
	return remaining < 0 or remaining >= amount


## Consumes `amount` from slot `index` and persists the updated stock.
## Unlimited slots (-1) always succeed without changing stock.
func consume_stock(index: int, amount: int = 1) -> bool:
	if not can_purchase(index, amount):
		return false
	if _remaining_stock[index] >= 0:
		_remaining_stock[index] = maxi(0, _remaining_stock[index] - amount)
		_save_stock_state()
	return true


## Restores `amount` back into slot `index` (used for refunds if inventory is full).
func refund_stock(index: int, amount: int = 1) -> void:
	_ensure_stock_initialized()
	if amount <= 0 or index < 0 or index >= _remaining_stock.size():
		return
	if _remaining_stock[index] >= 0:
		_remaining_stock[index] += amount
		_save_stock_state()


## Resets every slot back to its Inspector-configured stock count.
func restock_all() -> void:
	_stock_initialized = false
	_ensure_stock_initialized()
	_save_stock_state()
