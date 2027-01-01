# res://Scripts/Environment/StoneTrailCave.gd
class_name StoneTrailCave
extends CaveLevel
## A cave floor under the Stone Trail: darker than the other caves, with scratched, bloody walls near
## the dens and eyes that watch from the rock and close when the party comes near.

const DREAD: Shader = preload("res://Shaders/environment/CaveDread.gdshader")
const DREAD_SPOTS: int = 8
## Fights need enough light to read the enemies.
const BATTLE_FILL: float = 0.55

@export_group("Dread")
## Share of the world's fill light that reaches this floor (other caves get 1).
@export_range(0.0, 1.0, 0.01) var fill_light: float = 0.4
## Torch brightness here. 0.5 = the damp chokes half of it.
@export_range(0.1, 1.0, 0.05) var torch_damp: float = 1.0
## World positions of the animal dens: blood and claw marks gather on the walls around them.
@export var den_spots: PackedVector3Array = PackedVector3Array()
## How many pairs of eyes sit in the walls (0 = none).
@export_range(0.0, 1.0, 0.05) var eyes: float = 0.3
## NINE line (see NineLines.gd) the first time the party gets here.
@export var arrival_line: String = ""
## Seconds between far-off voices. 0 = silent floor.
@export var whisper_seconds: float = 0.0

var _next_whisper: float = 0.0


func _ready() -> void:
	_scar_walls()
	_next_whisper = whisper_seconds
	if not arrival_line.is_empty():
		_speak_on_arrival()


func _process(delta: float) -> void:
	# Every frame: the map we came from resets both when it is freed, after our _ready.
	GameState.torch_damp = torch_damp
	_set_fill(maxf(fill_light, BATTLE_FILL) if GameState.is_battle_in_progress() else fill_light)
	if whisper_seconds <= 0.0 or GameState.is_battle_in_progress():
		return
	_next_whisper -= delta
	if _next_whisper <= 0.0:
		_next_whisper = whisper_seconds * randf_range(0.7, 1.6)
		AudioManager.play_environment("ghost")


func _exit_tree() -> void:
	GameState.torch_damp = 1.0
	_set_fill(1.0)


func _set_fill(amount: float) -> void:
	var fill: DirectionalLight3D = get_tree().get_first_node_in_group(&"world_fill_light") as DirectionalLight3D
	if fill == null:
		return
	if not fill.has_meta(&"full_energy"):
		fill.set_meta(&"full_energy", fill.light_energy)
	fill.light_energy = float(fill.get_meta(&"full_energy")) * amount


func _speak_on_arrival() -> void:
	if bool(GameState.get_object_state(name, arrival_line).get("heard", false)):
		return
	await get_tree().create_timer(1.6, false).timeout
	if not is_inside_tree():
		return
	GameState.set_object_state_flag(name, arrival_line, "heard", true)
	SignalBus.nine_speak_requested.emit(arrival_line)


## Adds the dread layer over this floor's own copy of the wall pieces; other caves keep clean walls.
func _scar_walls() -> void:
	var walls: GridMap = get_node_or_null("%WallMap") as GridMap
	if walls == null or walls.mesh_library == null:
		return
	var dread := ShaderMaterial.new()
	dread.shader = DREAD
	var spots: PackedVector3Array = den_spots.duplicate()
	spots.resize(DREAD_SPOTS)
	for i: int in range(den_spots.size(), DREAD_SPOTS):
		spots[i] = Vector3(0.0, -999.0, 0.0)
	dread.set_shader_parameter("dens", spots)
	dread.set_shader_parameter("eyes", eyes)
	var library: MeshLibrary = walls.mesh_library.duplicate() as MeshLibrary
	for id: int in library.get_item_list():
		var mesh: Mesh = library.get_item_mesh(id).duplicate() as Mesh
		for surface: int in mesh.get_surface_count():
			var stone: Material = mesh.surface_get_material(surface).duplicate() as Material
			stone.next_pass = dread
			mesh.surface_set_material(surface, stone)
		library.set_item_mesh(id, mesh)
	walls.mesh_library = library
