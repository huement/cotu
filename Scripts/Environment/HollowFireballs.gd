extends Node3D
## One controller per Castle Hollow visit. Only the wizard's defeat persists.
enum Volley { FIRST, CROSSING, LAST, REGULAR }
enum Region { SOUTH, MAZE, NORTH, HALL }

const BALL: PackedScene = preload("res://vfx/hollow/flameball.tscn")
const BLAST: PackedScene = preload("res://vfx/hollow/mega_fire.tscn")
const WARNING: Shader = preload("res://Shaders/vfx/hollow_warning.gdshader")
const RADIUS: float = 3.5
const FALL_TIME: float = 3.0
const FLIGHT_TIME: float = 2.25

@export_range(0.0, 1.0) var attack_chance: float = 0.5

var volley: Volley = Volley.FIRST
var region: Region = Region.SOUTH
var remaining: float = 5.0
var player: DungeonPlayer
var ball: Node3D
var marker: MeshInstance3D
var target: Vector3
var origin: Vector3
var elapsed: float
var falling: bool

static func region_at(cell: Vector2i) -> Region:
	if Rect2i(25, 32, 15, 17).has_point(cell):
		return Region.MAZE
	if Rect2i(45, -29, 6, 5).has_point(cell):
		return Region.HALL
	return Region.NORTH if cell.y < 32 else Region.SOUTH

static func damage_at(distance: float, radius: float, hp: int) -> int:
	if distance >= radius:
		return 0
	return maxi(1, roundi(hp * 0.2 * (1.0 - distance / radius)))

