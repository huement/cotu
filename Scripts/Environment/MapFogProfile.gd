# res://Scripts/Environment/MapFogProfile.gd
class_name MapFogProfile
extends Node

## Drop this node into any outdoor, cave, or dungeon scene and assign a PixelFogConfig
## resource to drive the camera's retro pixel-art depth + ground-mist fog shader.
## Optionally configures frequent storms on outdoor maps via WeatherController.

@export var fog_config: PixelFogConfig = null

@export_group("Frequent Storms (Outdoors)")
## When true, overrides WeatherController's ambient storm interval while on this map.
@export var enable_frequent_storms: bool = false
## Roll in an initial storm this many seconds after arriving on the map (0 = use interval).
@export_range(0.0, 120.0, 1.0) var arrival_storm_delay_min: float = 8.0
@export_range(0.0, 180.0, 1.0) var arrival_storm_delay_max: float = 18.0
@export_range(10.0, 600.0, 1.0) var storm_min_interval_sec: float = 25.0
@export_range(15.0, 900.0, 1.0) var storm_max_interval_sec: float = 60.0
@export_range(5.0, 60.0, 1.0) var storm_roll_in_sec: float = 14.0
@export_range(15.0, 240.0, 1.0) var storm_hold_sec: float = 55.0
@export_range(8.0, 90.0, 1.0) var storm_clear_sec: float = 25.0


func _ready() -> void:
	call_deferred("_apply_to_controllers")


func _exit_tree() -> void:
	var fog_ctrl: Node = _find_fog_controller()
	if is_instance_valid(fog_ctrl) and fog_ctrl.has_method("clear_fog"):
		fog_ctrl.call("clear_fog")
	if enable_frequent_storms:
		var weather_ctrl: Node = _find_weather_controller()
		if is_instance_valid(weather_ctrl) and weather_ctrl.has_method("clear_map_storm_override"):
			weather_ctrl.call("clear_map_storm_override")


func _apply_to_controllers() -> void:
	if not is_inside_tree():
		return
	var fog_ctrl: Node = _find_fog_controller()
	if is_instance_valid(fog_ctrl) and fog_ctrl.has_method("apply_config"):
		fog_ctrl.call("apply_config", fog_config)

	if enable_frequent_storms:
		var weather_ctrl: Node = _find_weather_controller()
		if is_instance_valid(weather_ctrl) and weather_ctrl.has_method("set_map_storm_override"):
			weather_ctrl.call("set_map_storm_override", {
				"min_interval": storm_min_interval_sec,
				"max_interval": storm_max_interval_sec,
				"roll_in": storm_roll_in_sec,
				"hold": storm_hold_sec,
				"clear": storm_clear_sec,
				"arrival_min": arrival_storm_delay_min,
				"arrival_max": arrival_storm_delay_max,
			})


func _find_fog_controller() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group(&"pixel_fog_controller")


func _find_weather_controller() -> Node:
	if not is_inside_tree():
		return null
	var root: Node = get_tree().current_scene
	if is_instance_valid(root):
		var wc: Node = root.find_child("WeatherController", true, false)
		if is_instance_valid(wc):
			return wc
	return get_tree().root.find_child("WeatherController", true, false)
