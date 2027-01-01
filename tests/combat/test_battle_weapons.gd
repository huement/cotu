# res://tests/combat/test_battle_weapons.gd
extends GutTest
## Battle weapon data + first-person swing clips: Bloody Ax, knives, shields, spears, multi-hit.

const ANIMATOR_SCENE: String = "res://Scenes/3D/weapon_animatior.tscn"


func test_bloody_ax_is_two_handed_boss_trophy() -> void:
	var ax: ItemData = load("res://Data/Items/Equipment/WeapBloodyAx.tres") as ItemData
	assert_not_null(ax)
	assert_true(ax.is_two_handed())
	assert_eq(ax.swing_anim, "ax_swing")
	assert_eq(ax.effect_stat, "strength")
	assert_gt(ax.effect_amount, 0.0)
	assert_true(ax.granted_status_effects.has("eff_attack_up_2"))
	assert_true(ResourceLoader.exists(CombatManager.BOSS_TROPHY_WEAPON_PATH))


func test_daggers_and_short_swords_use_knife_swing() -> void:
	for path: String in [
		"res://Data/Items/Equipment/WeapShadeRegularOffhand.tres",
		"res://Data/Items/Equipment/WeapShadeAdvancedOffhand.tres",
		"res://Data/Items/Equipment/WeapShadeAdvancedPrimary.tres",
		"res://Data/Items/Equipment/WeapWardenRegularBackup.tres",
		"res://Data/Items/Equipment/WeapGhostbladeAdvancedBackup.tres",
	]:
		var item: ItemData = load(path) as ItemData
		assert_eq(item.swing_anim, "knife_swing", path)


func test_is_knife_and_is_shield() -> void:
	var dagger := ItemData.new()
	dagger.item_name = "Rusty Dagger"
	dagger.item_type = ItemData.ItemType.WEAPON
	dagger.weapon_type = ItemData.WeaponType.BLADE
	dagger.equipment_slot = ItemData.EquipmentSlot.LEFT_HAND
	assert_true(dagger.is_knife())
	assert_false(dagger.is_shield())

	var sword := ItemData.new()
	sword.item_name = "Longsword"
	sword.item_type = ItemData.ItemType.WEAPON
	sword.weapon_type = ItemData.WeaponType.BLADE
	assert_false(sword.is_knife())

	var buckler: ItemData = load("res://Data/Items/Equipment/ArmorShieldBuckler.tres") as ItemData
	assert_true(buckler.is_shield())
	var kite: ItemData = load("res://Data/Items/Equipment/ArmorCrusaderRegularShield.tres") as ItemData
	assert_true(kite.is_shield())


func test_amazon_and_crusader_start_with_spears() -> void:
	for cls: String in ["Amazon", "Crusader"]:
		var found_spear: bool = false
		for item: ItemData in StarterKit.items_for_class(cls):
			if item.is_weapon() and item.swing_anim == "lance_swing":
				found_spear = true
		assert_true(found_spear, "%s starter kit has a spear / lance" % cls)
	assert_true(GameState.TEST_PARTY_KEEP_CLASS_SWING_ANIMS.has("lance_swing"))


func test_animator_falls_back_and_restarts_repeated_clip() -> void:
	var animator: WeaponAnimator = (load(ANIMATOR_SCENE) as PackedScene).instantiate() as WeaponAnimator
	add_child_autofree(animator)
	var player: AnimationPlayer = animator.animation_player

	# Missing clips fall back instead of doing nothing.
	if not player.has_animation("ax_swing"):
		assert_eq(animator.resolve_clip("ax_swing"), "sword_swing")
	if not player.has_animation("knife_swing") and not player.has_animation("dagger_swing"):
		assert_eq(animator.resolve_clip("knife_swing"), "katana_swing")
	assert_eq(animator.resolve_clip("lance_swing"), "lance_swing")

	# A second strike with the same clip restarts it.
	animator.play_swing("sword_swing")
	player.advance(0.2)
	assert_gt(player.current_animation_position, 0.1)
	animator.play_swing("sword_swing")
	assert_almost_eq(player.current_animation_position, 0.0, 0.001)
	assert_true(animator.visible)


func test_lutes_swing_with_lute_swing() -> void:
	# Compiled CSV rows plus the old hand-made copies (Lute.tres, SonicSynth.tres) that the debug menu lists.
	for path: String in [
		"res://Data/Items/Equipment/WeapEchoRegularPrimary.tres",
		"res://Data/Items/Equipment/WeapEchoAdvancedPrimary.tres",
		"res://Data/Items/Equipment/Lute.tres",
		"res://Data/Items/Equipment/SonicSynth.tres",
	]:
		var item: ItemData = load(path) as ItemData
		assert_not_null(item, path)
		assert_eq(item.get_swing_anim(), "lute_swing", path)
	# A lute with no swing_anim and no compiled twin still gets the lute clip from its name.
	var loose := ItemData.new()
	loose.item_name = "Travelling Lute"
	assert_eq(loose.get_swing_anim(), "lute_swing")


func test_animator_has_lute_swing_clip() -> void:
	var animator: WeaponAnimator = (load(ANIMATOR_SCENE) as PackedScene).instantiate() as WeaponAnimator
	add_child_autofree(animator)
	assert_eq(animator.resolve_clip("lute_swing"), "lute_swing")


func test_crescent_staff_switches_model_and_keeps_staff_bash() -> void:
	var staff: ItemData = load("res://Data/Items/Equipment/WeapCrescentStaff.tres") as ItemData
	assert_true(staff.is_two_handed())
	assert_eq(staff.effects, "Amplify")
	assert_eq(staff.effect_amount, 1.5)
	assert_not_null(staff.icon)
	var animator: WeaponAnimator = (load(ANIMATOR_SCENE) as PackedScene).instantiate() as WeaponAnimator
	add_child_autofree(animator)
	animator.play_swing(staff.get_swing_anim())
	assert_eq(animator.animation_player.current_animation, "staff_bash")
	assert_true(animator.get_node("Pivot/CrescentStaffModel/crescent_staff").is_visible_in_tree())
	assert_false(animator.get_node("Pivot/StaffModel").visible)
	animator.play_swing("staff_bash")
	assert_true(animator.get_node("Pivot/StaffModel/wooden_staff").is_visible_in_tree())
	assert_false(animator.get_node("Pivot/CrescentStaffModel").visible)


func test_lake_boss_prize_survives_full_inventory() -> void:
	var original: Inventory = GameState.inventory
	var pending: Dictionary = GameState.take_boss_rewards()
	GameState.inventory = Inventory.new()
	GameState.register_boss_rewards(0, 0, "res://Data/Items/Equipment/WeapCrescentStaff.tres")
	var drops: Array[ItemData] = CombatManager._grant_boss_rewards()
	assert_eq(drops[0].item_id, "weap_crescent_staff")
	assert_eq(GameState.inventory.get_item_count("weap_crescent_staff"), 1)
	var pack: Inventory = Inventory.new()
	pack.max_slots = 1
	pack.add_item(GameState.CAMP_KIT)
	pack.add_boss_equipment(drops[0])
	assert_eq(pack.get_item_count("weap_crescent_staff"), 1)
	assert_eq(pack.get_item_count("item_camp_kit"), 1)
	assert_true(GameState.pending_boss_rewards.is_empty())
	GameState.inventory = original
	GameState.pending_boss_rewards = pending
