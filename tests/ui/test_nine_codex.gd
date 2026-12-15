# res://tests/ui/test_nine_codex.gd
extends GutTest
## Ask Nine reads the compiled spell, skill, and status catalogs (the CSV sheets) plus the seven stats.


func test_spell_level_and_class_requirements() -> void:
	var dart: NineCodexEntry = NineCodex.find_entry(NineCodex.Tab.SPELLS, "sp_plasma_dart")
	assert_not_null(dart)
	assert_eq(dart.title, "Plasma Dart")
	assert_false(dart.summary.is_empty())
	assert_not_null(dart.icon)
	var learned: String = NineCodex.fact_value(dart, "Learned by")
	assert_string_contains(learned, "Archanist at level 1")
	assert_string_contains(learned, "Echo at level 3")
	assert_string_contains(learned, "Ronin at level 5")
	assert_eq(NineCodex.fact_value(dart, "Minimum level"), "1")
	assert_eq(NineCodex.fact_value(dart, "Scales with"), "Intelligence")

	var cryo: NineCodexEntry = NineCodex.find_entry(NineCodex.Tab.SPELLS, "sp_cryo_blast")
	var cryo_learned: String = NineCodex.fact_value(cryo, "Learned by")
	assert_string_contains(cryo_learned, "Archanist at level 7")
	assert_false(cryo_learned.contains("Wizard"), "class-locked Archanist spells stay off Wizard")
	assert_false(cryo_learned.contains("Echo"))
	assert_eq(NineCodex.fact_value(cryo, "Status"), "Speed Down III")


func test_skill_class_and_breed_requirements() -> void:
	var strike: NineCodexEntry = NineCodex.find_entry(NineCodex.Tab.SKILLS, "sk_super_strike")
	assert_string_contains(NineCodex.fact_value(strike, "Learned by"), "Spartan")
	var spit: NineCodexEntry = NineCodex.find_entry(NineCodex.Tab.SKILLS, "sk_acid_spit")
	assert_eq(NineCodex.fact_value(spit, "Learned by"), "Savannah")
	var lockpick: NineCodexEntry = NineCodex.find_entry(NineCodex.Tab.SKILLS, "sk_lockpicking")
	var who: String = NineCodex.fact_value(lockpick, "Learned by")
	assert_string_contains(who, "Shade")
	assert_string_contains(who, "Bobtail")


func test_status_lists_the_cure() -> void:
	var poison: NineCodexEntry = NineCodex.find_entry(NineCodex.Tab.STATUS, "eff_poison_1")
	assert_not_null(poison)
	assert_string_contains(poison.summary.to_lower(), "poison")
	var cure: String = NineCodex.fact_value(poison, "Cure")
	assert_string_contains(cure, "Cleanse")
	assert_string_contains(cure, "Antidote")
	var shield: NineCodexEntry = NineCodex.find_entry(NineCodex.Tab.STATUS, "eff_defense_up_1")
	assert_string_contains(NineCodex.fact_value(shield, "Cure"), "Dispel")


func test_stats_cover_the_sheet() -> void:
	var stats: Array[NineCodexEntry] = NineCodex.entries(NineCodex.Tab.STATS)
	assert_eq(stats.size(), 7)
	var strength: NineCodexEntry = NineCodex.find_entry(NineCodex.Tab.STATS, "STR")
	assert_eq(strength.title, "Strength")
	assert_eq(strength.mark, "STR")
	assert_string_contains(strength.summary.to_lower(), "melee")
	assert_string_contains(strength.body.to_lower(), "thrown")


func test_every_row_has_a_title_and_a_one_line_summary() -> void:
	assert_gte(NineCodex.entries(NineCodex.Tab.SPELLS).size(), 24)
	assert_gte(NineCodex.entries(NineCodex.Tab.SKILLS).size(), 22)
	assert_gte(NineCodex.entries(NineCodex.Tab.STATUS).size(), 60)
	var tabs: Array[int] = [NineCodex.Tab.SPELLS, NineCodex.Tab.SKILLS, NineCodex.Tab.STATS, NineCodex.Tab.STATUS]
	for tab: int in tabs:
		for entry: NineCodexEntry in NineCodex.entries(tab):
			assert_false(entry.title.is_empty(), entry.id)
			assert_false(entry.summary.is_empty(), entry.id)
			assert_false(entry.summary.contains("\n"), entry.id)


const MENU_SCENE: PackedScene = preload("res://Scenes/GameMenus/HudNineMenu.tscn")


func test_menu_opens_on_spells_and_switches_tabs() -> void:
	var menu := MENU_SCENE.instantiate() as HudNineMenu
	add_child_autofree(menu)
	menu.open_menu()
	assert_true(menu.is_open)
	assert_true(get_tree().paused)
	assert_gt(menu.get_node(^"%List").get_child_count(), 0)
	var title: Label = menu.get_node(^"%DetailTitle") as Label
	assert_false(title.text.is_empty())
	menu.show_tab(NineCodex.Tab.STATUS)
	var first: NineCodexRow = menu.get_node(^"%List").get_child(0) as NineCodexRow
	assert_eq(first.entry.id, "eff_accuracy_up_1")
	menu.show_tab(NineCodex.Tab.STATS)
	assert_eq(menu.get_node(^"%List").get_child_count(), 7)
	menu.close_menu()
	assert_false(menu.is_open)
	assert_false(get_tree().paused)
