# res://tests/progression/test_equip_slot_choice.gd
extends GutTest
## Equipping a second one-handed weapon or a second accessory fills the empty slot,
## and offers a choice of which to replace when every slot is taken.


func _weapon(item_name: String, slot: ItemData.EquipmentSlot, weapon_type: ItemData.WeaponType = ItemData.WeaponType.BLADE) -> ItemData:
	var item := ItemData.new()
	item.item_name = item_name
	item.item_type = ItemData.ItemType.WEAPON
	item.equipment_slot = slot
	item.weapon_type = weapon_type
	return item


func _shield() -> ItemData:
	var item := ItemData.new()
	item.item_name = "Oak Shield"
	item.item_type = ItemData.ItemType.ARMOR
	item.equipment_slot = ItemData.EquipmentSlot.LEFT_HAND
	return item


func _ring(item_name: String) -> ItemData:
	var item := ItemData.new()
	item.item_name = item_name
	item.item_type = ItemData.ItemType.EQUIPMENT
	item.equipment_slot = ItemData.EquipmentSlot.ACCESSORY_1
	return item


func test_dagger_fills_empty_left_hand_next_to_katana() -> void:
	var cat := CatCharacter.new()
	var katana := _weapon("Katana", ItemData.EquipmentSlot.RIGHT_HAND)
	var dagger := _weapon("Iron Dagger", ItemData.EquipmentSlot.RIGHT_HAND)
	assert_true(cat.equip_item("RIGHT_HAND", katana))

	var options: Array[String] = cat.get_equip_slot_options(dagger)
	assert_eq(options, ["LEFT_HAND"] as Array[String])
	assert_true(cat.equip_item(options[0], dagger))
	assert_eq(cat.get_equipped_item("RIGHT_HAND"), katana, "katana stays in the right hand")
	assert_eq(cat.get_equipped_item("LEFT_HAND"), dagger)


func test_first_weapon_goes_to_its_own_hand() -> void:
	var cat := CatCharacter.new()
	assert_eq(cat.get_equip_slot_options(_weapon("Katana", ItemData.EquipmentSlot.RIGHT_HAND)), ["RIGHT_HAND"] as Array[String])
	assert_eq(cat.get_equip_slot_options(_weapon("Parrying Dagger", ItemData.EquipmentSlot.LEFT_HAND)), ["LEFT_HAND"] as Array[String])


func test_off_hand_weapon_fills_empty_right_hand() -> void:
	var cat := CatCharacter.new()
	assert_true(cat.equip_item("LEFT_HAND", _weapon("Parrying Dagger", ItemData.EquipmentSlot.LEFT_HAND)))
	assert_eq(cat.get_equip_slot_options(_weapon("Katana", ItemData.EquipmentSlot.RIGHT_HAND)), ["RIGHT_HAND"] as Array[String])


func test_both_hands_full_offers_both_hands() -> void:
	var cat := CatCharacter.new()
	assert_true(cat.equip_item("RIGHT_HAND", _weapon("Katana", ItemData.EquipmentSlot.RIGHT_HAND)))
	assert_true(cat.equip_item("LEFT_HAND", _weapon("Iron Dagger", ItemData.EquipmentSlot.RIGHT_HAND)))
	var mace := _weapon("Mace", ItemData.EquipmentSlot.RIGHT_HAND, ItemData.WeaponType.BASH)
	assert_eq(cat.get_equip_slot_options(mace), ["RIGHT_HAND", "LEFT_HAND"] as Array[String])

	# Picking the left hand replaces only the dagger.
	assert_eq(cat.get_conflicting_slots("LEFT_HAND", mace), ["LEFT_HAND"] as Array[String])


func test_shield_only_goes_in_the_left_hand() -> void:
	var cat := CatCharacter.new()
	assert_true(cat.equip_item("LEFT_HAND", _weapon("Iron Dagger", ItemData.EquipmentSlot.LEFT_HAND)))
	assert_eq(cat.get_equip_slot_options(_shield()), ["LEFT_HAND"] as Array[String])


func test_weapon_fills_right_hand_next_to_shield() -> void:
	var cat := CatCharacter.new()
	assert_true(cat.equip_item("LEFT_HAND", _shield()))
	assert_eq(cat.get_equip_slot_options(_weapon("Iron Dagger", ItemData.EquipmentSlot.LEFT_HAND)), ["RIGHT_HAND"] as Array[String])


func test_two_handed_weapon_has_one_option() -> void:
	var cat := CatCharacter.new()
	assert_true(cat.equip_item("RIGHT_HAND", _weapon("Katana", ItemData.EquipmentSlot.RIGHT_HAND)))
	var greatsword := _weapon("Greatsword", ItemData.EquipmentSlot.BOTH_HANDS)
	assert_eq(cat.get_equip_slot_options(greatsword), ["RIGHT_HAND"] as Array[String])


func test_one_hander_under_two_hander_offers_only_its_own_hand() -> void:
	var cat := CatCharacter.new()
	assert_true(cat.equip_item("RIGHT_HAND", _weapon("Greatsword", ItemData.EquipmentSlot.BOTH_HANDS)))
	assert_eq(cat.get_equip_slot_options(_weapon("Katana", ItemData.EquipmentSlot.RIGHT_HAND)), ["RIGHT_HAND"] as Array[String])


func test_ammo_stays_in_its_own_slot() -> void:
	var cat := CatCharacter.new()
	var arrows := _weapon("Iron Arrows", ItemData.EquipmentSlot.LEFT_HAND, ItemData.WeaponType.RANGED)
	assert_false(CatCharacter.fits_either_hand(arrows))
	assert_eq(cat.get_equip_slot_options(arrows), ["LEFT_HAND"] as Array[String])


func test_second_accessory_fills_empty_slot() -> void:
	var cat := CatCharacter.new()
	assert_eq(cat.get_equip_slot_options(_ring("Ring of Might")), ["ACCESSORY_1"] as Array[String])
	assert_true(cat.equip_item("ACCESSORY_1", _ring("Ring of Might")))
	assert_eq(cat.get_equip_slot_options(_ring("Keen Band")), ["ACCESSORY_2"] as Array[String])


func test_accessory_slot_two_item_fills_empty_slot_one() -> void:
	var cat := CatCharacter.new()
	assert_true(cat.equip_item("ACCESSORY_2", _ring("Ring of Might")))
	var relic := _ring("Old Relic")
	relic.equipment_slot = ItemData.EquipmentSlot.ACCESSORY_2
	assert_eq(cat.get_equip_slot_options(relic), ["ACCESSORY_1"] as Array[String])


func test_both_accessories_full_offers_both_slots() -> void:
	var cat := CatCharacter.new()
	assert_true(cat.equip_item("ACCESSORY_1", _ring("Ring of Might")))
	assert_true(cat.equip_item("ACCESSORY_2", _ring("Keen Band")))
	assert_eq(cat.get_equip_slot_options(_ring("Old Relic")), ["ACCESSORY_1", "ACCESSORY_2"] as Array[String])


func test_armor_has_one_option() -> void:
	var cat := CatCharacter.new()
	var helm := ItemData.new()
	helm.item_name = "Helm"
	helm.item_type = ItemData.ItemType.ARMOR
	helm.equipment_slot = ItemData.EquipmentSlot.HEAD
	assert_eq(cat.get_equip_slot_options(helm), ["HEAD"] as Array[String])
