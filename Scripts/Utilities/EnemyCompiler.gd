# res://Scripts/Utilities/EnemyCompiler.gd
@tool
extends EditorScript
class_name EnemyCompiler

const CSV_PATHS: Array[String] = ["res://Data/Enemies.csv"]
const OUTPUT_DIR: String = "res://Data/Enemies/"
const MATERIAL_DIR: String = "res://resources/Enemies/Kenny/Materials/"


func _run() -> void:
	compile_enemies()


## Callable from the editor (_run) or a headless SceneTree runner.
static func compile_enemies() -> int:
	var csv_path: String = _find_valid_csv_path()
	if csv_path.is_empty():
		printerr("EnemyCompiler Error: Cannot find 'Enemies.csv' in project root or Data folder!")
		return 0

	_ensure_directories_exist()

	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		printerr("EnemyCompiler Error: Failed to open CSV file at ", csv_path)
		return 0

	var header: PackedStringArray = file.get_csv_line()
	for i: int in range(header.size()):
		header[i] = header[i].strip_edges()
	var col_loot: int = header.find("guaranteed_loot")
	var col_jump_scare: int = header.find("jump_scare")
	var col_face_drop: int = header.find("jump_scare_face_drop")
	var col_magic_power: int = header.find("magic_power")
	var col_pushback: int = header.find("combat_camera_pushback")
	var col_battle_anim_dir: int = header.find("battle_anim_dir")
	var col_on_hit_status: int = header.find("on_hit_status")
	var col_on_hit_chance: int = header.find("on_hit_status_chance")
	var col_resist_elements: int = header.find("resist_elements")
	var col_immune_statuses: int = header.find("immune_statuses")
	var count: int = 0

	while not file.eof_reached():
		var line: PackedStringArray = file.get_csv_line()
		if line.size() < 28 or line[0].strip_edges().is_empty():
			continue

		var enemy := EnemyData.new()
		enemy.enemy_id = line[0].strip_edges()
		enemy.enemy_name = line[1].strip_edges()
		enemy.model_path = line[2].strip_edges()
		enemy.texture_path = line[3].strip_edges()
		enemy.base_level = int(line[4])
		enemy.scale_with_player = line[5].strip_edges().to_lower() == "true"
		enemy.max_health = int(line[6])
		enemy.current_health = enemy.max_health
		enemy.attack_damage = int(line[7])
		enemy.defense = int(line[8])
		enemy.speed = float(line[9])
		enemy.initiative_speed = int(line[10])
		enemy.weakness_element = _parse_element(line[11].strip_edges())
		enemy.attack_element = _parse_element(line[12].strip_edges())
		enemy.equipped_weapon_id = line[13].strip_edges()
		enemy.equipped_item_id = line[14].strip_edges()
		enemy.can_cast_spells = line[15].strip_edges().to_lower() == "true"
		enemy.spell_ids = _parse_string_list(line[16].strip_edges())
		enemy.max_mana = int(line[17])
		enemy.occurs_in_groups = line[18].strip_edges().to_lower() == "true"
		enemy.min_group_size = int(line[19])
		enemy.max_group_size = int(line[20])
		enemy.movement_speed = float(line[21])
		enemy.aggro_range_tiles = int(line[22])
		enemy.can_surprise_player = line[23].strip_edges().to_lower() == "true"
		enemy.can_be_surprised = line[24].strip_edges().to_lower() == "true"
		enemy.xp_value = int(line[25])
		enemy.gold_value = int(line[26])
		enemy.drops_loot = line[27].strip_edges().to_lower() == "true"

		# Parse 29th column (index 28): enemy_type
		if line.size() > 28:
			enemy.enemy_type = line[28].strip_edges()

		# Optional columns (index 29, 30): uniform model_scale, combat_forward_distance.
		# Empty = keep EnemyData defaults.
		if line.size() > 29 and not line[29].strip_edges().is_empty():
			var s: float = float(line[29])
			enemy.model_scale = Vector3(s, s, s)
		if line.size() > 30 and not line[30].strip_edges().is_empty():
			enemy.combat_forward_distance = float(line[30])
		# Optional column (index 31): hit_reaction = AUTO | CLIP | SHAKE, or an animation name.
		# Empty = AUTO. Mode words are stored uppercase; clip names keep their spelling.
		if line.size() > 31 and not line[31].strip_edges().is_empty():
			var reaction: String = line[31].strip_edges()
			var reaction_mode: String = reaction.to_upper()
			if reaction_mode == "AUTO" or reaction_mode == "CLIP" or reaction_mode == "SHAKE":
				enemy.hit_reaction = reaction_mode
			else:
				enemy.hit_reaction = reaction
		# Optional columns (index 32, 33). 0 is a real value (sea monster yaw faces +Z).
		if line.size() > 32 and not line[32].strip_edges().is_empty():
			enemy.vertical_offset = float(line[32])
		if line.size() > 33 and not line[33].strip_edges().is_empty():
			enemy.combat_yaw_offset_degrees = float(line[33])
		# Optional columns found by header name (empty = EnemyData default).
		if col_magic_power >= 0 and line.size() > col_magic_power and not line[col_magic_power].strip_edges().is_empty():
			enemy.magic_power = int(line[col_magic_power])
		if col_pushback >= 0 and line.size() > col_pushback and not line[col_pushback].strip_edges().is_empty():
			enemy.combat_camera_pushback = line[col_pushback].strip_edges().to_lower() == "true"
		if col_battle_anim_dir >= 0 and line.size() > col_battle_anim_dir and not line[col_battle_anim_dir].strip_edges().is_empty():
			enemy.battle_anim_dir = line[col_battle_anim_dir].strip_edges()
		if col_on_hit_status >= 0 and line.size() > col_on_hit_status and not line[col_on_hit_status].strip_edges().is_empty():
			enemy.on_hit_status_id = line[col_on_hit_status].strip_edges()
		if col_on_hit_chance >= 0 and line.size() > col_on_hit_chance and not line[col_on_hit_chance].strip_edges().is_empty():
			enemy.on_hit_status_chance = CombatMath.as_fraction(float(line[col_on_hit_chance]))
		if col_resist_elements >= 0 and line.size() > col_resist_elements and not line[col_resist_elements].strip_edges().is_empty():
			enemy.resist_elements = _parse_resist_elements(line[col_resist_elements].strip_edges())
			if enemy.resist_elements.has(ItemData.EffectElement.MAGIC):
				enemy.magic_resist = maxf(enemy.magic_resist, float(enemy.resist_elements[ItemData.EffectElement.MAGIC]))
		if col_immune_statuses >= 0 and line.size() > col_immune_statuses and not line[col_immune_statuses].strip_edges().is_empty():
			var imm: Array[String] = []
			for tag: String in _parse_string_list(line[col_immune_statuses].strip_edges()):
				imm.append(tag.to_upper())
			enemy.immune_statuses = imm

		if col_jump_scare >= 0 and line.size() > col_jump_scare and not line[col_jump_scare].strip_edges().is_empty():
			enemy.jump_scare_distance = float(line[col_jump_scare])
		if col_face_drop >= 0 and line.size() > col_face_drop and not line[col_face_drop].strip_edges().is_empty():
			enemy.jump_scare_face_drop = float(line[col_face_drop])

		if col_loot >= 0 and line.size() > col_loot and not line[col_loot].strip_edges().is_empty():
			var loot_id: String = line[col_loot].strip_edges()
			var item: ItemData = load("res://Data/Items/Loot/%s.tres" % loot_id.to_pascal_case()) as ItemData
			if item == null or item.item_id != loot_id:
				push_error("Unknown guaranteed loot: " + loot_id)
				return 0
			enemy.loot_table = LootTable.new()
			enemy.loot_table.add_item(LootItem.new(item, 10, false, true))

		# Load 3D GLB mesh
		if not enemy.model_path.is_empty() and ResourceLoader.exists(enemy.model_path):
			enemy.model_scene = load(enemy.model_path) as PackedScene

		# Generate or load unshaded StandardMaterial3D for the texture
		if not enemy.texture_path.is_empty() and ResourceLoader.exists(enemy.texture_path):
			enemy.custom_material = _create_or_load_material(enemy.texture_path, enemy.enemy_id)

		var save_path: String = OUTPUT_DIR + enemy.enemy_id.to_pascal_case() + ".tres"
		var old_uid: int = ResourceLoader.get_resource_uid(save_path) if ResourceLoader.exists(save_path) else ResourceUID.INVALID_ID
		var err := ResourceSaver.save(enemy, save_path)
		if err == OK:
			if old_uid != ResourceUID.INVALID_ID:
				ResourceSaver.set_uid(save_path, old_uid)
			count += 1
		else:
			printerr("Failed to save Enemy resource for: ", enemy.enemy_name, " Error: ", err)

	print("EnemyCompiler Success: Compiled ", count, " Enemy .tres files into ", OUTPUT_DIR)
	return count


