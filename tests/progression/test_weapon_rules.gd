# res://tests/progression/test_weapon_rules.gd
extends GutTest


func test_profession_allows_listed_weapon_types() -> void:
	var spartan := ProfessionData.new()
	spartan.allowed_weapon_types = [
		ItemData.WeaponType.BLADE,
		ItemData.WeaponType.BASH,
	]
	assert_true(spartan.allows_weapon_type(ItemData.WeaponType.BLADE))
	assert_true(spartan.allows_weapon_type(ItemData.WeaponType.BASH))
	assert_false(spartan.allows_weapon_type(ItemData.WeaponType.RANGED))
	assert_true(spartan.allows_weapon_type(ItemData.WeaponType.NONE))


func test_empty_allowlist_is_unrestricted() -> void:
	var open := ProfessionData.new()
	assert_true(open.allows_weapon_type(ItemData.WeaponType.BLADE))
	assert_true(open.allows_weapon_type(ItemData.WeaponType.RANGED))


func test_cat_equip_respects_profession_weapon_rules() -> void:
	var wizard := ProfessionData.new()
	wizard.profession_name = "Wizard"
	wizard.allowed_weapon_types = [ItemData.WeaponType.BASH]

	var cat := CatCharacter.new()
	cat.name = "Test Wizard"
	cat.profession = wizard

	var staff := ItemData.new()
	staff.item_name = "Staff"
	staff.weapon_type = ItemData.WeaponType.BASH
	assert_true(cat.can_equip_item(staff))
	assert_true(cat.equip_item("RIGHT_HAND", staff))

	var sword := ItemData.new()
	sword.item_name = "Sword"
	sword.weapon_type = ItemData.WeaponType.BLADE
	assert_false(cat.can_equip_item(sword))
	assert_false(cat.equip_item("LEFT_HAND", sword))
	assert_eq(cat.get_equipped_item("LEFT_HAND"), null)


func test_both_hands_and_left_hand_mutual_exclusion() -> void:
	var cat := CatCharacter.new()
	var broadsword := ItemData.new()
	broadsword.item_name = "Broadsword"
	broadsword.item_type = ItemData.ItemType.WEAPON
	broadsword.equipment_slot = ItemData.EquipmentSlot.BOTH_HANDS
	broadsword.weapon_type = ItemData.WeaponType.BLADE
	broadsword.attack_bonus = 12

	var shield := ItemData.new()
	shield.item_name = "Buckler"
	shield.item_type = ItemData.ItemType.ARMOR
	shield.equipment_slot = ItemData.EquipmentSlot.LEFT_HAND
	shield.defense_bonus = 3
	shield.evasion_bonus = 6

	assert_true(cat.equip_item("LEFT_HAND", shield))
	assert_eq(cat.get_equipped_item("LEFT_HAND"), shield)

	# Equipping a BOTH_HANDS weapon automatically clears LEFT_HAND
	assert_eq(cat.get_conflicting_slots("RIGHT_HAND", broadsword), ["LEFT_HAND"] as Array[String])
	assert_true(cat.equip_item("RIGHT_HAND", broadsword))
	assert_true(cat.is_wielding_two_handed())
	assert_eq(cat.get_equipped_item("LEFT_HAND"), null)

	# Equipping a LEFT_HAND item while holding a BOTH_HANDS weapon clears RIGHT_HAND
	assert_eq(cat.get_conflicting_slots("LEFT_HAND", shield), ["RIGHT_HAND"] as Array[String])
	assert_true(cat.equip_item("LEFT_HAND", shield))
	assert_false(cat.is_wielding_two_handed())
	assert_eq(cat.get_equipped_item("RIGHT_HAND"), null)
	assert_eq(cat.get_equipped_item("LEFT_HAND"), shield)


func test_anyone_can_equip_shields_and_evasion_aggregates() -> void:
	var wizard := ProfessionData.new()
	wizard.profession_name = "Wizard"
	wizard.allowed_weapon_types = [ItemData.WeaponType.BASH]

	var cat := CatCharacter.new()
	cat.profession = wizard

	var buckler: ItemData = load("res://Data/Items/Equipment/ArmorShieldBuckler.tres") as ItemData
	assert_not_null(buckler)
	assert_true(cat.can_equip_item(buckler))
	assert_true(cat.equip_item("LEFT_HAND", buckler))
	assert_eq(cat.get_total_equipment_defense(), 3)
	assert_eq(cat.get_total_equipment_evasion(), 6)


func test_offhand_weapon_passive_only_excludes_attack_bonus() -> void:
	var cat := CatCharacter.new()
	var main_katana := ItemData.new()
	main_katana.item_name = "Shadow Katana"
	main_katana.item_type = ItemData.ItemType.WEAPON
	main_katana.equipment_slot = ItemData.EquipmentSlot.RIGHT_HAND
	main_katana.weapon_type = ItemData.WeaponType.BLADE
	main_katana.attack_bonus = 8

	var parrying_dagger := ItemData.new()
	parrying_dagger.item_name = "Steel Parrying Dagger"
	parrying_dagger.item_type = ItemData.ItemType.WEAPON
	parrying_dagger.equipment_slot = ItemData.EquipmentSlot.LEFT_HAND
	parrying_dagger.weapon_type = ItemData.WeaponType.BLADE
	parrying_dagger.attack_bonus = 6
	parrying_dagger.defense_bonus = 1
	parrying_dagger.speed_bonus = 1
	parrying_dagger.evasion_bonus = 5

	assert_true(cat.equip_item("RIGHT_HAND", main_katana))
	assert_true(cat.equip_item("LEFT_HAND", parrying_dagger))
	# Off-hand weapon ATK must NOT fold into main-hand equipment_bonus_attack; passive bonuses DO apply
	assert_eq(cat.get_total_equipment_attack(), 8)
	assert_eq(cat.get_total_equipment_defense(), 1)
	assert_eq(cat.equipment_bonus_speed, 1)
	assert_eq(cat.get_total_equipment_evasion(), 5)


func test_enchant_character_gear_boosts_once_and_recalculates() -> void:
	var cat := CatCharacter.new()
	cat.name = "Mochi"
	var sword := ItemData.new()
	sword.item_name = "Longsword"
	sword.item_type = ItemData.ItemType.WEAPON
	sword.equipment_slot = ItemData.EquipmentSlot.RIGHT_HAND
	sword.weapon_type = ItemData.WeaponType.BLADE
	sword.attack_bonus = 8
	assert_true(cat.equip_item("RIGHT_HAND", sword))
	assert_eq(cat.get_total_equipment_attack(), 8)

	var msg: String = SkillSpellDetailPopup.enchant_character_gear(cat, 3)
	assert_false(msg.is_empty())
	assert_eq(cat.get_total_equipment_attack(), 11)
	assert_eq(sword.attack_bonus, 8, "original resource must not be mutated")
	assert_eq(SkillSpellDetailPopup.enchant_character_gear(cat, 3), "", "cannot enchant the same piece twice")
