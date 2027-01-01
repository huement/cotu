# res://Scripts/Utilities/SkillCompiler.gd
@tool
extends EditorScript
class_name SkillCompiler

const CSV_PATHS: Array[String] = ["res://Data/Skills.csv", "res://Data/Skills/Skills.csv"]
const OUTPUT_DIR: String = "res://Data/Skills/"


func _run() -> void:
	compile_skills()


static func compile_skills() -> int:
	var csv_path: String = _find_valid_csv_path()
	if csv_path.is_empty():
		printerr("Skill Compiler Error: Cannot find 'Skills.csv' in project root or Data folder!")
		return 0

	if not DirAccess.dir_exists_absolute(OUTPUT_DIR):
		DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)

	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		printerr("Skill Compiler Error: Failed to open CSV file at ", csv_path)
		return 0

	var header: PackedStringArray = file.get_csv_line()
	var cols: Dictionary = _column_index(header)
	var count: int = 0

	while not file.eof_reached():
		var line: PackedStringArray = file.get_csv_line()
		if line.size() < 14 or line[0].strip_edges().is_empty():
			continue

		var skill := SkillData.new()
		skill.skill_id = _cell(line, cols, "skill_id")
		skill.skill_name = _cell(line, cols, "skill_name")
		skill.skill_type = _parse_skill_type(_cell(line, cols, "type"))
		skill.energy_cost = int(_cell(line, cols, "energy_cost", "0"))
		skill.target_type = _parse_target_type(_cell(line, cols, "target_type"))
		skill.effect_type = _parse_effect_type(_cell(line, cols, "effect_type"))
		skill.effect_amount = int(_cell(line, cols, "effect_amount", "0"))
		skill.element = _parse_element(_cell(line, cols, "element"))
		skill.assigned_classes = _split_list(_cell(line, cols, "assigned_classes"))
		skill.assigned_races = _split_list(_cell(line, cols, "assigned_races"))
		skill.description = _cell(line, cols, "description")
		skill.icon_path = _cell(line, cols, "icon_path")
		if not skill.icon_path.is_empty() and ResourceLoader.exists(skill.icon_path):
			skill.icon = load(skill.icon_path) as Texture2D
		skill.accuracy = int(_cell(line, cols, "accuracy", "100"))
		skill.duration = int(_cell(line, cols, "duration", "1"))
		skill.status_effect = _parse_status_effect(_cell(line, cols, "status_effect", "NONE"), skill.duration)

		# ThrowAnimator / WeaponAnimator / spell VFX clip name
		var anim: String = _cell(line, cols, "animation", "NONE")
		skill.animation = anim if not anim.is_empty() else "NONE"

		# Shader VFX template id: res://vfx/sequences/<id>.tres ("" / NONE = default effects)
		skill.vfx_sequence = VFXSequence.load_by_id(_cell(line, cols, "shader", "NONE"))

		# Optional SpriteFrames path (older sheets had it as an unnamed 17th column)
		_apply_vfx_frames(skill, _cell(line, cols, "attack_vfx_path"))

		var save_path: String = OUTPUT_DIR + save_path_filename(skill.skill_id)

		var err := ResourceSaver.save(skill, save_path)
		if err == OK:
			count += 1
		else:
			printerr("Failed to save Skill resource for: ", skill.skill_name, " Error: ", err)

	print("Skill Compiler Success: Generated ", count, " Skill .tres files into ", OUTPUT_DIR)
	return count


static func save_path_filename(id_str: String) -> String:
	return id_str.to_pascal_case() + ".tres"


## Header name -> column index. Columns are read by name, so new columns can go anywhere.
## Legacy fallback: an unnamed 17th column is attack_vfx_path.
static func _column_index(header: PackedStringArray) -> Dictionary:
	var cols: Dictionary = {}
	for i: int in header.size():
		var key: String = header[i].strip_edges().to_lower()
		if not key.is_empty() and not cols.has(key):
			cols[key] = i
	if not cols.has("attack_vfx_path") and header.size() <= 16:
		cols["attack_vfx_path"] = 16
	return cols


