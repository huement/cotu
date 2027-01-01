extends OutdoorEnemy

## Patrols start on odd world coordinates (the centres of two-metre cells).
func get_grid_pos() -> Vector2i:
	return Vector2i(floori(global_position.x / 2.0), floori(global_position.z / 2.0))

func _check_initial_is_night() -> bool:
	# Match DayNightCycle even at dusk, before the time label changes to NIGHT.
	return DayNightCycle.is_night_at(GameState.world_time)
