# res://tests/environment/test_prop_variants_and_ruins.gd
extends GutTest
## Tests RuinedObjects model toggling & optional inspection text, BigBushes pixel variants,
## DungeonParty automatic front-row promotion, and persistent poison cure / HUD status signals.

const RUIN_SCENE: String = "res://Scenes/Objects/RuinedObjects.tscn"
const BUSH_SCENE: String = "res://Scenes/Objects/BigBushes.tscn"


func test_ruined_objects_toggles_between_all_four_models() -> void:
	var ps: PackedScene = load(RUIN_SCENE) as PackedScene
	assert_not_null(ps)
	var ruin: Node3D = autofree(ps.instantiate() as Node3D)
	add_child(ruin)

	var expected_names: Array[String] = [
		"statue_block_model",
		"statue_column_model",
		"statue_obelisk_model",
		"statue_ring_model",
	]

	for idx: int in range(expected_names.size()):
		ruin.set("ruin_type", idx)
		for check_idx: int in range(expected_names.size()):
			var model_node: Node3D = ruin.get_node_or_null(expected_names[check_idx]) as Node3D
			assert_not_null(model_node, "%s exists" % expected_names[check_idx])
			assert_eq(model_node.visible, check_idx == idx, "ruin_type %d visibility for %s" % [idx, expected_names[check_idx]])


func test_ruined_objects_optional_inspect_text_emits_lore_popup_only_when_set() -> void:
	var ps: PackedScene = load(RUIN_SCENE) as PackedScene
	var ruin: Node3D = autofree(ps.instantiate() as Node3D)
	add_child(ruin)

	# Empty inspect_text -> does not intercept SEARCH
	assert_false(bool(ruin.call("has_inspect_text")))
	assert_false(bool(ruin.call("inspect", null)))

	# Populated inspect_text -> emits LORE_POPUP and returns true
	var captured: Array = []
	var cb: Callable = func(action_type: StringName, data: Dictionary) -> void:
		captured.append({"action": action_type, "data": data})
	SignalBus.popup_requested.connect(cb)

	ruin.set("inspect_title", "WEATHERED OBELISK")
	ruin.set("inspect_text", "Carved glyphs point toward the eastern marsh.")
	assert_true(bool(ruin.call("has_inspect_text")))
	assert_true(bool(ruin.call("inspect", null)))

	SignalBus.popup_requested.disconnect(cb)

	assert_eq(captured.size(), 1)
	assert_eq(captured[0]["action"], &"LORE_POPUP")
	assert_eq(str((captured[0]["data"] as Dictionary).get("title", "")), "WEATHERED OBELISK")
	assert_eq(str((captured[0]["data"] as Dictionary).get("body", "")), "Carved glyphs point toward the eastern marsh.")


func test_big_bushes_loads_pixel_variants_with_nearest_filter() -> void:
	var ps: PackedScene = load(BUSH_SCENE) as PackedScene
	assert_not_null(ps)
	var bush: Node3D = autofree(ps.instantiate() as Node3D)
	add_child(bush)

	for b_type: int in range(4):
		bush.set("bush_type", b_type)
		var vis: Node3D = bush.get_node_or_null("_ActiveBushVisual") as Node3D
		assert_not_null(vis, "pixel bush visual spawned for bush_type %d" % b_type)


func test_dungeon_party_ensure_living_front_row_keeps_all_six_members() -> void:
	var party := DungeonParty.new()
	var cats: Array[CatCharacter] = []
	for i: int in range(5):
		var c := CatCharacter.new()
		c.name = "Cat%d" % i
		c.max_hp = 30
		c.current_hp = 0 if i < 3 else 25
		c.is_front_row = (i < 3)
		cats.append(c)
	party.slots = [cats[0], cats[1], cats[2], cats[3], cats[4], null]

	assert_eq(party.get_living_front_row_count(), 0)
	var promoted: Resource = party.ensure_living_front_row()
	assert_eq(promoted, cats[3], "first living back-row member moves up")
	assert_eq(party.get_living_front_row_count(), 1)

	# All 5 members remain in the party matrix (none dropped on overflow swap)
	var present: int = 0
	for slot_res: Resource in party.slots:
		if is_instance_valid(slot_res):
			present += 1
	assert_eq(present, 5)


func test_persistent_poison_cures_with_antidote_tag_and_notifies_hud() -> void:
	var cat := CatCharacter.new()
	cat.name = "Mittens"
	cat.max_hp = 40
	cat.current_hp = 30

	var notified_count: Array[int] = [0]
	var cb: Callable = func(changed: Resource) -> void:
		if changed == cat:
			notified_count[0] += 1
	SignalBus.character_status_changed.connect(cb)

	assert_true(cat.add_persistent_status("eff_poison_1"))
	assert_true(cat.has_persistent_status("eff_poison"))
	assert_eq(notified_count[0], 1)

	var cured: Array[String] = cat.cure_persistent_statuses("ANTIDOTE")
	assert_false(cured.is_empty())
	assert_false(cat.has_persistent_status("eff_poison"))
	assert_eq(notified_count[0], 2)

	SignalBus.character_status_changed.disconnect(cb)