static func _cell(line: PackedStringArray, cols: Dictionary, column: String, fallback: String = "") -> String:
	var i: int = int(cols.get(column, -1))
	if i < 0 or i >= line.size():
		return fallback
	return line[i].strip_edges()


static func _split_list(s: String) -> Array[String]:
	var out: Array[String] = []
	for part: String in s.split("|"):
		var trimmed: String = part.strip_edges()
		if not trimmed.is_empty():
			out.append(trimmed)
	return out


static func _find_valid_csv_path() -> String:
	for path in CSV_PATHS:
		if FileAccess.file_exists(path):
			return path
	return ""


static func _parse_skill_type(s: String) -> SkillData.SkillType:
	match s.to_upper():
		"ENVIRONMENT":
			return SkillData.SkillType.ENVIRONMENT
		"INVENTORY":
			return SkillData.SkillType.INVENTORY
		"PASSIVE":
			return SkillData.SkillType.PASSIVE
		_:
			return SkillData.SkillType.COMBAT


static func _parse_target_type(s: String) -> SkillData.TargetType:
	match s.to_upper():
		"ALL_ENEMY", "ALL_ENEMIES":
			return SkillData.TargetType.ALL_ENEMY
		"SINGLE_ALLY":
			return SkillData.TargetType.SINGLE_ALLY
		"ALL_ALLY", "ALL_ALLIES", "ALL_PARTY":
			return SkillData.TargetType.ALL_ALLY
		"SELF":
			return SkillData.TargetType.SELF
		"NONE":
			return SkillData.TargetType.NONE
		_:
			return SkillData.TargetType.SINGLE_ENEMY


static func _parse_effect_type(s: String) -> SkillData.EffectType:
	match s.to_upper():
		"HEAL":
			return SkillData.EffectType.HEAL
		"LOCKPICK":
			return SkillData.EffectType.LOCKPICK
		"STEALTH_SEARCH":
			return SkillData.EffectType.STEALTH_SEARCH
		"CRAFT_CAMPFIRE":
			return SkillData.EffectType.CRAFT_CAMPFIRE
		"CRAFT_AMMO":
			return SkillData.EffectType.CRAFT_AMMO
		"CRAFT_THROWABLE":
			return SkillData.EffectType.CRAFT_THROWABLE
		"CRAFT_POTION":
			return SkillData.EffectType.CRAFT_POTION
		"ENCHANT_EQUIPMENT":
			return SkillData.EffectType.ENCHANT_EQUIPMENT
		"SECOND_STRIKE":
			return SkillData.EffectType.SECOND_STRIKE
		"TAUNT":
			return SkillData.EffectType.TAUNT
		"PARRY":
			return SkillData.EffectType.PARRY
		_:
			return SkillData.EffectType.DAMAGE


static func _parse_element(s: String) -> ItemData.EffectElement:
	match s.to_upper():
		"BLADE":
			return ItemData.EffectElement.BLADE
		"BASH":
			return ItemData.EffectElement.BASH
		"RANGED":
			return ItemData.EffectElement.RANGED
		"MAGIC":
			return ItemData.EffectElement.MAGIC
		"LIFE":
			return ItemData.EffectElement.LIFE
		_:
			return ItemData.EffectElement.NONE


static func _parse_status_effect(s: String, duration: int = 1) -> String:
	var clean_s: String = s.strip_edges()
	if clean_s.is_empty() or clean_s.to_upper() == "NONE":
		return "NONE"

	if clean_s.begins_with("eff_"):
		return clean_s

	var clamped_tier: int = clampi(duration, 1, 3)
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

## Safely loads and assigns a SpriteFrames resource from a CSV string path
static func _apply_vfx_frames(target_resource: Resource, vfx_path_string: String) -> void:
	var clean_path: String = vfx_path_string.strip_edges()
	if clean_path.is_empty():
		return

	if ResourceLoader.exists(clean_path):
		var vfx_frames: SpriteFrames = load(clean_path) as SpriteFrames
		if is_instance_valid(vfx_frames):
			target_resource.set("attack_vfx", vfx_frames)
	else:
		push_warning("DataCompiler: VFX file not found at path: %s" % clean_path)
