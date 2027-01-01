extends Camera3D
class_name MinimapCamera

## The Space Cat squad leader node to track from orbit.
@export var player_target: Node3D

## High-altitude layout clearance to peer over corridor walls.
@export var altitude: float = 15.0

## The minimap films the real world, so at night it needs its own light to stay readable.
@export_range(0.0, 2.0, 0.05) var night_light: float = 1.0

var _fill_light: DirectionalLight3D = null

func _ready() -> void:
	# Fallback safety: Look for the player node safely via the running scene tree root
	if not player_target:
		player_target = get_tree().root.get_node_or_null("World/Player") as Node3D
		
	if not player_target:
		push_warning("MinimapCamera: Feline target acquisition failed. Please assign Player in Inspector.")

## Lights the map picture as much as the night has dimmed the world (this camera's environment only).
func _light_for_night() -> void:
	if not is_instance_valid(_fill_light):
		_fill_light = get_tree().get_first_node_in_group(DayNightCycle.FILL_LIGHT_GROUP) as DirectionalLight3D
	if _fill_light == null or environment == null:
		return
	var full: float = float(_fill_light.get_meta(&"full_energy", _fill_light.light_energy))
	var dark: float = 1.0 - _fill_light.light_energy / maxf(full, 0.001)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if dark > 0.01 else Environment.AMBIENT_SOURCE_BG
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = night_light * dark if dark > 0.01 else 1.0


func _physics_process(_delta: float) -> void:
	_light_for_night()
	if not player_target:
		return
		
	# Bind the overhead camera's X and Z to the player, maintaining static altitude
	global_position = Vector3(
		player_target.global_position.x,
		player_target.global_position.y + altitude,
		player_target.global_position.z
	)