func _process(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group(&"player") as DungeonPlayer
		return
	var next: Region = region_at(player.current_grid_pos)
	if next != region:
		region = next
		_cancel()
		if volley == Volley.REGULAR:
			_schedule()
	var night: bool = DayNightCycle.is_night_at(GameState.world_time)
	if region == Region.MAZE or region == Region.HALL or (night and not GameState.is_torch_lit()):
		_cancel()
		return
	if GameState.current_mode != GameState.Mode.EXPLORING or GameState.is_battle_in_progress() or player.is_movement_locked:
		_cancel()
		return
	if KeyboardModal.is_any_open():
		return
	if is_instance_valid(ball):
		_advance(delta)
		return
	remaining -= delta
	if remaining > 0.0:
		return
	if volley == Volley.REGULAR and randf() >= attack_chance:
		_schedule()
		return
	var drop: bool = volley != Volley.CROSSING
	if volley == Volley.REGULAR:
		drop = randf() < 0.5
	_launch(drop, night)

func _schedule() -> void:
	volley = Volley.REGULAR
	remaining = randf_range(45.0, 60.0) if region == Region.NORTH else randf_range(90.0, 120.0)

func _cancel() -> void:
	if is_instance_valid(ball):
		_clear()
		_schedule()
	elif volley == Volley.CROSSING or volley == Volley.LAST:
		_schedule()

func _launch(drop: bool, night: bool) -> void:
	var forward: Vector3 = -player.global_basis.z.round()
	var right: Vector3 = player.global_basis.x.round()
	var cell: Vector3i = Vector3i(player.current_grid_pos.x, 0, player.current_grid_pos.y)
	# Don't demand a sidestep on a one-cell bridge.
	var manager: MapManager = player.map_manager
	if not drop and manager.is_tile_blocked(cell + Vector3i(right)) and manager.is_tile_blocked(cell - Vector3i(right)):
		drop = true
	# Start on the visible side of ruins and gates, keeping the reaction time fixed.
	var approach: float = 15.0
	if not drop:
		for step: int in range(1, 9):
			if manager.is_tile_blocked(cell + Vector3i(forward) * step):
				approach = maxf(1.5, step * 2.0 - 1.5)
				break
	falling = drop
	elapsed = 0.0
	target = player.global_position
	target.y = 0.55 if manager.is_bridge_at(cell) else 0.0
	var spread: float = 0.0
	if volley == Volley.REGULAR:
		spread = 0.25 if night else 2.0
	target += right * randf_range(-spread, spread)
	AudioManager.play_magic_sound("fire")
	ball = BALL.instantiate() as Node3D
	add_child(ball)
	if drop:
		target += forward * randf_range(-spread, spread)
		origin = target + Vector3.UP * 15.0 + forward * 1.5
		marker = MeshInstance3D.new()
		var plane: PlaneMesh = PlaneMesh.new()
		plane.size = Vector2.ONE * RADIUS * 2.0
		marker.mesh = plane
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = WARNING
		marker.material_override = material
		add_child(marker)
		marker.global_position = target + Vector3.UP * 0.18
		SignalBus.show_toast.emit("Fire from above! Move two tiles!", true)
	else:
		target.y += 0.95
		origin = target + forward * approach
		SignalBus.show_toast.emit("Fireball! Sidestep!", true)
	ball.global_position = origin
	ball.look_at(target)
	ball.rotate_object_local(Vector3.UP, PI * 0.5)
	SignalBus.edge_flash_requested.emit(Color(1, 0.38, 0.04, 0.6), 0.35)

func _advance(delta: float) -> void:
	elapsed += delta
	var t: float = minf(1.0, elapsed / (FALL_TIME if falling else FLIGHT_TIME))
	var pos: Vector3 = player.global_position
	pos.y = target.y
	if falling:
		(marker.material_override as ShaderMaterial).set_shader_parameter("progress", t)
		ball.global_position = origin.lerp(target, t * t)
		if t >= 1.0:
			_impact(pos.distance_to(target), RADIUS)
	else:
		# Test the entire swept segment, including steps toward or away from the shot.
		var start: Vector3 = ball.global_position
		var travel: Vector3 = target - origin
		ball.global_position = origin.lerp(target, minf(t * 1.4, 1.0)) + travel.normalized() * maxf(0.0, (t * 1.4 - 1.0) * 15.0)
		var nearest: Vector3 = Geometry3D.get_closest_point_to_segment(pos, start, ball.global_position)
		if nearest.distance_to(pos) < 1.0:
			target = nearest - Vector3.UP * 0.95
			_impact(nearest.distance_to(pos), 1.0)
		elif t >= 1.0:
			_finish(false)

func _impact(distance: float, radius: float) -> void:
	AudioManager.play_magic_sound("fire")
	var blast: Node3D = BLAST.instantiate() as Node3D
	add_child(blast)
	blast.global_position = target
	var animation: AnimationPlayer = blast.get_node("AnimationPlayer") as AnimationPlayer
	var fade: Tween = blast.create_tween()
	fade.tween_interval(0.75)
	fade.tween_callback(animation.play.bind(&"close"))
	fade.tween_interval(1.0)
	fade.tween_callback(blast.queue_free)
	var hit: bool = distance < radius
	if hit and GameState.current_party:
		var slots: Array = GameState.current_party.slots
		for i: int in range(slots.size()):
			var cat: CatCharacter = slots[i] as CatCharacter
			if not cat or cat.current_hp <= 1:
				continue
			var damage: int = mini(cat.current_hp - 1, damage_at(distance, radius, cat.max_hp))
			cat.take_damage(damage)
			SignalBus.character_health_changed.emit(i, cat.current_hp)
		SignalBus.edge_flash_requested.emit(Color(1, 0.1, 0.01, 0.9), 0.55)
	SignalBus.camera_shake_requested.emit(0.5 if hit else 0.16)
	_finish(hit)

func _clear() -> void:
	ball.queue_free()
	ball = null
	if is_instance_valid(marker):
		marker.queue_free()
		marker = null

func _finish(hit: bool) -> void:
	_clear()
	if volley == Volley.FIRST and not hit:
		volley = Volley.CROSSING
		remaining = 0.45
	elif volley == Volley.CROSSING:
		volley = Volley.LAST
		remaining = 0.45
	else:
		_schedule()
