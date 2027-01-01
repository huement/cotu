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


class RestSession extends "res://Core/GameState.gd":
	var ambush_checks: int = 0
	var dungeon: bool = false

	func _is_current_map_unsafe_for_unassisted_rest() -> bool:
		return dungeon

	func _check_rest_ambush(_hours: int) -> void:
		ambush_checks += 1

	func _ready() -> void:
		pass

	func save_game(_include_location: bool = true) -> bool:
		return true


func test_craft_and_consume_only_on_protected_rest() -> void:
	var session: RestSession = RestSession.new()
	add_child_autofree(session)
	session.current_party = DungeonParty.new()
	var cat: CatCharacter = CatCharacter.new()
	cat.initialize_stats()
	session.current_party.slots[0] = cat
	assert_false(session.craft_camp_kit())
	cat.known_skills.append(GameState.CAMP_SKILL)
	cat.current_energy = 4
	assert_false(session.craft_camp_kit())
	cat.current_energy = 8
	assert_true(session.craft_camp_kit())
	assert_eq(cat.current_energy, 3)
	assert_false(session.craft_camp_kit())
	assert_eq(session.camp_kit_count(), 1)
	var start: float = session.total_world_hours
	session._process_party_rest({"hours": 2, "use_campfire": true})
	assert_eq(session.total_world_hours, start + 2.0)
	assert_eq(session.camp_kit_count(), 0)
	session._process_party_rest({"hours": 2, "use_campfire": true})
	assert_eq(session.total_world_hours, start + 2.0)


func test_nearby_fire_spares_inventory_kit() -> void:
	var session: RestSession = RestSession.new()
	add_child_autofree(session)
	session.current_party = DungeonParty.new()
	session.inventory.add_item(GameState.CAMP_KIT)
	var player: Node3D = Node3D.new()
	add_child_autofree(player)
	player.add_to_group(&"player")
	var fire: Node3D = Node3D.new()
	add_child_autofree(fire)
	fire.add_to_group(&"campfires")
	assert_true(session.can_party_rest().near_campfire)
	var start: float = session.total_world_hours
	session._process_party_rest({"hours": 4, "use_campfire": true})
	assert_eq(session.total_world_hours, start + 4.0)
	assert_eq(session.camp_kit_count(), 1)


func test_only_unprotected_outdoor_rest_rolls_for_ambush() -> void:
	var session: RestSession = RestSession.new()
	add_child_autofree(session)
	session.current_party = DungeonParty.new()
	session.inventory.add_item(GameState.CAMP_KIT, 2)
	var start: float = session.total_world_hours
	session.dungeon = true
	session._process_party_rest({"hours": 2})
	assert_eq(session.total_world_hours, start)
	session._process_party_rest({"hours": 2, "use_campfire": true})
	assert_eq(session.total_world_hours, start + 2.0)
	assert_eq(session.camp_kit_count(), 1)
	await get_tree().process_frame
	assert_eq(session.ambush_checks, 0)
	session.dungeon = false
	session._process_party_rest({"hours": 4})
	await get_tree().process_frame
	assert_eq(session.ambush_checks, 1)
	assert_eq(session.camp_kit_count(), 1)


func test_rest_popup_craft_enables_fire_and_cancel_keeps_kit() -> void:
	var old_party: DungeonParty = GameState.current_party
	var old_inventory: Inventory = GameState.inventory
	GameState.current_party = DungeonParty.new()
	GameState.inventory = Inventory.new()
	var cat: CatCharacter = CatCharacter.new()
	cat.initialize_stats()
	cat.current_energy = 10
	cat.known_skills.append(GameState.CAMP_SKILL)
	GameState.current_party.slots[0] = cat
	var scene: Node = (load("res://Scenes/Popup.tscn") as PackedScene).instantiate()
	add_child_autofree(scene)
	var popup: UniversalPopup = scene.get_node("UniversalPopup") as UniversalPopup
	popup._on_popup_requested(&"REST")
	var fire: CheckBox = popup.content_area.get_node("UseCampfire") as CheckBox
	var warning: Label = popup.content_area.get_node("RestWarning") as Label
	var craft: Button = popup.content_area.get_node("CraftCampfire") as Button
	assert_true(fire.disabled)
	assert_true(warning.text.contains("ambushed"))
	craft.pressed.emit()
	assert_false(fire.disabled)
	assert_true(fire.button_pressed)
	assert_true(warning.text.contains("Safe"))
	popup._on_cancel_pressed()
	assert_eq(GameState.camp_kit_count(), 1)
	GameState.current_party = old_party
	GameState.inventory = old_inventory
