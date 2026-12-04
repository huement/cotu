# res://tests/vfx/test_skill_vfx_templates.gd
extends GutTest
## The `shader` column of Data/Skills.csv: every combat skill names a VFX template that exists,
## and SkillCompiler reads columns by header name.

const CSV_PATH: String = "res://Data/Skills.csv"


func _rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := FileAccess.open(CSV_PATH, FileAccess.READ)
	assert_not_null(f, "Skills.csv opens")
	if f == null:
		return out
	var header: PackedStringArray = f.get_csv_line()
	while not f.eof_reached():
		var line: PackedStringArray = f.get_csv_line()
		if line.size() < header.size() or line[0].strip_edges().is_empty():
			continue
		var row: Dictionary = {}
		for i: int in header.size():
			row[header[i].strip_edges()] = line[i].strip_edges()
		out.append(row)
	return out


func test_csv_has_shader_column() -> void:
	var rows: Array[Dictionary] = _rows()
	assert_gt(rows.size(), 0)
	for row: Dictionary in rows:
		assert_true(row.has("shader"), "%s has a shader cell" % row.get("skill_id"))


func test_every_combat_skill_has_an_existing_template() -> void:
	for row: Dictionary in _rows():
		if str(row.get("type")).to_upper() != "COMBAT":
			continue
		var id: String = str(row.get("shader", ""))
		assert_true(VFXSequence.exists(id), "%s -> template '%s' exists" % [row.get("skill_id"), id])
		var seq: VFXSequence = VFXSequence.load_by_id(id)
		if seq == null:
			continue
		assert_eq(str(seq.id), id, "template id matches its file name")
		assert_false(seq.steps.is_empty())
		for step: VFXStep in seq.steps:
			assert_true(VFXRegistry.has_effect(step.effect), "%s: effect %s" % [id, step.effect])


func test_heals_play_on_the_party_side() -> void:
	for row: Dictionary in _rows():
		if str(row.get("effect_type")).to_upper() != "HEAL":
			continue
		var seq: VFXSequence = VFXSequence.load_by_id(str(row.get("shader", "")))
		if seq == null:
			continue
		assert_false(seq.has_phase(VFXStep.Phase.HIT), "%s: heals never hit an enemy" % row.get("skill_id"))
		for step: VFXStep in seq.steps:
			assert_eq(step.anchor, VFXStep.Anchor.CASTER, "%s: heal steps on the caster" % row.get("skill_id"))


func test_compiled_skills_carry_their_template() -> void:
	for row: Dictionary in _rows():
		var path: String = SkillCompiler.OUTPUT_DIR + SkillCompiler.save_path_filename(str(row.get("skill_id")))
		var skill: SkillData = load(path) as SkillData
		assert_not_null(skill, path)
		if skill == null:
			continue
		var id: String = str(row.get("shader", "NONE"))
		if id.is_empty() or id.to_upper() == "NONE":
			assert_null(skill.vfx_sequence, "%s has no template" % path)
		else:
			assert_not_null(skill.vfx_sequence, "%s has its template (recompile with BuildSkills.gd)" % path)
			if skill.vfx_sequence != null:
				assert_eq(str(skill.vfx_sequence.id), id)


func test_columns_are_read_by_header_name() -> void:
	var header := PackedStringArray(["skill_id", "shader", "animation", "Accuracy"])
	var cols: Dictionary = SkillCompiler._column_index(header)
	var line := PackedStringArray(["sk_x", " overdrive_strike ", "knife_throw", "70"])
	assert_eq(SkillCompiler._cell(line, cols, "shader"), "overdrive_strike")
	assert_eq(SkillCompiler._cell(line, cols, "animation"), "knife_throw")
	assert_eq(SkillCompiler._cell(line, cols, "accuracy"), "70")
	assert_eq(SkillCompiler._cell(line, cols, "status_effect", "NONE"), "NONE")
	# A header with a named shader column never treats a 17th cell as a SpriteFrames path.
	var full: Dictionary = SkillCompiler._column_index(PackedStringArray([
		"skill_id", "skill_name", "type", "energy_cost", "target_type", "effect_type", "effect_amount",
		"element", "assigned_classes", "assigned_races", "description", "icon_path", "accuracy",
		"duration", "status_effect", "animation", "shader"]))
	assert_false(full.has("attack_vfx_path"))
