# res://Scripts/Progression/CharacterCreation.gd
class_name CharacterCreation
extends RefCounted
## Rules for making a new character. Static and side-effect free; the Character Creator
## screens (Scripts/UI/CharacterCreator/) only call into this. Tests: tests/progression/test_character_creation.gd
##
##   1. Choose a class available to the race. Training replaces the class focus base.
##   2. Pick starting spells / class skills; name the character.
##   3. CREATE → one irrevocable 1d6 birth roll. Face value goes to the class primary stat;
##      5/6 also bank skill/spell points for the first level-up. Then build_character() → roster.

const RACES_DIR: String = "res://Data/Races/"
const CLASSES_DIR: String = "res://Data/Classes/"
const FUR_DIR: String = "res://Data/Furs/"
const PORTRAIT_DIR: String = "res://Data/Portraits/"
const FALLBACK_PORTRAIT: String = "res://ui/LOGOS/arcanum_crest_100.png"
const CLASS_TEXT_CSV: String = "res://Data/Character_Classes.csv"

const STATS: Array[String] = ["strength", "intelligence", "piety", "vitality", "dexterity", "speed", "personality"]
const STAT_SHORT: Dictionary = {
	"strength": "STR", "intelligence": "INT", "piety": "PIE", "vitality": "VIT",
	"dexterity": "DEX", "speed": "SPD", "personality": "PER",
}
const STAT_LONG: Dictionary = {
	"strength": "Strength", "intelligence": "Intelligence", "piety": "Piety", "vitality": "Vitality",
	"dexterity": "Dexterity", "speed": "Speed", "personality": "Personality",
}

## Birth roll is a single d6 (face 1..6).
const BONUS_DICE: int = 1
## No stat can go above this at creation.
const STAT_CAP: int = 18
const NAME_MAX_LENGTH: int = 16
## Fallback for unknown professions.
const DEFAULT_PRIMARY_STAT: String = "vitality"

static var _class_text: Dictionary = {}


# ------------------------------------------------------------------------------
# Data
# ------------------------------------------------------------------------------
## Every race, alphabetical.
static func all_races() -> Array[CatBreed]:
	var result: Array[CatBreed] = []
	for res: Resource in AbilityLibrary.load_all(RACES_DIR):
		if res is CatBreed:
			result.append(res as CatBreed)
	result.sort_custom(func(a: CatBreed, b: CatBreed) -> bool: return a.breed_name < b.breed_name)
	return result


## Every class, easiest -> hardest (Data/Class_Progression.csv order, unknown classes last).
static func all_classes() -> Array[ProfessionData]:
	var result: Array[ProfessionData] = []
	for res: Resource in AbilityLibrary.load_all(CLASSES_DIR):
		if res is ProfessionData:
			result.append(res as ProfessionData)
	result.sort_custom(func(a: ProfessionData, b: ProfessionData) -> bool:
		var oa: int = class_order(a)
		var ob: int = class_order(b)
		return oa < ob if oa != ob else a.profession_name < b.profession_name)
	return result


static func class_order(prof: ProfessionData) -> int:
	var row: Dictionary = ClassProgression.for_class(prof.profession_name)
	return int(row.get("order", 999))


static func max_bonus() -> int:
	return 6


static func min_bonus() -> int:
	return 1


# ------------------------------------------------------------------------------
# Stats
# ------------------------------------------------------------------------------
## { "strength": 12, ... } straight from the race.
static func base_stats(breed: CatBreed) -> Dictionary:
	var out: Dictionary = {}
	for stat: String in STATS:
		out[stat] = int(breed.get("base_" + stat)) if breed != null else 8
	return out


