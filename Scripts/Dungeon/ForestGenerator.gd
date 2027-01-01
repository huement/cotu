extends Node3D

## Sections share four open crossings. Only the live window's seeds survive a save.
const SCATTER: GDScript = preload("res://Scripts/Environment/grass_scatter.gd")
const SIDE: int = 13
const HALF: int = 6
const BONES: Array[String] = ["shinbones", "arm bones", "rib cage", "skull"]
const RELIC: GDScript = preload("res://Scripts/Dungeon/ForestRelic.gd")
const TREES: Array[Mesh] = [
	preload("res://resources/tile_sets/marsh/pixel/alien_lantern_oak.res"),
	preload("res://resources/tile_sets/marsh/pixel/alien_spore_cypress.res"),
]
const CYPRESS: PackedScene = preload("res://resources/Evershaw/bald_cypress.glb")
const SNAG: PackedScene = preload("res://resources/Evershaw/dead_gnarled_tree.glb")
const LAMP: PackedScene = preload("res://Scenes/Environment/EvershawLantern.tscn")
const BONES_MODEL: PackedScene = preload("res://resources/Evershaw/BonePile.gltf")
const TOTEM: PackedScene = preload("res://resources/Evershaw/bone_charm_totem.glb")
const MUSHROOMS: PackedScene = preload("res://resources/Evershaw/glowing_mushrooms.glb")
const REEDS: PackedScene = preload("res://resources/Evershaw/cattail_clump.glb")
const BEAST: PackedScene = preload("res://Scenes/Enemies/BeastWorldEnemy.tscn")
const TENTACLE: PackedScene = preload("res://Scenes/Enemies/TentacleEnemy.tscn")
const ROCK: PackedScene = preload("res://Scenes/Environment/RockTentacleHazard.tscn")
const TENTACLE_DATA: EnemyData = preload("res://Data/Enemies/EnLakeTentacle.tres")

@export var hut: bool = false
@onready var ground: GridMap = %FloorMap as GridMap
var sections: Dictionary[Vector2i, Node3D] = {}
var layouts: Dictionary = {}
var last_cell: Vector2i = Vector2i.MAX
var travelling: bool = false
var fighting_witch: bool = false
var last_hint: Node3D

@onready var walls: GridMap = %WallMap as GridMap

func _ready() -> void:
	var library: MeshLibrary = MeshLibrary.new()
	library.create_item(0)
	library.set_item_name(0, "Tree wall")
	walls.mesh_library = library
	# MapManager frees the previous map (which clears its mist) at frame end.
	get_tree().process_frame.connect($GroundMist._apply_to_controllers, CONNECT_ONE_SHOT)
	if hut:
		_build_hut()
		return
	layouts = _state().get("layouts", {}) as Dictionary
	for key: Vector2i in layouts:
		_build(key, layouts[key] as Dictionary)
	if layouts.is_empty():
		_stream(Vector2i.ZERO)

func _state() -> Dictionary:
	return GameState.get_object_state("Evershaw", "skeleton")

func _save(key: String, value: Variant) -> void:
	GameState.set_object_state_flag("Evershaw", "skeleton", key, value)

func _process(_delta: float) -> void:
	if travelling:
		return
	var player: DungeonPlayer = get_tree().get_first_node_in_group(&"player") as DungeonPlayer
	if not player or player.current_grid_pos == last_cell:
		return
	last_cell = player.current_grid_pos
	if not hut:
		_stream(last_cell)
	for node: Node in get_tree().get_nodes_in_group(&"dungeon_interactables"):
		var prop: DungeonInteractable = node as DungeonInteractable
		if not prop or prop.object_id == "witch" or not prop.visible or not is_ancestor_of(prop):
			continue
		if last_cell.distance_squared_to(prop.get_grid_pos()) == 1 and prop != last_hint:
			last_hint = prop
			SignalBus.show_toast.emit("Face the %s and Search." % prop.object_id, false)
			break
	if hut and not fighting_witch and not bool(_state().get("defeated", false)):
		if player.global_position.distance_to($Witch.global_position) < 3.1:
			_challenge(player)

