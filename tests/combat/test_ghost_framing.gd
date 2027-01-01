extends GutTest
## The ghost floats and surges at the party when it attacks. Its whole head has to stay on screen,
## under the battle header, on low-camera maps (Green Grove, eye height 1.0) and in caves (1.5).

const HEADER_SHARE: float = 0.06


func _crown_y(camera: Camera3D, ghost: Node3D, face: EnemyJumpScare) -> float:
	var head: Transform3D = ghost.global_transform * face._carrier_in_enemy(false) * face._carrier_in_enemy(true).affine_inverse()
	var neck: Vector3 = face._carrier_in_enemy(true).origin
	var crown: Vector3 = head * (neck + Vector3.UP * face._head_height)
	return camera.unproject_position(crown).y / camera.get_viewport().get_visible_rect().size.y


func test_head_stays_in_frame() -> void:
	for eye: float in [1.0, 1.5]:
		var party := Node3D.new()
		add_child_autofree(party)
		var camera := Camera3D.new()
		party.add_child(camera)
		camera.position.y = eye
		camera.current = true
		var visuals := EnemyVisualManager.new()
		visuals.camera_node = camera
		party.add_child(visuals)
		var pack: Array[Resource] = [load("res://Data/Enemies/EnGhost.tres") as Resource]
		visuals.enemy_group = pack
		var ghost: Node3D = visuals._spawn_or_adopt_combat_model(pack[0], "enemy_0")
		visuals._spawned_enemies["enemy_0"] = ghost
		visuals.layout_combat_models()
		var face := EnemyJumpScare.new()
		face._enemy = ghost
		face._find_face(180.0)
		var player: AnimationPlayer = ghost.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for action: StringName in [&"idle", &"attack"]:
			var clip: StringName = visuals._resolve_animation_name(player, action)
			var highest: float = 1.0
			player.play(clip)
			for i: int in 24:
				player.seek(player.get_animation(clip).length * float(i) / 24.0, true)
				highest = minf(highest, _crown_y(camera, ghost, face))
			assert_between(highest, HEADER_SHARE, 0.45, "%s at eye height %.1f" % [action, eye])
		face.free()