## Focus, Optimum, Try Hard and Standard races. Omitted races cannot start this class.
const TRAINING: Dictionary = {
	"Spartan": ["STR", ["Bengal", "Bobcat", "Savannah"], ["Tabby"], ["Bobtail", "Liger", "Ocelot", "Persian"]],
	"Shade": ["DEX", ["Bobtail", "Savannah"], ["Tabby"], ["Abyssinian", "Bengal", "Liger", "Ocelot", "Siamese"]],
	"Soulwright": ["PIE", ["Persian"], ["Tabby", "Siamese"], ["Bobcat", "Bobtail", "Ocelot", "Sphynx", "Abyssinian"]],
	"Archanist": ["INT", ["Abyssinian", "Siamese"], ["Tabby"], ["Liger", "Ocelot", "Bobtail", "Persian"]],
	"Warden": ["DEX", ["Bobtail"], ["Bengal", "Tabby"], ["Abyssinian", "Bobcat", "Savannah", "Liger", "Ocelot"]],
	"Echo": ["PER", ["Bobtail"], ["Liger", "Ocelot", "Tabby"], ["Siamese", "Abyssinian", "Persian", "Savannah", "Bengal"]],
	"Maester": ["INT", ["Abyssinian"], ["Bengal", "Liger", "Ocelot", "Tabby"], ["Siamese", "Bobtail"]],
	"Psynic": ["INT", ["Sphynx"], ["Abyssinian"], ["Siamese", "Persian", "Liger"]],
	"Amazon": ["STR", ["Savannah"], ["Bobcat", "Tabby"], ["Bengal", "Bobtail", "Persian", "Liger"]],
	"Wizard": ["INT", ["Sphynx"], ["Liger", "Ocelot", "Tabby"], ["Abyssinian", "Siamese", "Persian"]],
	"Crusader": ["STR", ["Bobcat"], ["Persian", "Tabby"], ["Bengal", "Savannah", "Ocelot"]],
	"Ronin": ["STR", ["Bengal"], ["Savannah", "Tabby"], ["Bobcat", "Liger"]],
	"Voidhand": ["DEX", ["Bobtail"], ["Siamese"], ["Bobcat", "Bengal", "Savannah"]],
	"Ghostblade": ["DEX", ["Bobtail"], ["Bengal", "Tabby"], ["Abyssinian", "Savannah", "Siamese"]],
}


static func primary_stat(prof: ProfessionData) -> String:
	if prof == null or not TRAINING.has(prof.profession_name):
		return DEFAULT_PRIMARY_STAT
	return ClassProgression.STAT_KEYS[TRAINING[prof.profession_name][0]]


static func training_bonus(breed: CatBreed, prof: ProfessionData) -> int:
	if breed == null or prof == null or not TRAINING.has(prof.profession_name):
		return 0
	var row: Array = TRAINING[prof.profession_name]
	if breed.breed_name in row[1]:
		return 2
	if breed.breed_name in row[2]:
		return 1
	if breed.breed_name in row[3]:
		return 0
	return -1


static func training_label(breed: CatBreed, prof: ProfessionData) -> String:
	return ["Locked", "Standard", "Try Hard (+2 at level 11)", "Optimum"][training_bonus(breed, prof) + 1]


static func lock_message(breed: CatBreed, prof: ProfessionData) -> String:
	var optimum: Array = TRAINING[prof.profession_name][1]
	return "%s cannot train as %s. Try %s." % [breed.breed_name, prof.profession_name, " or ".join(optimum)]


static func trained_stats(breed: CatBreed, prof: ProfessionData) -> Dictionary:
	var result: Dictionary = base_stats(breed)
	if is_class_reachable(breed, prof):
		result[primary_stat(prof)] = 10 + training_bonus(breed, prof)
	return result


static func is_class_reachable(breed: CatBreed, prof: ProfessionData) -> bool:
	return breed != null and prof != null and training_bonus(breed, prof) >= 0


## Birth die outcomes: { "stat": int, "ability": int }.
## 1–4 → +face primary; 5 → +5 primary +1 ability; 6 → +6 primary +2 ability.
static func creation_bonus_for_roll(face: int) -> Dictionary:
	var r: int = clampi(face, 1, 6)
	if r <= 4:
		return { "stat": r, "ability": 0 }
	if r == 5:
		return { "stat": 5, "ability": 1 }
	return { "stat": 6, "ability": 2 }


## Rolls the birth die: [d6].
static func roll_bonus_dice(rng: RandomNumberGenerator = null) -> Array[int]:
	var face: int = rng.randi_range(1, 6) if rng != null else randi_range(1, 6)
	return [face]


static func sum_dice(dice: Array[int]) -> int:
	var total: int = 0
	for d: int in dice:
		total += d
	return total


## Allocation + final stats after applying a birth face to the class primary.
## Returns { "allocation": Dictionary, "stats": Dictionary, "ability": int, "face": int, "primary": String }.
static func apply_birth_roll(breed: CatBreed, prof: ProfessionData, face: int) -> Dictionary:
	var primary: String = primary_stat(prof)
	var bonus: Dictionary = creation_bonus_for_roll(face)
	var base: Dictionary = base_stats(breed)
	var desired: int = mini(STAT_CAP, int(trained_stats(breed, prof)[primary]) + int(bonus["stat"]))
	# Signed delta retains the existing roster format even for a high racial base.
	var alloc: Dictionary = {}
	alloc[primary] = desired - int(base[primary])
	return {
		"allocation": alloc,
		"stats": apply_allocation(breed, alloc),
		"ability": int(bonus["ability"]),
		"face": clampi(face, 1, 6),
		"primary": primary,
	}


