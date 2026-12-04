# res://vfx/VFXSequence.gd
class_name VFXSequence
extends Resource
## A skill / spell VFX template: timed VFXSteps on the CAST and HIT phases. Stored as
## res://vfx/sequences/<id>.tres and referenced by name from the `shader` column of
## Data/Skills.csv / Data/Spells.csv (the compilers put the loaded resource on SkillData /
## SpellData.vfx_sequence, so battles never parse anything).

const DIR: String = "res://vfx/sequences/"

@export var id: StringName = &""
@export var steps: Array[VFXStep] = []
## true = the default shader effect for the ability (element burst, swing slash) is skipped and
## only these steps play. false = these steps play on top of it.
@export var replace_default: bool = true


func steps_for(phase: VFXStep.Phase) -> Array[VFXStep]:
	var out: Array[VFXStep] = []
	for s: VFXStep in steps:
		if s != null and s.phase == phase:
			out.append(s)
	return out


func has_phase(phase: VFXStep.Phase) -> bool:
	return not steps_for(phase).is_empty()


## Seconds from the phase start to the last step starting.
func phase_length(phase: VFXStep.Phase) -> float:
	var m: float = 0.0
	for s: VFXStep in steps_for(phase):
		m = maxf(m, s.time)
	return m


static func path_for(sequence_id: String) -> String:
	return DIR + sequence_id.strip_edges() + ".tres"


static func exists(sequence_id: String) -> bool:
	var clean: String = sequence_id.strip_edges()
	return not clean.is_empty() and ResourceLoader.exists(path_for(clean))


## For the compilers: "" / "NONE" -> null; unknown names warn and return null.
static func load_by_id(sequence_id: String) -> VFXSequence:
	var clean: String = sequence_id.strip_edges()
	if clean.is_empty() or clean.to_upper() == "NONE":
		return null
	var path: String = path_for(clean)
	if not ResourceLoader.exists(path):
		push_warning("VFXSequence: no template '%s' (%s)" % [clean, path])
		return null
	return load(path) as VFXSequence
