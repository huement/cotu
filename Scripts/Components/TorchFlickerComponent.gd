extends Node3D

@export var light_node: OmniLight3D
@export var base_energy: float = 1.5
@export var flicker_range: float = 0.3
@export var flicker_speed: float = 12.0

@export_group("Safe Campfire Zone")
@export var provides_safe_rest_zone: bool = false
@export var is_lit: bool = true
@export var is_player_placed: bool = false
@export var player_placed_duration: float = 120.0
@export var safe_radius: float = 7.5
@export var rest_interact_radius: float = 5.0

var _time_passed: float = 0.0
var _placed_elapsed: float = 0.0

func _ready() -> void:
	if not light_node and has_node("FlameLight"):
		light_node = $FlameLight as OmniLight3D
	if is_lit and (provides_safe_rest_zone or has_node("Heat")):
		add_to_group(&"campfires")
		add_to_group(&"safe_rest_zone")

func _process(delta: float) -> void:
	if not is_lit:
		return
	if is_player_placed and player_placed_duration > 0.0:
		_placed_elapsed += delta
		if _placed_elapsed >= player_placed_duration:
			var sb: Node = get_node_or_null("/root/SignalBus")
			if is_instance_valid(sb) and sb.has_signal(&"show_toast"):
				sb.show_toast.emit("Your makeshift campfire burns out.", false)
			consume_after_rest()
			return
	if not light_node:
		return
	_time_passed += delta * flicker_speed
	var noise_val: float = sin(_time_passed) * cos(_time_passed * 1.5)
	light_node.light_energy = base_energy + (noise_val * flicker_range)

func consume_after_rest() -> void:
	is_lit = false
	if is_in_group(&"campfires"):
		remove_from_group(&"campfires")
	if is_in_group(&"safe_rest_zone"):
		remove_from_group(&"safe_rest_zone")
	if light_node:
		light_node.visible = false
	var particles := get_node_or_null("FlameParticles") as GPUParticles3D
	if particles:
		particles.emitting = false
	queue_free()