func _stream(cell: Vector2i) -> void:
	# Hysteresis keeps a crossing stable while the party steps back and forth.
	for key: Vector2i in sections.keys():
		var distance: Vector2i = (key * SIDE - cell).abs()
		if maxi(distance.x, distance.y) > HALF + 9:
			sections[key].queue_free()
			sections.erase(key)
			layouts.erase(key)
			for x: int in range(-HALF, HALF + 1):
				for z: int in range(-HALF, HALF + 1):
					_tile(key * SIDE + Vector2i(x, z), -1)
	var origin: Vector2i = Vector2i(roundi(float(cell.x) / SIDE), roundi(float(cell.y) / SIDE))
	for x: int in range(-1, 2):
		for z: int in range(-1, 2):
			var key: Vector2i = origin + Vector2i(x, z)
			var distance: Vector2i = (key * SIDE - cell).abs()
			if sections.has(key) or maxi(distance.x, distance.y) > HALF + 5:
				continue
			var shrine: bool = int(_state().get("count", 0)) >= BONES.size()
			# Every third section is guaranteed a totem, even on a bad roll.
			var serial: int = int(_state().get("serial", 0))
			var kind: String = "shrine" if shrine or (serial % 3 != 0 and randf() < 0.27) else "totem"
			_save("serial", serial + 1)
			layouts[key] = {"seed": randi(), "kind": kind}
			_build(key, layouts[key] as Dictionary)
	_save("layouts", layouts)

func _tile(cell: Vector2i, item: int) -> void:
	ground.set_cell_item(Vector3i(cell.x, 0, cell.y), item)
	if item == -1:
		walls.set_cell_item(Vector3i(cell.x, 0, cell.y), -1)

func _point(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * 2 + 1, 0, cell.y * 2 + 1)

func _place(parent: Node3D, scene: PackedScene, pos: Vector3, size: float = 1.0) -> Node3D:
	var node: Node3D = scene.instantiate() as Node3D
	node.position = pos
	node.scale = Vector3.ONE * size
	parent.add_child(node)
	return node

func _build(key: Vector2i, layout: Dictionary) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(layout.seed)
	var section: Node3D = Node3D.new()
	sections[key] = section
	add_child(section)
	var center: Vector2i = key * SIDE
	var side: int = -1 if rng.randf() < 0.5 else 1
	var pool: Vector2i = Vector2i(-3 * side, -3)
	var grove: Array[Vector3] = []
	var ambush: MarshTreeAmbushSpawner = MarshTreeAmbushSpawner.new()
	ambush.proximity_tiles = 2
	for x: int in range(-HALF, HALF + 1):
		for z: int in range(-HALF, HALF + 1):
			var local: Vector2i = Vector2i(x, z)
			var cell: Vector2i = center + local
			var pos: Vector3 = _point(cell)
			var bank: Vector2i = (local - pool).abs()
			if maxi(bank.x, bank.y) <= 1:
				_tile(cell, 28)
				if local == pool + Vector2i.UP:
					_place(section, REEDS, pos)
				continue
			_tile(cell, 1)
			# Clear central trails and a ring to keep each landmark reachable.
			if maxi(absi(x), absi(z)) == HALF:
				# Agree on a shared entrance with the neighbor, even after regeneration.
				var horizontal: bool = absi(z) == HALF
				var seam: int = cell.y if horizontal else cell.x
				if (z if horizontal else x) == HALF:
					seam += 1
				var gap: int = posmod(seam * 5, 7) - 3
				if (x if horizontal else z) != gap:
					grove.append(pos)
				continue
			if x == 0 or z == 0 or absi(x) == 5 or absi(z) == 5 or (absi(x) <= 2 and absi(z) <= 2):
				continue
			if local == Vector2i(side * 3, 3):
				walls.set_cell_item(walls.local_to_map(pos), 0)
				_place(ambush, SNAG, pos).name = "MarshTimber"
			elif local == Vector2i(-side * 4, 3):
				walls.set_cell_item(walls.local_to_map(pos), 0)
				_place(section, CYPRESS, pos, 0.78)
			elif rng.randf() < 0.58:
				grove.append(pos)
			elif rng.randf() < 0.25:
				_place(section, MUSHROOMS, pos)
	_grove(section, grove, rng)
	section.add_child(ambush)
	_grass(section, center, int(layout.seed))
	_water(section, _point(center + pool))
	_encounters(section, center + pool, side, rng.randf() < 0.5)
	if rng.randf() < 0.38 and key != Vector2i.ZERO:
		_place(section, BEAST, _point(center + Vector2i(5, 2)))
	var shrine: bool = layout.kind == "shrine"
	var relic: RELIC = RELIC.new()
	relic.object_id = "bone shrine" if shrine else "bone totem"
	relic.position = _point(center + Vector2i(side, -1))
	relic.inspected.connect(_inspect.bind(layout, relic))
	section.add_child(relic)
	_place(relic, LAMP, Vector3(-0.8, 0, 0.4))
	if shrine:
		_place(relic, BONES_MODEL, Vector3(-0.6, 0, -0.7), 0.55)
		_place(relic, SNAG, Vector3(0, 0, -0.6), 0.65)
	elif not layout.get("taken", false):
		_place(relic, TOTEM, Vector3.ZERO).name = "Charm"

