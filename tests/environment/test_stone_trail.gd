# res://tests/environment/test_stone_trail.gd
extends GutTest
## The Stone Trail mountain level, its three-floor cave, the small caves and the two-part key.

const TRAIL: String = "res://Scenes/StoneTrail.tscn"
const CAVES: Array[String] = ["StoneTrailCave1", "StoneTrailCave2", "StoneTrailCave3", "StoneTrailGrotto1", "StoneTrailGrotto2", "StoneTrailGrotto3"]
const NINE_LINES: GDScript = preload("res://Scripts/UI/NineLines.gd")

var _states: Dictionary


func before_each() -> void:
	_states = GameState.environment_states.duplicate(true)
	GameState.environment_states.clear()


func after_each() -> void:
	GameState.environment_states = _states
	GameState.torch_damp = 1.0


func _level(path: String) -> Node3D:
	return autofree((load(path) as PackedScene).instantiate()) as Node3D


func _cave(cave: String) -> Node3D:
	return _level("res://Scenes/Caves/%s.tscn" % cave)


func _cell(node: Node3D) -> Vector2i:
	return Vector2i(floori(node.position.x / 2.0), floori(node.position.z / 2.0))


func _floor(level: Node3D) -> Dictionary[Vector2i, bool]:
	var cells: Dictionary[Vector2i, bool] = {}
	for cell: Vector3i in (level.get_node("FloorMap") as GridMap).get_used_cells():
		cells[Vector2i(cell.x, cell.z)] = true
	return cells


func _reach(level: Node3D, from: String, shortcut: bool) -> Dictionary[Vector2i, int]:
	var cells: Dictionary[Vector2i, bool] = _floor(level)
	if not shortcut:
		for cell: Vector2i in level.get("shortcut_cells"):
			cells.erase(cell)
	return CaveGenerator.bfs(cells, _cell(level.get_node(from) as Node3D), {})


func test_cave_is_the_only_way_up_until_the_shortcut_opens() -> void:
	var level: Node3D = _level(TRAIL)
	var low: Dictionary[Vector2i, int] = _reach(level, "SpawnPoint", false)
	var high: Dictionary[Vector2i, int] = _reach(level, "SpawnPoint_CaveTop", false)
	assert_true(low.has(_cell(level.get_node("SpawnPoint_StoneTrailCave"))), "the trail leads to the cave")
	assert_true(low.has(_cell(level.get_node("SpawnPoint_Grotto1"))))
	assert_true(low.has(_cell(level.get_node("SpawnPoint_Grotto2"))))
	assert_true(high.has(_cell(level.get_node("SpawnPoint_Grotto3"))))
	assert_true(high.has(_cell(level.get_node("SpawnPoint_GloomReach"))), "the top leads on to Gloom Reach")
	assert_false(low.has(_cell(level.get_node("SpawnPoint_CaveTop"))), "no way round the cave yet")
	var opened: Dictionary[Vector2i, int] = _reach(level, "SpawnPoint", true)
	assert_true(opened.has(_cell(level.get_node("SpawnPoint_CaveTop"))), "the hidden passage joins both halves")


func test_trail_enemies_stand_on_the_path() -> void:
	var level: Node3D = _level(TRAIL)
	var cells: Dictionary[Vector2i, bool] = _floor(level)
	var kinds: Dictionary[String, int] = {}
	for enemy: Node3D in level.get_node("Enemies").get_children():
		assert_true(cells.has(_cell(enemy)), "%s is on open ground" % enemy.name)
		var kind: String = str(enemy.name).rstrip("0123456789")
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		if kind in ["CorruptedBlob", "CyberLich"]:
			assert_lt(enemy.position.z, 72.0, "%s lives above the cave" % enemy.name)
		elif kind in ["BlobMonster", "Beast"]:
			assert_gt(enemy.position.z, 72.0, "%s lives below the cave" % enemy.name)
	for kind: String in ["BlobMonster", "Beast", "CorruptedBlob", "CyberLich", "GlowCrab"]:
		assert_gt(int(kinds.get(kind, 0)), 2, kind)
	assert_gt(level.get_node("Hazards").get_child_count(), 9, "rock tentacles")


func test_shard_waits_for_the_boss() -> void:
	var level: Node3D = _level(TRAIL)
	var shard: Node = level.get_node("ArcanumShard")
	assert_eq(shard.get_node_or_null(shard.get("boss") as NodePath), level.get_node("Enemies/BlobMonsterBoss"))


