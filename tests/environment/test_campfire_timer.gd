# res://tests/environment/test_campfire_timer.gd
extends GutTest

const TORCH_SCRIPT: Script = preload("res://Scripts/Components/TorchFlickerComponent.gd")


func test_player_placed_campfire_burns_out_after_duration() -> void:
	var camp: Node3D = TORCH_SCRIPT.new() as Node3D
	camp.set("is_player_placed", true)
	camp.set("provides_safe_rest_zone", true)
	camp.set("is_lit", true)
	add_child_autofree(camp)

	assert_almost_eq(float(camp.get("player_placed_duration")), 120.0, 0.001)
	assert_true(camp.is_in_group(&"campfires"))
	assert_true(camp.is_in_group(&"safe_rest_zone"))

	camp._process(60.0)
	assert_true(bool(camp.get("is_lit")))
	assert_true(camp.is_in_group(&"campfires"))

	camp._process(60.5)
	assert_false(bool(camp.get("is_lit")))
	assert_false(camp.is_in_group(&"campfires"))
	assert_false(camp.is_in_group(&"safe_rest_zone"))
	assert_true(camp.is_queued_for_deletion())


func test_world_campfire_does_not_burn_out() -> void:
	var camp: Node3D = TORCH_SCRIPT.new() as Node3D
	camp.set("is_player_placed", false)
	camp.set("provides_safe_rest_zone", true)
	camp.set("is_lit", true)
	add_child_autofree(camp)

	camp._process(600.0)
	assert_true(bool(camp.get("is_lit")))
	assert_true(camp.is_in_group(&"campfires"))
	assert_false(camp.is_queued_for_deletion())


func test_rest_restores_hp_and_energy_and_camp_kit_exists() -> void:
	var cat := CatCharacter.new()
	cat.vitality = 12
	cat.intelligence = 12
	cat.piety = 12
	cat.initialize_stats()
	cat.current_hp = 5
	cat.current_energy = 2

	var result: Dictionary = cat.rest(4)
	assert_gt(int(result.get("hp_restored", 0)), 0)
	assert_gt(int(result.get("energy_restored", 0)), 0)
	assert_gt(cat.current_energy, 2)

	var kit: ItemData = load("res://Data/Items/Consumables/ItemCampKit.tres") as ItemData
	assert_not_null(kit)
	assert_eq(kit.item_id, "item_camp_kit")
	assert_eq(kit.effects, "SpawnCampfire")
	assert_true(ShopMenu.DEFAULT_STOCK.has("res://Data/Items/Consumables/ItemCampKit.tres"))