func _grass(parent: Node3D, center: Vector2i, scatter_seed: int) -> void:
	var grass: SCATTER = SCATTER.new()
	grass.name = "GrassScatter"
	grass.floor_map = ground
	grass.scatter_seed = scatter_seed
	grass.tufts_per_tile = 14
	grass.sparse_amount = 0.18
	grass.sprite_scale_range = Vector2(0.95, 1.3)
	grass.kind_weights = PackedFloat32Array([1.5, 3.0, 3.8, 0.2, 0.3, 1.0, 1.0, 2.1])
	grass.valid_floor_item_ids = [1, 13, 46]
	grass.path_item = 13
	if not hut:
		for x: int in range(-HALF, HALF + 1):
			for z: int in range(-HALF, HALF + 1):
				grass.section_cells.append(Vector3i(center.x + x, 0, center.y + z))
	parent.add_child(grass)

func _water(parent: Node3D, pos: Vector3) -> void:
	var surface: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(6, 6)
	var water: ShaderMaterial = ShaderMaterial.new()
	water.shader = preload("res://Shaders/environment/EvershawPool.gdshader")
	plane.material = water
	surface.mesh = plane
	surface.position = pos + Vector3.UP * 0.035
	parent.add_child(surface)

func _encounters(parent: Node3D, pool: Vector2i, side: int, fight: bool) -> void:
	var edge: Vector3 = _point(pool + Vector2i(side, 0))
	if fight:
		var enemy: TentacleEnemyController = _place(parent, TENTACLE, edge, 0.4) as TentacleEnemyController
		enemy.data = TENTACLE_DATA
		enemy.activation_area.scale = Vector3.ONE * 3.5
	else:
		_place(parent, ROCK, edge)

func _inspect(player: Node3D, layout: Dictionary, relic: Node3D) -> void:
	if travelling or GameState.is_battle_in_progress():
		return
	var count: int = int(_state().get("count", 0))
	if layout.kind == "shrine":
		if count == BONES.size():
			_save("restored", true)
			_travel(player as DungeonPlayer, "res://Scenes/WitchHut.tscn")
		else:
			SignalBus.show_toast.emit("Bone shrine • %d/4. Search the lantern-lit totems." % count, false)
	elif count >= BONES.size():
		SignalBus.show_toast.emit("Lay the bones at a shrine beneath a dead tree.", false)
	elif layout.get("taken", false):
		SignalBus.show_toast.emit("Stripped clean. Seek another lantern.", false)
	else:
		layout.taken = true
		relic.get_node("Charm").queue_free()
		_save("count", count + 1)
		var hint: String = " Find the bone shrine." if count + 1 == BONES.size() else ""
		SignalBus.show_toast.emit("Recovered %s • %d/4.%s" % [BONES[count], count + 1, hint], false)

func _travel(player: DungeonPlayer, path: String) -> void:
	if travelling:
		return
	travelling = true
	player.set_movement_locked(true)
	GameState.lock_encounters(2.0)
	CameraShake.request_earthquake(get_tree(), CameraShake.QuakeSize.MEDIUM, 1)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 95
	player.add_child(layer)
	var veil: ColorRect = ColorRect.new()
	layer.add_child(veil)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0, 0, 0, 0)
	var tween: Tween = player.create_tween()
	tween.tween_property(veil, "color:a", 1.0, 0.55)
	tween.tween_callback(MapTransition.travel.bind(get_tree(), path))
	tween.tween_property(veil, "color:a", 0.0, 0.55)
	tween.tween_callback(player.set_movement_locked.bind(false))
	tween.tween_callback(layer.queue_free)

func _grove(parent: Node3D, positions: Array[Vector3], rng: RandomNumberGenerator) -> void:
	for pos: Vector3 in positions:
		walls.set_cell_item(walls.local_to_map(pos), 0)
	for mesh: Mesh in TREES:
		var batch: MultiMesh = MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = positions.size() * 2
		for i: int in range(batch.instance_count):
			var pos: Vector3 = positions[i >> 1] + Vector3(rng.randf_range(-0.85, 0.85), 0, rng.randf_range(-0.85, 0.85))
			var basis_y: Basis = Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.28, 0.42))
			batch.set_instance_transform(i, Transform3D(basis_y, pos))
		var trees: MultiMeshInstance3D = MultiMeshInstance3D.new()
		trees.multimesh = batch
		parent.add_child(trees)