func test_cave_links_lead_to_real_markers() -> void:
	var links: int = 0
	for path: String in [TRAIL] + CAVES.map(func(c: String) -> String: return "res://Scenes/Caves/%s.tscn" % c):
		var level: Node3D = _level(path)
		for node: Node in level.find_children("*", "DungeonInteractable", true, false):
			var target: String = str(node.get("target_scene") if node is DungeonStairs else node.get("target_dungeon_scene"))
			if not target.contains("StoneTrail"):
				continue
			links += 1
			assert_not_null(_level(target).get_node_or_null(str(node.get("arrival_point_name"))), "%s in %s" % [node.name, path])
	assert_gt(links, 13)


func test_everything_in_the_caves_can_be_reached() -> void:
	for cave: String in CAVES:
		var level: Node3D = _cave(cave)
		var cells: Dictionary[Vector2i, bool] = _floor(level)
		var solid: Dictionary[Vector2i, bool] = {}
		for cell: Vector3i in (level.get_node("WallMap") as GridMap).get_used_cells():
			solid[Vector2i(cell.x, cell.z)] = true
		var things: Array[Node] = level.find_children("*", "DungeonInteractable", true, false)
		for thing: Node3D in things:
			solid[_cell(thing)] = true
		var reach: Dictionary[Vector2i, int] = CaveGenerator.bfs(cells, _cell(level.get_node("SpawnPoint") as Node3D), solid)
		for thing: Node3D in things:
			var beside: bool = CaveGenerator.DIRS.any(func(step: Vector2i) -> bool: return reach.has(_cell(thing) + step))
			assert_true(beside, "%s in %s" % [thing.name, cave])


func test_second_floor_is_dark_damp_and_haunted() -> void:
	var level: StoneTrailCave = _cave("StoneTrailCave2") as StoneTrailCave
	assert_eq(level.torch_damp, 0.5)
	assert_lt(level.fill_light, 0.1)
	assert_eq(level.arrival_line, "trail-damp")
	assert_gt(level.find_children("GhostAmbushComponent", "", true, false).size(), 4, "lots of ghosts")
	GameState.torch_damp = 1.0
	var full: float = GameState.get_torch_strength()
	GameState.torch_damp = level.torch_damp
	assert_almost_eq(GameState.get_torch_strength(), full * 0.5, 0.001)


func test_bone_heaps_hold_gear() -> void:
	for cave: String in ["StoneTrailCave1", "StoneTrailCave3"]:
		var heaps: Array[Node] = _cave(cave).find_children("BoneHeap*", "DungeonChest", true, false)
		assert_gt(heaps.size(), 1, cave)
		for heap: DungeonChest in heaps:
			assert_false(heap.guaranteed_items.is_empty(), "%s in %s" % [heap.name, cave])


func test_cave_crabs_are_flesh() -> void:
	var crabs: int = 0
	for cave: String in CAVES:
		for enemy: Node in _cave(cave).get_node("Enemies").get_children():
			if (enemy.get("data") as EnemyData).enemy_id == "en_glow_crab":
				crabs += 1
				assert_eq(str(enemy.get("enemy_type")), "flesh")
	assert_gt(crabs, 10)


func test_door_needs_both_halves() -> void:
	assert_false(StoneKeyHalf.has_both())
	GameState.set_object_state_flag(StoneKeyHalf.SAVE_MAP, "key_lower", "found", true)
	assert_true(StoneKeyHalf.has_half(StoneKeyHalf.LOWER))
	assert_false(StoneKeyHalf.has_both(), "one half is not enough")
	GameState.set_object_state_flag(StoneKeyHalf.SAVE_MAP, "key_upper", "found", true)
	assert_true(StoneKeyHalf.has_both())
	assert_false(TwinKeyDoor.is_open(), "having the key does not open the door by itself")
	assert_eq((_cave("StoneTrailCave1").find_child("StoneKeyHalf") as StoneKeyHalf).half, StoneKeyHalf.LOWER)
	assert_eq((_cave("StoneTrailCave3").find_child("StoneKeyHalf") as StoneKeyHalf).half, StoneKeyHalf.UPPER)


func test_nine_has_a_text_for_every_trail_line() -> void:
	for line: String in ["trail-statue", "trail-damp", "trail-key-lower", "trail-key-upper"]:
		assert_true((NINE_LINES.get("TEXT_ONLY") as Dictionary).has(line), line)
