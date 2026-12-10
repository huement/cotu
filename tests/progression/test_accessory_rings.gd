extends GutTest
## Verifies the low-level accessory ring series, dual-slot equipping, % HP/MP vitals scaling,
## and PartyGearLoot.roll_low_level_ring().

const CatCharScript = preload("res://resources/CatCharacter.gd")


func _make_cat() -> CatCharacter:
	var cat: CatCharacter = CatCharScript.new()
	cat.name = "TestCat"
	cat.level = 5
	cat.strength = 10
	cat.intelligence = 12
	cat.piety = 10
	cat.vitality = 12
	cat.dexterity = 10
	cat.speed = 10
	cat.personality = 10
	cat.initialize_stats()
	cat.current_hp = cat.max_hp
	cat.current_energy = cat.max_energy
	return cat


func test_all_nine_ring_resources_compile_and_load() -> void:
	assert_eq(PartyGearLoot.LOW_LEVEL_RING_PATHS.size(), 9, "Expected 9 low-level rings")
	for path: String in PartyGearLoot.LOW_LEVEL_RING_PATHS:
		assert_true(ResourceLoader.exists(path), "Missing compiled ring: %s" % path)
		var item: ItemData = load(path) as ItemData
		assert_not_null(item, "Failed to load ItemData: %s" % path)
		assert_eq(item.equipment_slot, ItemData.EquipmentSlot.ACCESSORY_1, "%s should be an ACCESSORY" % path)
		assert_eq(item.icon_path, "res://ui/icons/items/ring.png", "%s should use ring icon" % path)


func test_fighter_rings_stack_in_both_accessory_slots() -> void:
	var cat: CatCharacter = _make_cat()
	var might: ItemData = load("res://Data/Items/Equipment/AccRingIronMight.tres") as ItemData
	var keen: ItemData = load("res://Data/Items/Equipment/AccRingKeenEdge.tres") as ItemData

	assert_true(cat.equip_item("ACCESSORY", might))
	assert_true(cat.equip_item("ACCESSORY", keen))
	assert_eq(cat.get_equipped_item("ACCESSORY_1"), might)
	assert_eq(cat.get_equipped_item("ACCESSORY_2"), keen)

	assert_eq(cat.get_effective_stat(&"strength"), 12, "+2 STR from Iron Band of Might")
	assert_eq(cat.get_total_equipment_attack(), 2, "+2 ATK from Iron Band of Might")
	assert_eq(cat.get_effective_stat(&"dexterity"), 12, "+2 DEX from Keen Eye Ring")
	assert_eq(cat.equipment_bonus_speed, 1, "+1 SPD from Keen Eye Ring")
	assert_eq(cat.get_total_equipment_evasion(), 2, "+2 EVA from Keen Eye Ring")


func test_caster_rings_boost_int_pie_and_spellweave() -> void:
	var cat: CatCharacter = _make_cat()
	var base_mp: int = cat.max_energy
	var arcanist: ItemData = load("res://Data/Items/Equipment/AccRingArcanist.tres") as ItemData
	var spellweave: ItemData = load("res://Data/Items/Equipment/AccRingSpellweave.tres") as ItemData

	assert_true(cat.equip_item("ACCESSORY_1", arcanist))
	assert_true(cat.equip_item("ACCESSORY_2", spellweave))
	assert_eq(cat.get_effective_stat(&"intelligence"), 15, "+3 INT from Arcanist's Band")
	assert_gt(cat.max_energy, base_mp, "+3 INT should increase Max Energy via ClassProgression")
	assert_eq(spellweave.effects, "Amplify")
	assert_almost_eq(spellweave.effect_amount, 1.1, 0.001)
	assert_true(spellweave.granted_status_effects.has("eff_magic_up_1"))


func test_percent_vitals_rings_scale_and_clamp_on_unequip() -> void:
	var cat: CatCharacter = _make_cat()
	var base_hp: int = cat.max_hp
	var base_mp: int = cat.max_energy

	var vit_ring: ItemData = load("res://Data/Items/Equipment/AccRingVitality.tres") as ItemData
	var harm_ring: ItemData = load("res://Data/Items/Equipment/AccRingHarmony.tres") as ItemData

	assert_true(cat.equip_item("ACCESSORY_1", vit_ring))
	assert_eq(cat.max_hp, roundi(float(base_hp) * 1.10), "+10% Max HP from Ring of Vitality")
	assert_eq(cat.max_energy, base_mp, "Ring of Vitality should not alter Max Energy")

	assert_true(cat.equip_item("ACCESSORY_2", harm_ring))
	assert_eq(cat.max_hp, roundi(float(base_hp) * 1.18), "+18% stacked Max HP")
	assert_eq(cat.max_energy, roundi(float(base_mp) * 1.08), "+8% Max Energy from Band of Harmony")

	# Fill to new boosted max, then unequip both and verify clamping
	cat.current_hp = cat.max_hp
	cat.current_energy = cat.max_energy
	cat.unequip_item("ACCESSORY_1")
	cat.unequip_item("ACCESSORY_2")
	assert_eq(cat.max_hp, base_hp)
	assert_eq(cat.max_energy, base_mp)
	assert_eq(cat.current_hp, base_hp, "current_hp should clamp to base max_hp on unequip")
	assert_eq(cat.current_energy, base_mp, "current_energy should clamp to base max_energy on unequip")


func test_roll_low_level_ring_returns_duplicate() -> void:
	var rolled: ItemData = PartyGearLoot.roll_low_level_ring()
	assert_not_null(rolled)
	assert_eq(rolled.equipment_slot, ItemData.EquipmentSlot.ACCESSORY_1)