func _build_hut() -> void:
	var grove: Array[Vector3] = []
	# The opening causeway leads into the clearing. Water uses the ordinary
	# FloorMap river tiles so player movement and roaming AI agree on banks.
	for x: int in range(-10, 11):
		for z: int in range(-11, 13):
			var cell: Vector2i = Vector2i(x, z)
			var trail: bool = (x == -6 and z >= 1) or (z == 1 and x >= -6 and x <= 6) or (x == 6 and z <= 1)
			if trail:
				ground.set_cell_item(Vector3i(x, 0, z), 13, 16 if z == 1 else 0)
			else:
				_tile(cell, 1)
			if absi(x) == 10 or z == -11 or z == 12 or (z >= 4 and absi(x + 6) == 2):
				grove.append(_point(cell))
			elif not trail and z < 3 and (x < -4 or (x <= 0 and z < -4)) and posmod(x * 7 + z * 3, 11) < 5:
				grove.append(_point(cell))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 311
	_grove(self, grove, rng)
	for marker: Node3D in $Pools.get_children():
		var cell: Vector3i = ground.local_to_map(marker.position)
		for x: int in range(-1, 2):
			for z: int in range(-1, 2):
				_tile(Vector2i(cell.x + x, cell.z + z), 28)
		if marker == $Pools/West:
			_encounters(self, Vector2i(cell.x, cell.z), 1, true)
		elif marker == $Pools/East:
			_encounters(self, Vector2i(cell.x, cell.z), -1, false)
		_water(marker, Vector3.ZERO)
		_place(marker, REEDS, Vector3(-1.7, 0, -1.7))
	_grass(self, Vector2i.ZERO, 311)
	for tree: Node3D in [$Cypress, $Ambush/MarshTimber]:
		walls.set_cell_item(walls.local_to_map(tree.global_position), 0)
	for z: int in [9, 5, 1]:
		_place(self, LAMP, _point(Vector2i(-7, z)))
		_place(self, MUSHROOMS, _point(Vector2i(-5, z)))
	_place(self, LAMP, _point(Vector2i(6, -4)) + Vector3(-1.2, 0, 0))
	$Cauldron.object_id = "cauldron"
	$Witch.object_id = "witch"
	$Witch.inspected.connect(_challenge)
	$Cauldron.inspected.connect(_use_cauldron)
	$Witch.visible = not bool(_state().get("defeated", false))

func _challenge(_player: Node3D) -> void:
	if fighting_witch or not GameState.can_begin_encounter() or not GameState.current_party:
		return
	var witch: EnemyData = EnemyData.new()
	witch.enemy_id = "bayou_witch"
	witch.enemy_type = "witch"
	witch.enemy_name = "The Witch of Evershaw"
	witch.model_scene = preload("res://resources/Evershaw/bayou_witch.glb")
	witch.model_path = witch.model_scene.resource_path
	witch.model_scale = Vector3.ONE * 1.25
	witch.max_health = 210
	witch.current_health = witch.max_health
	witch.attack_damage = 16
	witch.defense = 8
	witch.can_cast_spells = true
	# Keep player spell resources untouched and the opening volley survivable.
	var frost: SpellData = preload("res://Data/Spells/SpCryoBlast.tres").duplicate() as SpellData
	frost.animation = "EVERSHAW_FROST"
	frost.base_amount = 9
	var blight: SpellData = preload("res://Data/Spells/SpNeurotoxinGas.tres").duplicate() as SpellData
	blight.animation = "EVERSHAW_BLIGHT"
	blight.base_amount = 3
	blight.status_effect = "eff_poison_1"
	blight.duration = 1
	witch.spells = [frost, blight]
	witch.max_mana = 55
	witch.magic_power = 6
	witch.xp_value = 520
	witch.gold_value = 125
	CombatFormation.mark_boss(witch)
	$Witch.hide()
	fighting_witch = true
	SignalBus.combat_ended.connect(_witch_result, CONNECT_ONE_SHOT)
	SignalBus.combat_started.emit([witch], GameState.current_party.slots, "SOUTH")

func _witch_result(victory: bool) -> void:
	fighting_witch = false
	$Witch.visible = not victory
	if victory:
		_save("defeated", true)
		SignalBus.show_toast.emit("The spell breaks. Touch the cauldron to reach Castle Hollow.", false)

func _use_cauldron(player: Node3D) -> void:
	if bool(_state().get("defeated", false)):
		_travel(player as DungeonPlayer, "res://Scenes/CastleHollow.tscn")
	else:
		SignalBus.show_toast.emit("The witch seals the way to Castle Hollow.", false)