## Stats after adding `allocation` ({ "strength": 2 }) to the race base.
static func apply_allocation(breed: CatBreed, allocation: Dictionary) -> Dictionary:
	var out: Dictionary = base_stats(breed)
	for stat: String in STATS:
		out[stat] = int(out[stat]) + int(allocation.get(stat, 0))
	return out


static func points_spent(allocation: Dictionary) -> int:
	var total: int = 0
	for stat: String in STATS:
		total += maxi(0, int(allocation.get(stat, 0)))
	return total


## A level-1 character of this race / class with no abilities yet (for the ability rules).
static func preview_character(breed: CatBreed, prof: ProfessionData, stats: Dictionary = {}) -> CatCharacter:
	var cat := CatCharacter.new()
	cat.breed = breed
	cat.profession = prof
	cat.level = 1
	var s: Dictionary = stats if not stats.is_empty() else trained_stats(breed, prof)
	for stat: String in STATS:
		cat.set(stat, int(s.get(stat, 8)))
	cat.abilities_initialized = true
	cat.known_spells = []
	cat.known_skills = []
	cat._calculate_vitals()
	return cat


## Tier-1 spells this class can start with (empty when the spellbook opens later / no magic).
static func spell_choices(breed: CatBreed, prof: ProfessionData) -> Array[SpellData]:
	return AbilityRules.learnable_spells(preview_character(breed, prof), AbilityLibrary.all_spells())


## Class skills this class can start with (race skills are free, see race_skills()).
static func skill_choices(breed: CatBreed, prof: ProfessionData) -> Array[SkillData]:
	var result: Array[SkillData] = []
	var cname: String = prof.profession_name.to_upper() if prof != null else ""
	for s: SkillData in AbilityLibrary.all_skills():
		for c: String in s.assigned_classes:
			if c.strip_edges().to_upper() == cname:
				result.append(s)
				break
	return result


## Skills every member of the race knows from the start.
static func race_skills(breed: CatBreed) -> Array[SkillData]:
	var result: Array[SkillData] = []
	var race: String = breed.breed_name.to_upper() if breed != null else ""
	for s: SkillData in AbilityLibrary.all_skills():
		for r: String in s.assigned_races:
			if r.strip_edges().to_upper() == race:
				result.append(s)
				break
	return result


## Everything known from the start without using a pick: race skills + the class's innate skills.
static func free_skills(breed: CatBreed, prof: ProfessionData) -> Array[SkillData]:
	var result: Array[SkillData] = race_skills(breed)
	if prof != null:
		for s: SkillData in AbilityRules.innate_skills(prof.profession_name):
			if not result.has(s):
				result.append(s)
	return result


static func spell_pick_count(breed: CatBreed, prof: ProfessionData) -> int:
	return mini(AbilityRules.STARTER_SPELLS, spell_choices(breed, prof).size())


## Free class-skill picks (a class skill that is already free doesn't count).
static func skill_pick_count(breed: CatBreed, prof: ProfessionData) -> int:
	var free: Array[SkillData] = free_skills(breed, prof)
	var open: int = 0
	for s: SkillData in skill_choices(breed, prof):
		if not free.has(s):
			open += 1
	return mini(AbilityRules.STARTER_CLASS_SKILLS, open)


## Default picks: the first N choices (what the old automatic starter set gave).
static func default_spell_picks(breed: CatBreed, prof: ProfessionData) -> Array[SpellData]:
	var picks: Array[SpellData] = []
	for s: SpellData in spell_choices(breed, prof):
		if picks.size() >= spell_pick_count(breed, prof):
			break
		picks.append(s)
	return picks


static func default_skill_picks(breed: CatBreed, prof: ProfessionData) -> Array[SkillData]:
	var picks: Array[SkillData] = []
	var free: Array[SkillData] = free_skills(breed, prof)
	var choices: Array[SkillData] = skill_choices(breed, prof)
	# Prefer a COMBAT skill (usable in the first fight), then anything else.
	choices.sort_custom(func(a: SkillData, b: SkillData) -> bool:
		return int(a.skill_type == SkillData.SkillType.COMBAT) > int(b.skill_type == SkillData.SkillType.COMBAT))
	for s: SkillData in choices:
		if picks.size() >= skill_pick_count(breed, prof):
			break
		if not free.has(s):
			picks.append(s)
	return picks


