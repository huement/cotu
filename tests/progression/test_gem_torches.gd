extends GutTest

const Crafting = preload("res://Scripts/Progression/Crafting.gd")
const RUBY: ItemData = preload("res://Data/Items/Loot/GemNeonRuby.tres")
const RUBY_TORCH: ItemData = preload("res://Data/Items/Loot/TorchNeonRuby.tres")
const EMERALD_TORCH: ItemData = preload("res://Data/Items/Loot/TorchCorruptEmerald.tres")
var _bag: Inventory
var _torch_id: String


func before_each() -> void:
	_bag = GameState.inventory
	_torch_id = GameState.active_torch_id
	GameState.set_torch_lit(false)
	GameState.inventory = Inventory.new()
	GameState.active_torch_id = ""


func after_each() -> void:
	GameState.set_torch_lit(false)
	GameState.inventory = _bag
	GameState.active_torch_id = _torch_id


func test_every_droppable_gem_crafts_its_own_colour() -> void:
	var colours: Array[Color] = []
	for gem: String in CombatManager.GEM_DROP_WEIGHTS:
		var torch: ItemData = load("res://Data/Items/Loot/%s.tres" % gem.replace("Gem", "Torch")) as ItemData
		assert_not_null(torch, gem)
		assert_true(torch.is_torch(), gem)
		assert_not_null(torch.icon, gem)
		assert_true(Crafting.BOOK.recipes.has(torch), gem)
		assert_does_not_have(colours, torch.torch_color)
		colours.append(torch.torch_color)
	assert_eq(colours.size(), 10)
	assert_false(RUBY.is_torch())


func test_gem_drops_only_pick_real_gems() -> void:
	for i: int in range(200):
		assert_true(ResourceLoader.exists(CombatManager.pick_gem_path()))


func test_crafting_spends_two_gems_and_can_make_spares() -> void:
	var bag: Inventory = GameState.inventory
	bag.add_item(RUBY, 5)
	assert_true(Crafting.craft(bag, RUBY_TORCH))
	assert_eq(bag.get_item_count(RUBY), 3)
	assert_true(Crafting.craft(bag, RUBY_TORCH))
	assert_eq(bag.get_item_count(RUBY_TORCH), 2)
	assert_false(Crafting.craft(bag, RUBY_TORCH), "one ruby is not enough")


func test_no_light_without_a_torch() -> void:
	GameState.set_torch_lit(true)
	assert_false(GameState.is_torch_lit())
	GameState.inventory.add_item(RUBY_TORCH)
	GameState.set_torch_lit(true)
	assert_true(GameState.is_torch_lit())
	assert_eq(GameState.get_torch_color(), RUBY_TORCH.torch_color)


func test_choosing_and_losing_a_torch_changes_the_colour() -> void:
	var bag: Inventory = GameState.inventory
	bag.add_item(RUBY_TORCH)
	bag.add_item(EMERALD_TORCH)
	GameState.select_torch(EMERALD_TORCH.item_id)
	assert_eq(GameState.get_torch_color(), EMERALD_TORCH.torch_color)
	bag.remove_item(bag.find_stack(EMERALD_TORCH))
	assert_eq(GameState.get_torch_color(), RUBY_TORCH.torch_color)
	assert_true(RUBY_TORCH.can_be_used(false))
	assert_false(RUBY_TORCH.can_be_used(true))


func test_a_lit_torch_burns_down_and_dies() -> void:
	var bag: Inventory = GameState.inventory
	bag.add_item(RUBY_TORCH, 2)
	assert_false(GameState.burn_torch(1000.0), "an unlit torch does not burn")
	assert_eq(GameState.get_torch_fuel(), 1.0)
	GameState.set_torch_lit(true)
	assert_false(GameState.burn_torch(GameState.TORCH_BURN_SECONDS * 0.5))
	assert_almost_eq(GameState.get_torch_fuel(), 0.5, 0.011)
	assert_eq(GameState.get_torch_strength(), 1.0)
	assert_false(GameState.burn_torch(GameState.TORCH_BURN_SECONDS * 0.4))
	assert_lt(GameState.get_torch_strength(), 0.7)
	assert_true(GameState.burn_torch(GameState.TORCH_BURN_SECONDS * 0.2))
	assert_false(GameState.is_torch_lit(), "burning out leaves the party in the dark")
	assert_eq(bag.get_item_count(RUBY_TORCH), 1)
	assert_eq(GameState.get_torch_fuel(), 1.0, "the spare is a fresh one")
	assert_eq(RUBY_TORCH.current_durability, 100, "the shared item on disk is untouched")


func test_small_steps_burn_as_fast_as_big_ones() -> void:
	GameState.inventory.add_item(RUBY_TORCH)
	GameState.set_torch_lit(true)
	for i: int in range(1200):
		GameState.burn_torch(0.1)
	assert_almost_eq(GameState.get_torch_fuel(), 1.0 - 120.0 / GameState.TORCH_BURN_SECONDS, 0.011)
