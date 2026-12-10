# res://Scripts/Resources/ShopStockEntry.gd
class_name ShopStockEntry
extends Resource

## One product slot inside a VendingMachine (or any shop).
## Drag any ItemData (.tres from Data/Items/Consumables, Equipment, or Loot) into `item`,
## choose how many the machine stocks (-1 = unlimited), and optionally override its gold price.

## Any ItemData resource: potions, consumables, weapons, armor, or loot.
@export var item: ItemData = null

## Quantity available in this machine. Set to -1 for unlimited stock, 0 for sold out.
@export_range(-1, 999, 1) var stock: int = 5

## Optional custom gold cost. Leave at 0 to automatically use the item's `credit_value` (min 1).
@export_range(0, 999999, 1) var price_override: int = 0


## Resolves the unit buy price in gold for this entry.
func get_price() -> int:
	if price_override > 0:
		return price_override
	if is_instance_valid(item):
		return maxi(1, item.credit_value)
	return 1


## True when stock is unlimited (-1).
func is_unlimited() -> bool:
	return stock < 0


## Stable key used to persist remaining stock in GameState.environment_states.
func get_slot_key(index: int) -> String:
	var id_part: String = ""
	if is_instance_valid(item):
		id_part = item.item_id if not item.item_id.is_empty() else item.item_name
	return "%d:%s" % [index, id_part]