# ------------------------------------------------------------------------------
# Building
# ------------------------------------------------------------------------------
## Problems that block advancing past race/class or CREATE before the birth roll (empty = ok).
## Does not require bonus_dice — those are rolled on CREATE.
static func validate_selection(draft: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var breed: CatBreed = draft.get("breed") as CatBreed
	var prof: ProfessionData = draft.get("profession") as ProfessionData
	if breed == null:
		problems.append("Choose a race.")
	if prof == null:
		problems.append("Choose a class.")
	if breed == null or prof == null:
		return problems
	if not is_class_reachable(breed, prof):
		return [lock_message(breed, prof)]
	var spells: Array = draft.get("spells", []) as Array
	var skills: Array = draft.get("skills", []) as Array
	if spells.size() != spell_pick_count(breed, prof):
		problems.append("Choose %d starting spell(s)." % spell_pick_count(breed, prof))
	if skills.size() != skill_pick_count(breed, prof):
		problems.append("Choose %d starting skill(s)." % skill_pick_count(breed, prof))
	if clean_name(str(draft.get("name", ""))).is_empty():
		problems.append("Give your character a name.")
	return problems


## Full CREATE validation (selection + birth die present + valid face).
static func validate_draft(draft: Dictionary) -> Array[String]:
	var problems: Array[String] = validate_selection(draft)
	if not problems.is_empty():
		return problems
	var dice: Array = draft.get("bonus_dice", []) as Array
	if dice.is_empty():
		problems.append("Birth die has not been rolled.")
	elif dice.size() != 1 and not bool(draft.get("legacy_roll", false)):
		problems.append("Invalid birth die.")
	else:
		for face: Variant in dice:
			if not face is int or int(face) < 1 or int(face) > 6:
				problems.append("Invalid birth die.")
				break
	return problems


static func clean_name(raw: String) -> String:
	var n: String = raw.strip_edges().replace("\n", " ")
	return n.left(NAME_MAX_LENGTH)


## Makes (or, with `into`, rebuilds an unlocked roster character in place) a level-1 character.
## draft: { name, breed, profession, bonus_dice: Array[int], allocation, ability_points?, spells, skills }
static func build_character(draft: Dictionary, into: CatCharacter = null) -> CatCharacter:
	var breed: CatBreed = draft.get("breed") as CatBreed
	var prof: ProfessionData = draft.get("profession") as ProfessionData
	if not is_class_reachable(breed, prof):
		return null
	var cat: CatCharacter = into if into != null else CatCharacter.new()
	cat.name = clean_name(str(draft.get("name", "")))
	cat.breed = breed
	cat.profession = prof
	cat.portrait_path = resolved_portrait_path(prof)
	cat.portrait = null
	cat.level = 1
	cat.use_race_training = into == null or not bool(draft.get("legacy_roll", false))
	cat.current_xp = 0
	cat.max_xp = ClassProgression.xp_to_next_level(cat.get_class_progression(), 1)
	cat.unspent_stat_points = 0
	cat.pending_level_rolls = 0
	cat.bonus_max_hp_percent = 0.0
	cat.ability_ranks = {}
	var dice: Array[int] = []
	dice.assign(draft.get("bonus_dice", []) as Array)
	cat.creation_dice = dice
	var alloc: Dictionary = (draft.get("allocation", {}) as Dictionary).duplicate()
	var ability_bank: int = int(draft.get("ability_points", 0))
	if not dice.is_empty() and cat.use_race_training:
		var birth: Dictionary = apply_birth_roll(breed, prof, int(dice[0]))
		alloc = (birth["allocation"] as Dictionary).duplicate()
		ability_bank = int(birth["ability"])
	cat.creation_allocation = alloc
	var stats: Dictionary = apply_allocation(breed, alloc)
	for stat: String in STATS:
		cat.set(stat, int(stats[stat]))
	var split: Vector2i = LevelUpDice.split_ability_points(
		ability_bank,
		(draft.get("skills", []) as Array).size() + race_skills(breed).size(),
		(draft.get("spells", []) as Array).size())
	cat.unspent_skill_points = split.x
	cat.unspent_spell_points = split.y

	var spells: Array[Resource] = []
	for s: Variant in draft.get("spells", []):
		if s is SpellData and not spells.has(s):
			spells.append(s)
	var skills: Array[Resource] = []
	for s: SkillData in race_skills(breed):
		skills.append(s)
	for s: Variant in draft.get("skills", []):
		if s is SkillData and not skills.has(s):
			skills.append(s)
	cat.known_spells = spells
	cat.known_skills = skills
	AbilityRules.grant_innate_skills(cat)
	cat.abilities_initialized = true
	cat.is_front_row = true
	cat._calculate_vitals()
	cat.stats.health = cat.stats.max_health
	cat.current_hp = cat.stats.max_health
	cat.current_energy = cat.max_energy
	return cat


## The draft that recreates `cat` (for editing an unlocked roster character).
static func draft_from_character(cat: CatCharacter) -> Dictionary:
	var spells: Array = []
	for s: Resource in cat.known_spells:
		spells.append(s)
	var skills: Array = []
	var free: Array[SkillData] = free_skills(cat.breed as CatBreed, cat.profession as ProfessionData)
	for s: Resource in cat.known_skills:
		if not free.has(s):
			skills.append(s)
	var alloc: Dictionary = cat.creation_allocation.duplicate()
	var dice: Array[int] = []
	dice.assign(cat.creation_dice)
	return {
		"name": cat.name,
		"legacy_roll": not cat.use_race_training,
		"breed": cat.breed,
		"profession": cat.profession,
		"bonus_dice": dice,
		"bonus_pool": sum_dice(dice),
		"allocation": alloc,
		"ability_points": cat.unspent_skill_points + cat.unspent_spell_points,
		"spells": spells,
		"skills": skills,
	}


# ------------------------------------------------------------------------------
# Art + text
# ------------------------------------------------------------------------------
static func fur_path_for(breed: CatBreed) -> String:
	if breed == null:
		return ""
	var path: String = FUR_DIR + breed.breed_name.to_lower() + ".png"
	return path if ResourceLoader.exists(path) else ""


## Data/Portraits/<Class>.png, or "" when that class has no portrait yet.
static func portrait_path_for(prof: ProfessionData) -> String:
	if prof == null:
		return ""
	var files: Dictionary = _portrait_files()
	var names: Array[String] = [prof.profession_name, str(ClassProgression.for_class(prof.profession_name).get("name", ""))]
	for n: String in names:
		var key: String = n.strip_edges().to_lower()
		if not key.is_empty() and files.has(key):
			return str(files[key])
	return ""


static var _portraits: Dictionary = {}


## lower-case base name -> res:// path for every PNG in PORTRAIT_DIR (export-safe listing).
static func _portrait_files() -> Dictionary:
	if not _portraits.is_empty():
		return _portraits
	var raw: PackedStringArray = ResourceLoader.list_directory(PORTRAIT_DIR)
	if raw.is_empty():
		var da: DirAccess = DirAccess.open(PORTRAIT_DIR)
		if da != null:
			raw = da.get_files()
	for f: String in raw:
		var clean: String = f.trim_suffix(".remap").trim_suffix(".import")
		if clean.get_extension().to_lower() == "png":
			_portraits[clean.get_basename().to_lower()] = PORTRAIT_DIR + clean
	return _portraits


## The class portrait path, or the Arcanum crest while that class has no portrait yet.
static func resolved_portrait_path(prof: ProfessionData) -> String:
	var path: String = portrait_path_for(prof)
	return path if not path.is_empty() else FALLBACK_PORTRAIT


static func fur_texture(breed: CatBreed) -> Texture2D:
	var path: String = fur_path_for(breed)
	return load(path) as Texture2D if not path.is_empty() else null


## The class portrait, or the Arcanum crest while the portrait isn't drawn yet.
static func portrait_texture(prof: ProfessionData) -> Texture2D:
	var path: String = portrait_path_for(prof)
	if path.is_empty():
		path = FALLBACK_PORTRAIT
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Descriptive columns of Data/Character_Classes.csv for a class.
static func class_text(class_name_str: String) -> Dictionary:
	if _class_text.is_empty():
		_load_class_text()
	return _class_text.get(class_name_str.strip_edges().to_lower(), {}) as Dictionary


static func _load_class_text() -> void:
	var f: FileAccess = FileAccess.open(CLASS_TEXT_CSV, FileAccess.READ)
	if f == null:
		return
	var rows: Array[PackedStringArray] = ClassProgression._split_csv(f.get_as_text())
	if rows.is_empty():
		return
	var cols: Dictionary = {}
	for i: int in rows[0].size():
		cols[rows[0][i].strip_edges().to_lower()] = i
	var keys: Dictionary = {
		"based_on": "based on", "weaponry": "weaponry", "physical": "physical", "academia": "academia",
		"features": "primary features & mechanics", "spell_level": "spell level", "spellbook": "spellbook type",
		"weapon_bonus": "weapon bonus",
	}
	for r: int in range(1, rows.size()):
		var line: PackedStringArray = rows[r]
		var cname: String = ClassProgression._cell(line, cols, "name")
		if cname.is_empty():
			continue
		var entry: Dictionary = {}
		for k: String in keys.keys():
			entry[k] = ClassProgression._cell(line, cols, str(keys[k]))
		_class_text[cname.to_lower()] = entry
