extends TentacleHazard

## Bite only at the bank. A retreat goes through the same blocked-cell check as a step.
func _land_hit() -> void:
	var player: DungeonPlayer = get_tree().get_first_node_in_group(&"player") as DungeonPlayer
	if not player or not _player_inside or not GameState.can_begin_encounter():
		return
	while is_instance_valid(player) and player.grid_movement.is_moving:
		await get_tree().process_frame
	if not is_instance_valid(player) or not _player_inside or not GameState.can_begin_encounter() or player.is_movement_locked:
		return
	var away: Vector3 = player.global_position - global_position
	away.y = 0.0
	if away.length() > 2.1:
		return
	super._land_hit()
	var target: Vector3 = player.global_position + away.normalized() * 2.0
	var manager: MapManager = player.map_manager as MapManager
	if manager and not manager.is_tile_blocked(manager.world_to_grid(target)):
		player.teleport_to(target)
