# res://tests/progression/test_class_progression.gd
extends GutTest

const SHEET: String = """Class ID,Name,Aliases,Difficulty,Base XP,XP Growth,Max Level,HP Per VIT,HP Per Level,MP Per Level,Stat Points Per Level,Skill Points Per Level,Spell Points Per Level,Spells Unlock At Level,Auto Stat Gains,Milestone Every,Milestone Stat Points
1,Spartan,Fighter,1,360,1.40,50,3,4,0,4,6,0,0,"STR+1,VIT+1",5,2
8,Psynic,Psionic,3,495,1.5,20,2,2,2,4,1,5,3,"INT+1,VIT+1",5,3
"""


func test_parse_and_aliases() -> void:
	var t: Dictionary = ClassProgression.parse_csv_text(SHEET)
	assert_eq(t["spartan"]["base_xp"], 360)
	assert_eq(t["psionic"]["name"], "Psynic")
	assert_eq(t["psionic"]["max_level"], 20)
	assert_eq(t["spartan"]["auto_stat_gains"], { "strength": 1, "vitality": 1 })


func test_xp_curve_grows_and_harder_costs_more() -> void:
	var t: Dictionary = ClassProgression.parse_csv_text(SHEET)
	assert_eq(ClassProgression.xp_to_next_level(t["spartan"], 1), 252)
	assert_gt(ClassProgression.xp_to_next_level(t["spartan"], 5), ClassProgression.xp_to_next_level(t["spartan"], 4))
	assert_gt(ClassProgression.xp_to_next_level(t["psynic"], 5), ClassProgression.xp_to_next_level(t["spartan"], 5))


func test_points_milestone_and_spell_unlock() -> void:
	var t: Dictionary = ClassProgression.parse_csv_text(SHEET)
	assert_eq(ClassProgression.points_for_level(t["spartan"], 2), Vector3i(4, 6, 0))
	assert_eq(ClassProgression.points_for_level(t["spartan"], 5), Vector3i(6, 6, 0))
	assert_eq(ClassProgression.points_for_level(t["psynic"], 2), Vector3i(4, 1, 0)) # spellbook at 3
	assert_eq(ClassProgression.points_for_level(t["psynic"], 3), Vector3i(4, 1, 5))


func test_hp_mp() -> void:
	var t: Dictionary = ClassProgression.parse_csv_text(SHEET)
	assert_eq(ClassProgression.max_hp(t["spartan"], 20, 1), 60)
	assert_eq(ClassProgression.max_hp(t["spartan"], 20, 3), 68)
	assert_eq(ClassProgression.max_mp(t["psynic"], 10, 5, 2), 17)


func test_parse_stat_gains() -> void:
	assert_eq(ClassProgression.parse_stat_gains("str+1, dex+2,BAD+1, SPD-1"), { "strength": 1, "dexterity": 2, "speed": -1 })


func test_real_sheet_has_every_class_in_difficulty_order() -> void:
	ClassProgression.reload()
	var names: Array[String] = []
	var last_diff: int = 0
	for row: Dictionary in ClassProgression.all_classes():
		names.append(str(row["name"]))
		assert_true(int(row["difficulty"]) >= last_diff, "%s out of difficulty order" % row["name"])
		last_diff = int(row["difficulty"])
	for n: String in ["Spartan", "Shade", "Soulwright", "Archanist", "Warden", "Echo", "Maester", "Psynic", "Amazon", "Wizard", "Crusader", "Ronin", "Voidhand", "Ghostblade"]:
		assert_has(names, n)
	assert_eq(ClassProgression.for_class("Psionic")["name"], "Psynic")
	assert_eq(ClassProgression.for_class("Nope")["base_xp"], 450)


func test_cat_levels_by_class() -> void:
	ClassProgression.reload()
	var spartan := ProfessionData.new()
	spartan.profession_name = "Spartan"
	var cat := CatCharacter.new()
	cat.profession = spartan
	# Sheet wants 4 skill pts; with 2 known skills the per-level cap is 1 (half).
	cat.known_skills = [SkillData.new(), SkillData.new()]
	cat.max_xp = cat.get_required_xp_for_level(1)
	assert_eq(cat.max_xp, 252)
	var str_before: int = cat.strength
	cat.add_xp(251)
	assert_eq(cat.level, 1)
	cat.add_xp(1)
	assert_eq(cat.level, 2)
	assert_eq(cat.strength, str_before + 1)
	assert_eq(cat.unspent_stat_points, 4)
	assert_eq(cat.unspent_skill_points, 1)
	assert_eq(cat.unspent_spell_points, 0)
	assert_eq(cat.max_hp, cat.vitality * 3 + 4)


func test_skill_spell_grant_capped_at_half_known() -> void:
	var cat := CatCharacter.new()
	cat.known_skills = [SkillData.new(), SkillData.new()]
	cat.known_spells = [SpellData.new()]
	# Raw sheet would give more; cap: 2 skills → 1, 1 spell → 0.
	cat.unspent_skill_points = 0
	cat.unspent_spell_points = 0
	# Simulate a fat grant through the same helper used by grant_level_points.
	assert_eq(cat._capped_ability_grant(6, 2), 1)
	assert_eq(cat._capped_ability_grant(5, 1), 0)
	assert_eq(cat._capped_ability_grant(5, 0), 0)
	assert_eq(cat._capped_ability_grant(3, 4), 2)
	assert_eq(cat._capped_ability_grant(1, 4), 1)


func test_only_first_threshold_discounted_for_all_classes() -> void:
	var targets: Dictionary = {360: 252, 396: 277, 432: 302, 486: 340, 540: 378}
	for row: Dictionary in ClassProgression.all_classes():
		var base: int = row["base_xp"]
		assert_eq(ClassProgression.xp_to_next_level(row, 1), targets[base])
		for level: int in range(2, 50):
			assert_eq(ClassProgression.xp_to_next_level(row, level), int(base * pow(float(level), 1.4)))


func test_first_discount_preserves_earned_xp_and_grants_level_once() -> void:
	var cat: CatCharacter = CatCharacter.new()
	cat.profession = load("res://Data/Classes/Spartan.tres")
	cat.max_xp = 360
	cat.current_xp = 180
	cat.refresh_xp_curve()
	assert_eq(cat.current_xp, 180)
	assert_eq(cat.max_xp, 252)
	cat.max_xp = 360
	cat.current_xp = 280
	cat.refresh_xp_curve()
	cat.refresh_xp_curve()
	assert_eq(cat.level, 2)
	assert_eq(cat.current_xp, 28)
	assert_eq(cat.pending_level_rolls, 1)
	assert_eq(cat.max_xp, cat.get_required_xp_for_level(2))
