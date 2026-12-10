# res://tests/environment/test_vending_machine.gd
extends GutTest

const _ShopStockEntry := preload("res://Scripts/Resources/ShopStockEntry.gd")
const _VendingMachine := preload("res://Scripts/Environment/VendingMachine.gd")
const VENDING_SCENE: PackedScene = preload("res://Scenes/Objects/VendingMachine.tscn")
const SHOP_MENU_SCENE: PackedScene = preload("res://Scenes/UI/ShopMenu.tscn")
const HP_VIAL_PATH: String = "res://Data/Items/Consumables/PotHealthVial.tres"
const LOOT_GEM_PATH: String = "res://Data/Items/Loot/GemDataQuartz.tres"

var _saved_gold: int = 0
var _saved_env_states: Dictionary = {}
var _saved_inventory: Inventory = null


func before_each() -> void:
	_saved_gold = GameState.party_gold
	_saved_env_states = GameState.environment_states.duplicate(true)
	_saved_inventory = GameState.inventory
	GameState.inventory = Inventory.new()
	GameState.party_gold = 500
	GameState.environment_states = {}


func after_each() -> void:
	GameState.party_gold = _saved_gold
	GameState.environment_states = _saved_env_states
	GameState.inventory = _saved_inventory
	get_tree().paused = false


func test_stock_entry_price_resolution() -> void:
	var potion: ItemData = load(HP_VIAL_PATH) as ItemData
	assert_not_null(potion)

	var entry := _ShopStockEntry.new()
	entry.item = potion
	entry.stock = 3
	entry.price_override = 0
	assert_eq(entry.get_price(), maxi(1, potion.credit_value))
	assert_false(entry.is_unlimited())

	entry.price_override = 75
	assert_eq(entry.get_price(), 75)

	entry.stock = -1
	assert_true(entry.is_unlimited())


func test_vending_machine_scene_has_default_potion_stock() -> void:
	var vm: _VendingMachine = VENDING_SCENE.instantiate() as _VendingMachine
	assert_not_null(vm)
	add_child_autofree(vm)

	assert_gt(vm.stock_entries.size(), 0)
	assert_true(vm.is_in_group(&"dungeon_interactables"))
	assert_true(vm.can_purchase(0))
	assert_gt(vm.get_remaining_stock(0), 0)


func test_vending_machine_finite_and_unlimited_stock_and_loot_items() -> void:
	var potion: ItemData = load(HP_VIAL_PATH) as ItemData
	var loot_gem: ItemData = load(LOOT_GEM_PATH) as ItemData
	assert_not_null(potion)
	assert_not_null(loot_gem)

	var e_finite := _ShopStockEntry.new()
	e_finite.item = potion
	e_finite.stock = 2
	e_finite.price_override = 40

	var e_unlimited := _ShopStockEntry.new()
	e_unlimited.item = loot_gem
	e_unlimited.stock = -1
	e_unlimited.price_override = 0

	var vm := _VendingMachine.new()
	vm.object_id = "test_vm_stock"
	vm.stock_entries = [e_finite, e_unlimited]
	add_child_autofree(vm)

	assert_eq(vm.get_remaining_stock(0), 2)
	assert_eq(vm.get_remaining_stock(1), -1)

	# Finite stock decrements to 0 then blocks purchase
	assert_true(vm.consume_stock(0, 1))
	assert_eq(vm.get_remaining_stock(0), 1)
	assert_true(vm.consume_stock(0, 1))
	assert_eq(vm.get_remaining_stock(0), 0)
	assert_false(vm.can_purchase(0))
	assert_false(vm.consume_stock(0, 1))

	# Unlimited loot item stays -1
	assert_true(vm.consume_stock(1, 1))
	assert_eq(vm.get_remaining_stock(1), -1)
	assert_true(vm.can_purchase(1))

	# New instance with same object_id restores saved finite stock (0)
	var vm_reloaded := _VendingMachine.new()
	vm_reloaded.object_id = "test_vm_stock"
	vm_reloaded.stock_entries = [e_finite, e_unlimited]
	add_child_autofree(vm_reloaded)
	assert_eq(vm_reloaded.get_remaining_stock(0), 0)
	assert_eq(vm_reloaded.get_remaining_stock(1), -1)


func test_shop_menu_buys_from_vending_machine_and_sells_back() -> void:
	var potion: ItemData = load(HP_VIAL_PATH) as ItemData
	var loot_gem: ItemData = load(LOOT_GEM_PATH) as ItemData

	var e1 := _ShopStockEntry.new()
	e1.item = potion
	e1.stock = 1
	e1.price_override = 60

	var e2 := _ShopStockEntry.new()
	e2.item = loot_gem
	e2.stock = 2
	e2.price_override = 120

	var vm := _VendingMachine.new()
	vm.object_id = "test_vm_shop_ui"
	vm.machine_name = "POTION UNIT 09"
	vm.stock_entries = [e1, e2]
	vm.allow_selling = true
	add_child_autofree(vm)

	var menu: ShopMenu = SHOP_MENU_SCENE.instantiate() as ShopMenu
	add_child_autofree(menu)
	menu.open(vm.build_shop_payload())

	assert_eq(menu.title_label.text, "POTION UNIT 09")
	assert_true(menu.visible)

	# Buy the 1 potion (cost 60 G)
	menu._buy_catalog_index(0)
	assert_eq(GameState.party_gold, 440)
	assert_eq(vm.get_remaining_stock(0), 0)
	assert_eq(GameState.inventory.get_item_count(potion), 1)

	# Buying again when sold out does nothing
	menu._buy_catalog_index(0)
	assert_eq(GameState.party_gold, 440)
	assert_eq(GameState.inventory.get_item_count(potion), 1)

	# Buy 1 loot gem (cost 120 G)
	menu._buy_catalog_index(1)
	assert_eq(GameState.party_gold, 320)
	assert_eq(vm.get_remaining_stock(1), 1)
	assert_eq(GameState.inventory.get_item_count(loot_gem), 1)

	# Sell the loot gem back for half its credit_value (50 G)
	var owned_gem: ItemData = GameState.inventory.find_stack(loot_gem)
	assert_not_null(owned_gem)
	menu._sell_item(owned_gem, maxi(1, int(round(float(owned_gem.credit_value) * 0.5))))
	assert_eq(GameState.inventory.get_item_count(loot_gem), 0)
	assert_eq(GameState.party_gold, 320 + maxi(1, int(round(float(loot_gem.credit_value) * 0.5))))

	# Close cleanly restores pause state
	menu.close()
	assert_false(menu.visible)
	assert_false(get_tree().paused)
