extends GutTest

const Grove = preload("res://Scripts/Environment/GreenGrove.gd")
const Crafting = preload("res://Scripts/Progression/Crafting.gd")
const QUARTZ: ItemData = preload("res://Data/Items/Loot/GemDataQuartz.tres")
const RUBY: ItemData = preload("res://Data/Items/Loot/GemNeonRuby.tres")
var _states: Dictionary

func before_each() -> void:
	_states = GameState.environment_states
	GameState.environment_states = {}

func after_each() -> void:
	GameState.environment_states = _states

func test_pack_growth_and_first_savage_alone() -> void:
	var kills: int = 0
	for expected: int in range(1, 6):
		assert_eq(Grove.pack_size(false, kills, false), expected)
		kills += expected
	assert_eq(Grove.pack_size(false, 100, false), 5)
	assert_eq(Grove.pack_size(true, 0, true), 1)
	assert_eq(Grove.pack_size(true, 1, true), 2)
	assert_eq(Grove.pack_size(true, 1, false), 1)

func test_guaranteed_drops_survive_combat_copies() -> void:
	for enemy: EnemyData in [Grove.SLIME, Grove.SAVAGE]:
		var copy: EnemyData = enemy.duplicate(true) as EnemyData
		assert_true(copy.drops_loot)
		var drops: Array[ItemData] = copy.loot_table.roll_table()
		assert_eq(drops.size(), 1)
		assert_eq(drops[0].item_id, QUARTZ.item_id if enemy == Grove.SLIME else RUBY.item_id)

func test_crafting_spends_exact_quantities_and_cannot_duplicate_the_cell() -> void:
	var bag: Inventory = Inventory.new()
	bag.add_item(QUARTZ, 12)
	bag.add_item(RUBY)
	assert_false(Crafting.craft(bag, Crafting.CELL))
	assert_eq(bag.get_item_count(QUARTZ), 12)
	bag.add_item(RUBY, 3)
	assert_true(Crafting.craft(bag, Crafting.CELL))
	assert_false(Crafting.craft(bag, Crafting.CELL))
	assert_eq(bag.get_item_count(QUARTZ), 6)
	assert_eq(bag.get_item_count(RUBY), 2)
	assert_eq(bag.get_item_count(Crafting.CELL), 1)
	bag.remove_item(bag.find_stack(Crafting.CELL))
	GameState.set_object_state_flag("GreenGrove", "south_gate", "powered", true)
	assert_false(Crafting.craft(bag, Crafting.CELL))

func test_full_bag_needs_a_slot_freed_by_the_recipe() -> void:
	var bag: Inventory = Inventory.new()
	bag.max_slots = 2
	bag.add_item(QUARTZ, 7)
	bag.add_item(RUBY, 3)
	assert_false(Crafting.craft(bag, Crafting.CELL))
	assert_eq(bag.get_item_count(QUARTZ), 7)
	assert_eq(bag.get_item_count(RUBY), 3)
	bag.remove_item(bag.find_stack(RUBY), 1)
	assert_true(Crafting.craft(bag, Crafting.CELL))
	assert_eq(bag.size(), 2)

func test_dawn_is_day_and_dusk_is_night() -> void:
	assert_false(DayNightCycle.is_night_at(0.25))
	assert_false(DayNightCycle.is_night_at(0.5))
	assert_true(DayNightCycle.is_night_at(0.75))
	assert_true(DayNightCycle.is_night_at(0.0))