static func _create_or_load_material(tex_path: String, id_str: String) -> StandardMaterial3D:
	var mat_file_name: String = id_str + "_mat.tres"
	var full_mat_path: String = MATERIAL_DIR + mat_file_name

	if ResourceLoader.exists(full_mat_path):
		return load(full_mat_path) as StandardMaterial3D

	var tex := load(tex_path) as Texture2D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

	ResourceSaver.save(mat, full_mat_path)
	return load(full_mat_path) as StandardMaterial3D


static func _ensure_directories_exist() -> void:
	if not DirAccess.dir_exists_absolute(OUTPUT_DIR):
		DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	if not DirAccess.dir_exists_absolute(MATERIAL_DIR):
		DirAccess.make_dir_recursive_absolute(MATERIAL_DIR)


static func _find_valid_csv_path() -> String:
	for path in CSV_PATHS:
		if FileAccess.file_exists(path):
			return path
	return ""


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


static func _parse_string_list(s: String) -> Array[String]:
	var result: Array[String] = []
	if s.is_empty() or s.to_upper() == "NONE":
		return result
	for part in s.split("|"):
		var trimmed: String = part.strip_edges()
		if not trimmed.is_empty():
			result.append(trimmed)
	return result


## Parses pipe-separated elemental resists: "BLADE|BASH" (default 0.50 each) or "BLADE:0.5|MAGIC:0.3".
static func _parse_resist_elements(s: String) -> Dictionary:
	var result: Dictionary = {}
	if s.is_empty() or s.to_upper() == "NONE":
		return result
	for part: String in s.split("|"):
		var trimmed: String = part.strip_edges()
		if trimmed.is_empty():
			continue
		var elem_name: String = trimmed
		var amount: float = 0.5
		if ":" in trimmed:
			var pieces: PackedStringArray = trimmed.split(":", false, 1)
			elem_name = pieces[0].strip_edges()
			if pieces.size() > 1:
				amount = clampf(CombatMath.as_fraction(float(pieces[1].strip_edges())), 0.0, 0.9)
		var elem: ItemData.EffectElement = _parse_element(elem_name)
		if elem != ItemData.EffectElement.NONE:
			result[elem] = amount
	return result
