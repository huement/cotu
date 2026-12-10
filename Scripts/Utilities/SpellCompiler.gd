# res://Scripts/Utilities/SpellCompiler.gd
@tool
extends EditorScript
class_name SpellCompiler

const CSV_PATHS: Array[String] = ["res://Data/Spells.csv", "res://Data/Spells/Spells.csv"]
const OUTPUT_DIR: String = "res://Data/Spells/"


func _run() -> void:
	compile_spells()


static func compile_spells() -> int:
	var csv_path: String = _find_valid_csv_path()
	if csv_path.is_empty():
		printerr("Spell Compiler Error: Cannot find 'Spells.csv'!")
		return 0

	if not DirAccess.dir_exists_absolute(OUTPUT_DIR):
		DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)

	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		printerr("Spell Compiler Error: Failed to open CSV file at ", csv_path)
		return 0

	var header: PackedStringArray = file.get_csv_line()
	var cols: Dictionary = _column_index(header)
	for required: String in ["spell_id", "spell_name"]:
		if not cols.has(required):
			printerr("Spell Compiler Error: Spells.csv has no '%s' column" % required)
			return 0
	var count: int = 0

	while not file.eof_reached():
		var line: PackedStringArray = file.get_csv_line()
		var spell_id: String = _cell(line, cols, "spell_id")
		if spell_id.is_empty():
			continue

		var spell := SpellData.new()
		spell.spell_id = spell_id
		spell.spell_name = _cell(line, cols, "spell_name")
		spell.spellbook = _parse_spellbook(_cell(line, cols, "spellbook"))
		spell.tier = int(_cell(line, cols, "tier", "1"))
		spell.energy_cost = int(_cell(line, cols, "energy_cost", "4"))
		spell.element = _parse_element(_cell(line, cols, "element"))
		spell.target_type = _parse_target_type(_cell(line, cols, "target_type"))
		spell.effect_type = _parse_effect_type(_cell(line, cols, "effect_type"))
		spell.base_amount = int(_cell(line, cols, "base_amount", "15"))
		spell.var_multiplier = float(_cell(line, cols, "var_multiplier", "0.5"))
		spell.stat_scaling = _cell(line, cols, "stat_scaling", "INT")
		spell.status_effect = _parse_status_effect(_cell(line, cols, "status_effect"), spell.tier)
		spell.duration = int(_cell(line, cols, "duration", "1"))
		spell.requirement = int(_cell(line, cols, "requirement", "0"))
		var class_locked_str: String = _cell(line, cols, "class_locked").to_upper()
		spell.class_locked = (class_locked_str == "TRUE" or class_locked_str == "1")
		spell.description = _cell(line, cols, "description")
		spell.icon_path = _cell(line, cols, "icon_path")
		spell.animation = _cell(line, cols, "animation", "NONE")
		# Shader VFX template id (res://vfx/sequences/<id>.tres), or NONE for the default effects.
		spell.vfx_sequence = VFXSequence.load_by_id(_cell(line, cols, "shader"))

		if not spell.icon_path.is_empty() and ResourceLoader.exists(spell.icon_path):
			spell.icon = load(spell.icon_path) as Texture2D

		var save_path: String = OUTPUT_DIR + spell.spell_id.to_pascal_case() + ".tres"

		# Keep the existing file's uid so uid:// references survive a recompile.
		var old_uid: int = ResourceLoader.get_resource_uid(save_path) if ResourceLoader.exists(save_path) else ResourceUID.INVALID_ID
		var err := ResourceSaver.save(spell, save_path)
		if err == OK and old_uid != ResourceUID.INVALID_ID:
			ResourceSaver.set_uid(save_path, old_uid)
		if err == OK:
			count += 1
		else:
			printerr("Failed to save Spell resource for: ", spell.spell_name, " Error: ", err)

	print("Spell Compiler Success: Generated ", count, " Spell .tres files into ", OUTPUT_DIR)
	return count


static func _find_valid_csv_path() -> String:
	for path in CSV_PATHS:
		if FileAccess.file_exists(path):
			return path
	return ""


## Lower-cased header name -> column index, so columns can be added or reordered.
static func _column_index(header: PackedStringArray) -> Dictionary:
	var cols: Dictionary = {}
	for i: int in header.size():
		cols[header[i].strip_edges().to_lower()] = i
	return cols


