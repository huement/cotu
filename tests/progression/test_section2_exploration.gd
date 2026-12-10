extends GutTest

const MapExplorationLedgerScript := preload("res://Scripts/Progression/MapExplorationLedger.gd")
const SecretWallScript := preload("res://Scripts/Environment/SecretWall.gd")


func test_automap_ledger_reveal_and_doors() -> void:
	var store: Dictionary = {}
	MapExplorationLedgerScript.reveal_around(store, "FeroShawDungeon", Vector2i(5, 3), 1)

	assert_true(MapExplorationLedgerScript.is_visited(store, "FeroShawDungeon", Vector2i(5, 3)), "Center cell should be visited")
	assert_true(MapExplorationLedgerScript.is_visited(store, "FeroShawDungeon", Vector2i(6, 4)), "Adjacent corner cell should be visited")
	assert_false(MapExplorationLedgerScript.is_visited(store, "FeroShawDungeon", Vector2i(10, 10)), "Distant cell should remain fogged")
	assert_eq(MapExplorationLedgerScript.get_visited_cells(store, "FeroShawDungeon").size(), 9, "Radius 1 square should mark 9 cells")

	MapExplorationLedgerScript.record_door(store, "FeroShawDungeon", Vector2i(5, 1), "SECRET", "Secret Passage")
	MapExplorationLedgerScript.record_door(store, "FeroShawDungeon", Vector2i(5, 1), "SECRET", "Secret Passage")
	var doors: Array[Dictionary] = MapExplorationLedgerScript.get_doors(store, "FeroShawDungeon")
	assert_eq(doors.size(), 1, "Duplicate door at same cell should not duplicate marker")
	assert_eq(str(doors[0]["kind"]), "SECRET", "Door kind should be preserved")


func test_locked_chest_disarm_chance_and_unlock() -> void:
	var chest := DungeonChest.new()
	chest.is_locked = true
	chest.trap_type = "POISON"
	chest.lock_difficulty = 2

	var low_cat := CatCharacter.new()
	low_cat.name = "Novice"
	low_cat.current_hp = 20
	low_cat.dexterity = 6
	var low_info: Dictionary = chest.compute_disarm_chance([low_cat])
	var low_chance: int = int(low_info.get("chance", 0))

	var thief_cat := CatCharacter.new()
	thief_cat.name = "Thief"
	thief_cat.current_hp = 20
	thief_cat.dexterity = 16
	var lp_skill := SkillData.new()
	lp_skill.skill_id = "sk_lockpicking"
	thief_cat.known_skills.append(lp_skill)
	thief_cat.ability_ranks["sk_lockpicking"] = 3
	var high_info: Dictionary = chest.compute_disarm_chance([thief_cat])
	var high_chance: int = int(high_info.get("chance", 0))

	assert_gt(high_chance, low_chance, "Higher DEX + Lockpicking rank should increase disarm chance")
	assert_lte(high_chance, 95, "Disarm chance should clamp at 95%")

	chest.unlock()
	assert_false(chest.is_locked, "unlock() should clear is_locked")
	chest.free()


func test_secret_wall_reveal_unblocks() -> void:
	var wall: Node = SecretWallScript.new()
	wall.set("wall_style", "DUNGEON_GATE")
	assert_false(bool(wall.get("is_revealed")), "SecretWall starts hidden")
	assert_true(bool(wall.get("is_blocking")), "SecretWall starts blocking")

	var changed: bool = bool(wall.call("reveal"))
	assert_true(changed, "First reveal() should return true")
	assert_true(bool(wall.get("is_revealed")), "SecretWall should be revealed")
	assert_false(bool(wall.get("is_blocking")), "Revealed SecretWall should stop blocking")
	assert_false(bool(wall.call("reveal")), "Second reveal() should be a no-op")
	wall.free()


func test_cat_persistent_statuses_and_cures() -> void:
	var cat := CatCharacter.new()
	cat.name = "Whiskers"
	cat.add_persistent_status("eff_poison_1")
	cat.add_persistent_status("eff_silence_1")
	assert_true(cat.has_persistent_status("eff_poison_1"), "Should track poison")
	assert_true(cat.has_persistent_status("eff_silence_1"), "Should track silence")

	var cured_poison: Array[String] = cat.cure_persistent_statuses("ANTIDOTE")
	assert_eq(cured_poison.size(), 1, "ANTIDOTE should cure poison only")
	assert_false(cat.has_persistent_status("eff_poison_1"), "Poison should be cured")
	assert_true(cat.has_persistent_status("eff_silence_1"), "Silence should remain after ANTIDOTE")

	var cured_all: Array[String] = cat.cure_persistent_statuses("CLEANSE")
	assert_eq(cured_all.size(), 1, "CLEANSE should cure remaining ailments")
	assert_eq(cat.persistent_statuses.size(), 0, "All persistent statuses should be cleared")


func test_slimes_and_marsh_crab_have_poison_on_hit() -> void:
	var expected: Dictionary = {
		"res://Data/Enemies/EnSlimeDrone.tres": "eff_poison_1",
		"res://Data/Enemies/EnSlimeLord.tres": "eff_poison_2",
		"res://Data/Enemies/EnBlob.tres": "eff_poison_1",
		"res://Data/Enemies/EnMarshCrab.tres": "eff_poison_1",
	}
	for path: String in expected.keys():
		var enemy: EnemyData = load(path) as EnemyData
		assert_not_null(enemy, "Enemy resource should load: %s" % path)
		assert_eq(enemy.on_hit_status_id, str(expected[path]), "%s should apply %s" % [path, expected[path]])
		assert_gt(enemy.on_hit_status_chance, 0.0, "%s should have positive poison chance" % path)
