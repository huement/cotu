extends Node3D

const Crafting = preload("res://Scripts/Progression/Crafting.gd")
const SLIME: EnemyData = preload("res://Data/Enemies/EnGroveSlime.tres")
const SAVAGE: EnemyData = preload("res://Data/Enemies/EnGroveSavage.tres")
const PATROL: PackedScene = preload("res://Scenes/Enemies/GrovePatrol.tscn")
const MAP: String = "GreenGrove"
const TRACKER: String = "field_training"
var _fighting: OutdoorEnemy
var _homes: Dictionary[OutdoorEnemy, Marker3D] = {}

func _ready() -> void:
	SignalBus.combat_started.connect(_started)
	SignalBus.combat_ended.connect(_ended)
	SignalBus.day_night_changed.connect(_period)
	await get_tree().process_frame
	for point: Marker3D in %Patrols.get_children():
		_spawn(point)
	_hint("grove-welcome")
	_period(%DayLightCycle.is_night)
	_check_materials()

func _exit_tree() -> void:
	SignalBus.nine_dismiss_requested.emit("grove-")

func _hint(clip: String) -> void:
	if GameState.get_object_state(MAP, TRACKER).get(clip, false) or Crafting.powered():
		return
	GameState.set_object_state_flag(MAP, TRACKER, clip, true)
	SignalBus.nine_speak_requested.emit(clip)

func _period(night: bool) -> void:
	if night:
		_hint("grove-night")

func _check_materials() -> void:
	var bag: Inventory = GameState.inventory
	if bag.get_item_count(Crafting.CELL) > 0:
		return
	if Crafting.check(bag, Crafting.CELL).is_empty():
		_hint("grove-ready")
	elif bag.get_item_count("gem_data_quartz") + bag.get_item_count("gem_neon_ruby") > 0:
		_hint("grove-loot")

func _spawn(point: Marker3D) -> void:
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if GameState.is_battle_in_progress() or (player != null and point.global_position.distance_to(player.global_position) < 8.0):
		get_tree().create_timer(5.0, false).timeout.connect(_spawn.bind(point))
		return
	var enemy: OutdoorEnemy = PATROL.instantiate() as OutdoorEnemy
	var savage: bool = point.has_meta("night")
	var data: EnemyData = SAVAGE if savage else SLIME
	enemy.name = point.name
	enemy.enemy_data = data
	enemy.enemy_type = data.enemy_type
	enemy.is_night_only = savage
	enemy.level = point.get_meta("level", 1)
	enemy.enable_horror_aggro = savage
	if savage:
		enemy.aggro_range = 6.0
		enemy.torch_aggro_bonus = 0.0
		enemy.chase_speed = 4.0
		enemy.battlecry_chance = 0.0
		enemy.lose_aggro_range = 10.0
		enemy.lose_aggro_tiles = 5
		enemy.aggro_timeout = 2.0
	enemy.movement_speed = 6.0 if savage else 4.5
	enemy.model_scale = Vector3.ONE * (1.2 if savage else 0.7)
	var model: Node3D = data.model_scene.instantiate() as Node3D
	model.name = "Model"
	enemy.add_child(model)
	enemy.position = point.position
	%Enemies.add_child(enemy, true)
	_homes[enemy] = point
	_pack(enemy)

static func pack_size(savage: bool, kills: int, pair: bool) -> int:
	if savage:
		return 2 if kills > 0 and pair else 1
	if kills < 1:
		return 1
	if kills < 3:
		return 2
	if kills < 6:
		return 3
	return 4 if kills < 10 else 5

func _pack(enemy: OutdoorEnemy) -> void:
	var data: EnemyData = enemy.enemy_data as EnemyData
	var kills: int = GameState.get_object_state(MAP, TRACKER).get(data.enemy_id, 0)
	var count: int = pack_size(enemy.is_night_only, kills, randf() < 0.4)
	# The hidden clearing trades numbers for stronger guards.
	if enemy.level > 1:
		count = mini(count, 2)
	enemy.enemy_group.clear()
	for i: int in count:
		enemy.enemy_group.append(data.duplicate(true))

func _started(group: Variant, _party: Array, _facing: String) -> void:
	for enemy: OutdoorEnemy in _homes:
		if group is Array and group == enemy.enemy_group:
			_fighting = enemy
			return

func _ended(victory: bool) -> void:
	if not is_instance_valid(_fighting):
		return
	var enemy: OutdoorEnemy = _fighting
	_fighting = null
	if not victory:
		_pack(enemy)
		return
	var key: String = (enemy.enemy_data as EnemyData).enemy_id
	var kills: int = GameState.get_object_state(MAP, TRACKER).get(key, 0)
	GameState.set_object_state_flag(MAP, TRACKER, key, kills + enemy.enemy_group.size())
	var home: Marker3D = _homes[enemy]
	_homes.erase(enemy)
	for other: OutdoorEnemy in _homes:
		if other.is_night_only == enemy.is_night_only:
			_pack(other)
	# Renewable supplies even if the party spends every gem on potions.
	get_tree().create_timer(90.0, false).timeout.connect(_spawn.bind(home))
	_check_materials()
