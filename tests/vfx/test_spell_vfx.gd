# res://tests/vfx/test_spell_vfx.gd
extends GutTest
## Every spell has a shader VFX template: the `shader` column of Data/Spells.csv names one that
## exists, the compiled SpellData carries it, and its phases fit the spell (enemy damage uses HIT
## steps; heals / buffs / debuffs never emit an enemy hit, so they play on CAST).

const CSV_PATH: String = "res://Data/Spells.csv"
const SPELL_DIR: String = "res://Data/Spells/"


func _rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f: FileAccess = FileAccess.open(CSV_PATH, FileAccess.READ)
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


func test_csv_has_shader_column_for_every_spell() -> void:
	var rows: Array[Dictionary] = _rows()
	assert_gt(rows.size(), 0, "Spells.csv has rows")
	for row: Dictionary in rows:
		assert_true(row.has("shader"), "shader column")
		var id: String = str(row.get("shader", ""))
		assert_true(VFXSequence.exists(id), "%s -> template '%s' exists" % [row["spell_id"], id])


func test_templates_use_known_effects_and_fit_the_spell() -> void:
	for row: Dictionary in _rows():
		var seq: VFXSequence = VFXSequence.load_by_id(str(row.get("shader", "")))
		if seq == null:
			continue
		assert_eq(str(seq.id), str(row["shader"]), "id matches file name")
		for step: VFXStep in seq.steps:
			assert_true(VFXRegistry.has_effect(step.effect), "%s: effect %s" % [seq.id, step.effect])
		var hits_enemy: bool = row["effect_type"] == "DAMAGE" and str(row["target_type"]).ends_with("ENEMY")
		if hits_enemy:
			assert_true(seq.has_phase(VFXStep.Phase.HIT), "%s plays on the enemy hit" % seq.id)
		else:
			assert_false(seq.has_phase(VFXStep.Phase.HIT), "%s never hits an enemy, so CAST only" % seq.id)
			assert_true(seq.has_phase(VFXStep.Phase.CAST), "%s has CAST steps" % seq.id)
		if row["effect_type"] in ["HEAL", "BUFF"]:
			for step: VFXStep in seq.steps:
				assert_eq(step.anchor, VFXStep.Anchor.CASTER, "%s lands on the party" % seq.id)


func test_compiled_spells_carry_their_template() -> void:
	for row: Dictionary in _rows():
		var path: String = SPELL_DIR + str(row["spell_id"]).to_pascal_case() + ".tres"
		var spell: SpellData = load(path) as SpellData
		assert_not_null(spell, path)
		if spell == null:
			continue
		assert_not_null(spell.vfx_sequence, "%s has vfx_sequence" % path)
		if spell.vfx_sequence != null:
			assert_eq(str(spell.vfx_sequence.id), str(row["shader"]), path)