static func _cell(line: PackedStringArray, cols: Dictionary, column: String, fallback: String = "") -> String:
	var i: int = int(cols.get(column, -1))
	if i < 0 or i >= line.size():
		return fallback
	var v: String = line[i].strip_edges()
	return fallback if v.is_empty() else v


static func _parse_spellbook(s: String) -> SpellData.SpellbookType:
	match s.to_upper():
		"SOULWRIGHT":
			return SpellData.SpellbookType.SOULWRIGHT
		"MAESTER":
			return SpellData.SpellbookType.MAESTER
		"PSYNIC":
			return SpellData.SpellbookType.PSYNIC
		_:
			return SpellData.SpellbookType.ARCHANIST


static func _parse_element(s: String) -> ItemData.ElementalBase:
	match s.to_upper():
		"FIRE":
			return ItemData.ElementalBase.FIRE
		"BOLT":
			return ItemData.ElementalBase.BOLT
		"EARTH", "ACID":
			return ItemData.ElementalBase.EARTH
		"WATER":
			return ItemData.ElementalBase.WATER
		"AIR":
			return ItemData.ElementalBase.AIR
		"DARK":
			return ItemData.ElementalBase.DARK
		"LIFE", "HOLY":
			return ItemData.ElementalBase.LIFE
		_:
			return ItemData.ElementalBase.NONE


static func _parse_target_type(s: String) -> SpellData.TargetType:
	match s.to_upper():
		"ALL_ENEMY", "ALL_ENEMIES":
			return SpellData.TargetType.ALL_ENEMY
		"SINGLE_ALLY":
			return SpellData.TargetType.SINGLE_ALLY
		"ALL_ALLY", "ALL_ALLIES", "ALL_PARTY":
			return SpellData.TargetType.ALL_ALLY
		"SELF":
			return SpellData.TargetType.SELF
		_:
			return SpellData.TargetType.SINGLE_ENEMY


static func _parse_effect_type(s: String) -> SpellData.EffectType:
	match s.to_upper():
		"HEAL":
			return SpellData.EffectType.HEAL
		"BUFF":
			return SpellData.EffectType.BUFF
		"DEBUFF":
			return SpellData.EffectType.DEBUFF
		"UTILITY":
			return SpellData.EffectType.UTILITY
		_:
			return SpellData.EffectType.DAMAGE


static func _parse_status_effect(s: String, tier: int = 1) -> String:
	var clean_s: String = s.strip_edges()
	if clean_s.is_empty() or clean_s.to_upper() == "NONE":
		return "NONE"

	# Pass through explicit ID references (e.g. "eff_defense_down_1")
	if clean_s.begins_with("eff_"):
		return clean_s

	# Map short CSV keywords to status_effects.csv IDs using the spell's tier level
	var clamped_tier: int = clampi(tier, 1, 3)
	match clean_s.to_upper():
		"DEFENSE_DOWN":
			return "eff_defense_down_%d" % clamped_tier
		"ATTACK_DOWN":
			return "eff_attack_down_%d" % clamped_tier
		"SPEED_DOWN", "SLOW":
			return "eff_speed_down_%d" % clamped_tier
		"ACCURACY_DOWN":
			return "eff_accuracy_down_%d" % clamped_tier
		"DEXTERITY_DOWN":
			return "eff_dexterity_down_%d" % clamped_tier
		"MAGIC_DOWN":
			return "eff_magic_down_%d" % clamped_tier
		"DEFENSE_UP":
			return "eff_defense_up_%d" % clamped_tier
		"ATTACK_UP":
			return "eff_attack_up_%d" % clamped_tier
		"SPEED_UP", "HASTE":
			return "eff_speed_up_%d" % clamped_tier
		"ACCURACY_UP":
			return "eff_accuracy_up_%d" % clamped_tier
		"EVASION_UP", "EVA_UP":
			return "eff_evasion_up_%d" % clamped_tier
		"STUN":
			return "eff_stun_%d" % clamped_tier
		"POISON":
			return "eff_poison_%d" % clamped_tier
		"FREEZE":
			return "eff_freeze_%d" % clamped_tier
		"SILENCE":
			return "eff_silence_%d" % clamped_tier
		"SHIELD":
			return "eff_shield_%d" % clamped_tier
		"MAGIC_SHIELD":
			return "eff_magic_shield_%d" % clamped_tier
		"HEAL", "CONTINUOUS_HEAL":
			return "eff_continuous_heal_%d" % clamped_tier
		"HP_BURN", "BURN":
			return "eff_hp_burn_%d" % clamped_tier
		_:
			return clean_s