func test_rock_collision_covers_boulders_and_entrance() -> void:
	var scene: PackedScene = load("res://Scenes/GreenGrove.tscn") as PackedScene
	var grove: Node = autofree(scene.instantiate()) as Node
	var entrance: CryptHole = grove.get_node("CryptHole") as CryptHole
	assert_eq(entrance.target_dungeon_scene, "res://Scenes/Caves/GroveCave.tscn")
	var rubble: StaticBody3D = grove.get_node("Rubble") as StaticBody3D
	var block: CollisionShape3D = rubble.get_node("Block") as CollisionShape3D
	var half: Vector3 = (block.shape as BoxShape3D).size * 0.5
	var bounds: AABB = AABB(rubble.position + block.position - half, half * 2)
	assert_true(bounds.has_point(entrance.position + Vector3.UP))
	for mesh: MeshInstance3D in rubble.find_children("*", "MeshInstance3D", true, false):
		var rock: AABB = rubble.transform * (mesh.get_parent() as Node3D).transform * mesh.transform * mesh.get_aabb()
		assert_true(bounds.has_point(Vector3(rock.position.x, 1, rock.position.z)))
		assert_true(bounds.has_point(Vector3(rock.end.x, 1, rock.end.z)))
	assert_false(bounds.has_point(Vector3(23, 1, -61)))

func test_secret_clearing_has_an_openable_gap_and_rewards() -> void:
	var scene: PackedScene = load("res://Scenes/GreenGrove.tscn") as PackedScene
	var grove: Node = autofree(scene.instantiate()) as Node
	var wall: SecretWall = grove.get_node("Thicket") as SecretWall
	assert_eq(wall.wall_style, "TREE_WALL")
	for layer: String in ["WallMap", "WallMap2", "WallMap3"]:
		var grid: GridMap = grove.get_node(layer) as GridMap
		assert_eq(grid.get_cell_item(grid.local_to_map(wall.position)), GridMap.INVALID_CELL_ITEM)
	var knives: DungeonChest = grove.get_node("KnifeCache") as DungeonChest
	assert_eq(knives.guaranteed_items.size(), 6)
	for item: ItemData in knives.guaranteed_items:
		assert_eq(item.item_id, "weap_throwing_knife")
	assert_ne(knives.object_id, (grove.get_node("SupplyCache") as DungeonChest).object_id)
	for id: String in ["ThicketGuard", "ThicketElder"]:
		assert_gt(int(grove.get_node("Patrols/" + id).get_meta("level")), 1)


class TestGate extends "res://Scripts/Environment/GroveGate.gd":
	var crossings: int = 0

	func _on_descend_confirmed() -> void:
		crossings += 1


func test_first_crossing_waits_for_warning_and_uses_one_cell() -> void:
	const WarningScene = preload("res://cutscenes/lore/GroveWarning.tscn")
	const WarningScript = preload("res://Scripts/Cutscenes/GroveWarning.gd")
	var previous: Inventory = GameState.inventory
	GameState.inventory = Inventory.new()
	var cut: WarningScript = WarningScene.instantiate() as WarningScript
	add_child_autofree(cut)
	var gate: TestGate = TestGate.new()
	gate.object_id = "south_gate"
	gate._install()
	assert_false(cut.visible)
	GameState.inventory.add_item(Crafting.CELL)
	gate._install()
	assert_true(cut.visible)
	assert_true(cut._bed.stream.loop)
	assert_false(cut._glitch.stream.loop)
	assert_true(Crafting.powered())
	assert_eq(GameState.inventory.get_item_count(Crafting.CELL), 0)
	assert_eq(gate.crossings, 0)
	cut._process(6.2)
	assert_true(cut._glitch.playing)
	cut._process(24.0)
	assert_false(cut.visible)
	assert_eq(gate.crossings, 1)
	GameState.inventory.add_item(Crafting.CELL)
	gate._install()
	assert_eq(GameState.inventory.get_item_count(Crafting.CELL), 1)
	assert_false(cut.visible)
	gate.free()
	GameState.inventory = previous


func test_warning_letters_decode_and_keep_punctuation() -> void:
	const WarningScript = preload("res://Scripts/Cutscenes/GroveWarning.gd")
	var word: String = "FOREVER."
	var first: String = WarningScript.decode(word, 0.0, 0)
	var second: String = WarningScript.decode(word, 0.10, 0)
	for i: int in 7:
		assert_ne(first[i], second[i])
		assert_ne(first[i], word[i])
		assert_ne(second[i], word[i])
	assert_eq(first[7], ".")
	assert_eq(WarningScript.decode(word, 0.29, 0), word)
