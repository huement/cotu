# res://Scripts/Utilities/StoneTrailBuilder.gd
class_name StoneTrailBuilder
extends RefCounted
## Turns a StoneTrailLayout plan into Scenes/StoneTrail.tscn: floor, rock, forest, ruins, gates,
## caves, enemies, hazards and loot. Run through GenerateStoneTrail.gd.

const LEVEL_SEED: int = 144
const SAVE_PATH: String = "res://Scenes/StoneTrail.tscn"
## Other maps link to the level by this id.
const SAVE_UID: String = "uid://dyftx0kemcc88"
const FLOOR_PATH: String = "res://Scenes/Environment/StoneTrail_FloorMap.scn"
const ROCK_PATH: String = "res://Scenes/Environment/StoneTrail_Rock.scn"
const BATTLE_PATH: String = "res://Scenes/Environment/StoneTrailBattle.tscn"
const BATTLE_ROCK_PATH: String = "res://Scenes/Environment/StoneTrailBattle_Rock.scn"
const MOUTH_PATH: String = "res://Scenes/Environment/MountainCaveMouth.tscn"
const HEAP_PATH: String = "res://Scenes/Objects/BoneHeap.tscn"
const MATERIALS: String = "res://resources/Environment/stone_trail/"
const LIBRARY_PATH: String = "res://resources/mesh_library/stone_trail_mesh_library.tres"

const ROCK_SHADER: String = "res://Shaders/environment/MountainRock.gdshader"
const BRICK_SHADER: String = "res://Shaders/environment/HollowStone.gdshader"

const FLOOR_FOREST: int = 0
const FLOOR_PATH_LOW: int = 1
const FLOOR_PATH_HIGH: int = 2
const FLOOR_VERGE: int = 3

const OBJ: String = "res://Scenes/Objects/"
const SHAW: String = "res://resources/Evershaw/"
const TREES: Array[String] = [
	"res://resources/tile_sets/marsh/pixel/alien_lantern_oak.res",
	"res://resources/tile_sets/marsh/pixel/alien_spore_cypress.res",
	"res://resources/tile_sets/marsh/pixel/alien_windswept_mire.res",
]
const POTIONS: String = "res://Data/Items/Consumables/"
const LOOT: String = "res://Data/Items/Loot/"

static var _rng: RandomNumberGenerator
static var _plan: StoneTrailLayout
static var _used: Dictionary[Vector2i, bool]
static var _rock: MountainRockBuilder


static func build() -> bool:
	_plan = StoneTrailLayout.plan(LEVEL_SEED)
	if _plan == null:
		push_error("StoneTrailBuilder: seed %d does not give a valid trail." % LEVEL_SEED)
		return false
	_rng = RandomNumberGenerator.new()
	_rng.seed = LEVEL_SEED
	_used = {}
	DirAccess.make_dir_recursive_absolute(MATERIALS)
	_save_materials()
	if not _save_floor() or not _save_rock(_plan.open, _plan.shortcut, _plan.chasm, _plan.main_cave[0]) or not _save_mouth() or not _save_mouth(true) or not _save_heap() or not StoneTrailCaveBuilder.save_props() or not _save_battle_room():
		return false
	var root: Node3D = _compose()
	if not _save(root, SAVE_PATH, 0):
		return false
	return ResourceSaver.set_uid(SAVE_PATH, ResourceUID.text_to_id(SAVE_UID)) == OK


## Reads the painted FloorMap back and bakes new rock around it. The seal keeps its old cells.
static func rebuild_rock() -> bool:
	var level: Node = (load(SAVE_PATH) as PackedScene).instantiate()
	var floor_map: GridMap = (load(FLOOR_PATH) as PackedScene).instantiate() as GridMap
	var hidden: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in level.get("shortcut_cells"):
		hidden[cell] = true
	var cells: Dictionary[Vector2i, bool] = {}
	for cell: Vector3i in floor_map.get_used_cells():
		if not hidden.has(Vector2i(cell.x, cell.z)):
			cells[Vector2i(cell.x, cell.z)] = true
	var drops: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in level.get_meta("chasm_cells", []):
		if not cells.has(cell) and not hidden.has(cell):
			drops[cell] = true
	var mouth: Vector2i = level.get_meta("main_cave_cell", Vector2i.ZERO)
	level.free()
	floor_map.free()
	return _save_rock(cells, hidden, drops, mouth)


# --- Baked parts -------------------------------------------------------------------------------

static func _save_materials() -> void:
	for spec: Array in [["M_Rock", false, -1.0], ["M_Path", true, -1.0], ["M_RockRoom", false, 0.35], ["M_PathRoom", true, 0.35]]:
		var material := ShaderMaterial.new()
		material.shader = load(ROCK_SHADER) as Shader
		material.set_shader_parameter("path", bool(spec[1]))
		material.set_shader_parameter("fixed_snow", float(spec[2]))
		ResourceSaver.save(material, MATERIALS + str(spec[0]) + ".tres")
	var cave := StandardMaterial3D.new()
	cave.albedo_color = Color(0.47, 0.37, 0.31)
	cave.roughness = 1.0
	ResourceSaver.save(cave, MATERIALS + "M_CaveStone.tres")
	var brick := ShaderMaterial.new()
	brick.shader = load(BRICK_SHADER) as Shader
	ResourceSaver.save(brick, MATERIALS + "M_Brick.tres")
	var library := MeshLibrary.new()
	var names: Array[String] = ["grass_forest", "mountain_path", "mountain_path_snow", "grass_verge"]
	for id: int in names.size():
		var plane := PlaneMesh.new()
		plane.size = Vector2(2.0, 2.0)
		plane.material = load(MATERIALS + ("M_Rock.tres" if id in [FLOOR_FOREST, FLOOR_VERGE] else "M_Path.tres")) as Material
		library.create_item(id)
		library.set_item_name(id, names[id])
		library.set_item_mesh(id, plane)
	ResourceSaver.save(library, LIBRARY_PATH)


static func _save_floor() -> bool:
	var grid := GridMap.new()
	grid.name = "FloorMap"
	grid.mesh_library = load(LIBRARY_PATH) as MeshLibrary
	grid.cell_center_y = false
	var all: Dictionary[Vector2i, bool] = _plan.open.duplicate()
	all.merge(_plan.shortcut)
	var patch := FastNoiseLite.new()
	patch.seed = LEVEL_SEED
	patch.frequency = 0.12
	for cell: Vector2i in all:
		var item: int = FLOOR_PATH_HIGH if cell.y < 36 else FLOOR_PATH_LOW
		var rocky: int = 0
		for step: Vector2i in CaveGenerator.DIRS:
			if not all.has(cell + step):
				rocky += 1
		if cell.y > 80 + roundi(patch.get_noise_2d(cell.x * 2.0, 9.0) * 4.0):
			item = FLOOR_FOREST
		elif rocky > 0 and patch.get_noise_2d(cell.x * 3.0, cell.y * 3.0) > 0.1:
			item = FLOOR_VERGE
		grid.set_cell_item(Vector3i(cell.x, 0, cell.y), item)
	return _save(grid, FLOOR_PATH, ResourceSaver.FLAG_COMPRESS)


static func _save_rock(cells: Dictionary[Vector2i, bool], hidden: Dictionary[Vector2i, bool], drops: Dictionary[Vector2i, bool], cave: Vector2i) -> bool:
	var ridge := FastNoiseLite.new()
	ridge.seed = 5
	ridge.frequency = 0.028
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var peak := Vector2(cave.x * 2.0 + 1.0, cave.y * 2.0 - 16.0)
	var profile: Callable = func(at: Vector2) -> float:
		# Low banks in the forest, then walls that grow with the climb.
		var climb: float = smoothstep(176.0, 138.0, at.y)
		var tall: float = lerpf(0.7, 5.2 + maxf(0.0, ridge.get_noise_2d(at.x, at.y)) * 6.0, climb)
		return tall + 17.0 * exp(-at.distance_squared_to(peak) / 260.0)
	_rock = _rock_builder(cells, drops, StoneTrailLayout.REGION, profile)
	var all: Dictionary[Vector2i, bool] = cells.duplicate()
	all.merge(hidden)
	var opened: MountainRockBuilder = _rock_builder(all, drops, StoneTrailLayout.REGION, profile)
	# The seal covers everything whose shape depends on the passage being there.
	var near: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in hidden:
		for z: int in range(-7, 8):
			for x: int in range(-7, 8):
				near[cell + Vector2i(x, z)] = true
	var at_passage: Callable = func(cell: Vector2i) -> bool: return near.has(cell)
	var elsewhere: Callable = func(cell: Vector2i) -> bool: return not near.has(cell)
	var root := Node3D.new()
	root.name = "Rock"
	var material: Material = load(MATERIALS + "M_Rock.tres") as Material
	root.add_child(_rock_node("RockBase", _rock.build(elsewhere), _rock.edge_collider(elsewhere), material))
	root.add_child(_rock_node("RockSealed", _rock.build(at_passage), _rock.edge_collider(at_passage), material))
	root.add_child(_rock_node("RockShortcut", opened.build(at_passage), opened.edge_collider(at_passage), material))
	var skyline: Node3D = _skyline(Vector3(66.0, 0.0, 100.0), material)
	_add_mist(skyline, Vector3(66.0, 0.0, 100.0), 420.0)
	root.add_child(skyline)
	for part: Node in root.get_children():
		var packed_path: String = ROCK_PATH.replace("_Rock", "_" + part.name)
		root.remove_child(part)
		if not _save(part as Node3D, packed_path, ResourceSaver.FLAG_COMPRESS):
			return false
	root.free()
	return true


static func _rock_builder(cells: Dictionary[Vector2i, bool], drops: Dictionary[Vector2i, bool], region: Rect2i, profile: Callable) -> MountainRockBuilder:
	var rock := MountainRockBuilder.new()
	rock.region = region
	rock.open = cells
	rock.chasm = drops
	rock.wall_height = profile
	rock.noise_seed = LEVEL_SEED
	rock.prepare()
	return rock


static func _rock_node(node_name: String, meshes: Dictionary[Vector2i, ArrayMesh], collider: ConcavePolygonShape3D, material: Material) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	for key: Vector2i in meshes:
		var chunk := MeshInstance3D.new()
		chunk.name = "Chunk_%d_%d" % [key.x, key.y]
		chunk.mesh = meshes[key]
		chunk.material_override = material
		node.add_child(chunk)
	var body := StaticBody3D.new()
	body.name = "Edges"
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	shape.shape = collider
	body.add_child(shape)
	node.add_child(body)
	return node


## Two rings of far peaks so the trail sits inside a mountain range.
static func _skyline(center: Vector3, material: Material) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var tris: PackedVector3Array = PackedVector3Array()
	for ring: int in 2:
		var count: int = 30 + ring * 8
		for i: int in count:
			var angle: float = TAU * (i + rng.randf_range(-0.3, 0.3)) / count
			var away: float = 165.0 + ring * 70.0 + rng.randf_range(-10.0, 16.0)
			var at: Vector3 = center + Vector3(cos(angle) * away, 0.0, sin(angle) * away)
			# Lower over the forest in the south, higher where the trail climbs to.
			var tall: float = rng.randf_range(34.0, 62.0) * (1.0 + ring * 0.45) * lerpf(1.0, 0.55, smoothstep(0.1, 0.9, sin(angle)))
			var wide: float = rng.randf_range(20.0, 32.0)
			var sides: int = 7
			var base: PackedVector3Array = PackedVector3Array()
			var shoulder: PackedVector3Array = PackedVector3Array()
			for s: int in sides:
				var turn: float = TAU * s / sides
				var out := Vector3(cos(turn), 0.0, sin(turn))
				base.append(at + out * wide * rng.randf_range(0.9, 1.2) + Vector3.DOWN * 26.0)
				shoulder.append(at + out * wide * rng.randf_range(0.3, 0.55) + Vector3.UP * tall * rng.randf_range(0.45, 0.68))
			var tip: Vector3 = at + Vector3(rng.randf_range(-4, 4), tall, rng.randf_range(-4, 4))
			for s: int in sides:
				var n: int = (s + 1) % sides
				tris.append_array([base[s], shoulder[s], base[n], base[n], shoulder[s], shoulder[n], shoulder[s], tip, shoulder[n]])
	var node := Node3D.new()
	node.name = "Skyline"
	var mesh := MeshInstance3D.new()
	mesh.name = "Peaks"
	mesh.mesh = MountainRockBuilder.mesh_from(tris)
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mesh)
	return node


## The drops end in two sheets of drifting mist instead of a bottom.
static func _add_mist(parent: Node3D, center: Vector3, size: float) -> void:
	for layer: int in 2:
		var mist := MeshInstance3D.new()
		mist.name = "Mist%d" % (layer + 1)
		var plane := PlaneMesh.new()
		plane.size = Vector2(size, size)
		var material := ShaderMaterial.new()
		material.shader = load("res://Shaders/environment/ChasmMist.gdshader") as Shader
		material.set_shader_parameter("thickness", 1.0 if layer == 0 else 0.45)
		plane.material = material
		mist.mesh = plane
		mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mist.position = center + Vector3(0.0, -15.0 + layer * 6.0, 0.0)
		parent.add_child(mist)


## A ragged hole in the rock. Origin on the floor at the middle of the opening, opening faces +Z.
## The inside one is cave coloured and shows daylight instead of the dark.
static func _save_mouth(inside: bool = false) -> bool:
	var root: Node3D = (load("res://Scripts/Environment/StoneGate.gd") as GDScript).new() as Node3D
	root.name = "MountainCaveMouthInside" if inside else "MountainCaveMouth"
	root.set("snap_to_floor_center", false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var tris: PackedVector3Array = PackedVector3Array()
	var count: int = 11
	for layer: int in 2:
		for i: int in count:
			var t: float = float(i) / (count - 1)
			var angle: float = lerpf(-0.12, PI + 0.12, t)
			var at := Vector3(cos(angle) * (1.32 + layer * 0.35), maxf(0.1, sin(angle) * (2.25 + layer * 0.4)), 0.95 - layer * 0.55)
			_boulder(tris, at, Vector3(rng.randf_range(0.42, 0.62), rng.randf_range(0.42, 0.66), rng.randf_range(0.55, 0.85)), rng)
	for tooth: int in 4:
		_boulder(tris, Vector3(-0.75 + tooth * 0.5, 2.05 - absf(tooth - 1.5) * 0.14, 0.8), Vector3(0.14, rng.randf_range(0.3, 0.55), 0.14), rng)
	var frame := MeshInstance3D.new()
	frame.name = "Frame"
	frame.mesh = StoneTrailCaveBuilder._faceted(tris) if inside else MountainRockBuilder.mesh_from(tris)
	frame.material_override = load(MATERIALS + ("M_CaveStone.tres" if inside else "M_Rock.tres")) as Material
	root.add_child(frame)
	var dark := MeshInstance3D.new()
	dark.name = "Daylight" if inside else "Dark"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.9, 2.0) if inside else Vector2(2.6, 2.3)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.62, 0.78, 0.9) if inside else Color(0.008, 0.01, 0.014)
	black.disable_fog = true
	quad.material = black
	dark.mesh = quad
	dark.position = Vector3(0.0, 0.98 if inside else 1.1, 0.6 if inside else 0.72)
	root.add_child(dark)
	return _save(root, CaveFloorBuilder.MOUTH_SCENE if inside else MOUTH_PATH, 0)


## Searchable mountain of bones. Fills one cell, spills into the next.
static func _save_heap() -> bool:
	var root: Node3D = (load("res://Scripts/Environment/BoneHeap.gd") as GDScript).new() as Node3D
	root.name = "BoneHeap"
	root.set("bonus_ring_chance", 0.5)
	# BonePile.gltf is a flat slab with its origin in one corner: stack turned copies into a mound.
	for layer: Array in [[0.0, 0.78, 10.0, 0.0], [0.1, 0.7, 130.0, 0.0], [0.34, 0.6, 245.0, 9.0], [0.62, 0.46, 40.0, -10.0], [0.9, 0.34, 160.0, 12.0], [1.14, 0.22, 290.0, 0.0]]:
		var size: float = float(layer[1])
		var turn := Basis.from_euler(Vector3(deg_to_rad(float(layer[3])), deg_to_rad(float(layer[2])), 0.0)).scaled(Vector3.ONE * size)
		var bones: Node3D = _instance(SHAW + "BonePile.gltf", "Bones")
		bones.transform = Transform3D(turn, turn * Vector3(-1.28, 0.0, -1.51) + Vector3.UP * float(layer[0]))
		root.add_child(bones, true)
	return _save(root, HEAP_PATH, 0)


static func _boulder(tris: PackedVector3Array, at: Vector3, size: Vector3, rng: RandomNumberGenerator) -> void:
	var points: PackedVector3Array = PackedVector3Array()
	var turn := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)))
	for z: int in [-1, 1]:
		for y: int in [-1, 1]:
			for x: int in [-1, 1]:
				points.append(at + turn * (Vector3(x, y, z) * size * rng.randf_range(0.7, 1.05)))
	for face: Array in [[0, 1, 3, 2], [5, 4, 6, 7], [4, 0, 2, 6], [1, 5, 7, 3], [2, 3, 7, 6], [4, 5, 1, 0]]:
		tris.append_array([points[face[0]], points[face[1]], points[face[2]], points[face[0]], points[face[2]], points[face[3]]])


## Open ground ringed by cliffs, used for every fight on the trail (paths are too tight for a pack).
static func _save_battle_room() -> bool:
	var cells: Dictionary[Vector2i, bool] = {}
	var grid := GridMap.new()
	grid.name = "FloorMap"
	grid.mesh_library = MeshLibrary.new()
	grid.cell_center_y = false
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	plane.material = load(MATERIALS + "M_PathRoom.tres") as Material
	grid.mesh_library.create_item(0)
	grid.mesh_library.set_item_name(0, "mountain_path")
	grid.mesh_library.set_item_mesh(0, plane)
	for z: int in range(-8, 6):
		for x: int in range(-7, 7):
			if pow((x + 0.5) / 7.0, 2.0) + pow((z + 1.0) / 7.0, 2.0) < 1.0:
				cells[Vector2i(x, z)] = true
				grid.set_cell_item(Vector3i(x, 0, z), 0)
	var drops: Dictionary[Vector2i, bool] = {}
	for z: int in range(-14, -1):
		for x: int in range(6, 20):
			if not cells.has(Vector2i(x, z)):
				drops[Vector2i(x, z)] = true
	var rock: MountainRockBuilder = _rock_builder(cells, drops, Rect2i(-20, -22, 40, 38), func(at: Vector2) -> float:
		return 5.5 + 3.0 * sin(at.x * 0.13) + 2.0 * sin(at.y * 0.21 + 1.0))
	var stone: Material = load(MATERIALS + "M_RockRoom.tres") as Material
	var rock_node: Node3D = _rock_node("Rock", rock.build(), rock.edge_collider(), stone)
	var far: Node3D = _skyline(Vector3.ZERO, stone)
	_add_mist(far, Vector3.ZERO, 400.0)
	rock_node.add_child(far)
	if not _save(rock_node, BATTLE_ROCK_PATH, ResourceSaver.FLAG_COMPRESS):
		return false
	var root := Node3D.new()
	root.name = "StoneTrailBattle"
	root.add_child(grid)
	root.add_child(_instance(BATTLE_ROCK_PATH, "Rock"))
	var spot := Marker3D.new()
	spot.name = "SpawnPoint"
	spot.position = Vector3(0.0, 0.0, 5.0)
	root.add_child(spot)
	for prop: Array in [[SHAW + "dead_gnarled_tree.glb", Vector3(-8.5, 0, -9.5), 20.0, 1.3], [SHAW + "dead_gnarled_tree.glb", Vector3(8.5, 0, -11.0), 200.0, 1.1],
			[OBJ + "Ossuary.tscn", Vector3(-9.0, 0, -3.0), 60.0, 1.0], [SHAW + "bone_charm_totem.glb", Vector3(8.8, 0, -4.0), -30.0, 1.2]]:
		root.add_child(_prop(str(prop[0]), "Prop", prop[1] as Vector3, float(prop[2]), float(prop[3])))
	return _save(root, BATTLE_PATH, 0)


# --- The level ---------------------------------------------------------------------------------

static func _compose() -> Node3D:
	var root := Node3D.new()
	root.name = "StoneTrail"
	root.set_script(load("res://Scripts/Environment/StoneTrail.gd"))
	var hidden: Array[Vector2i] = []
	hidden.assign(_plan.shortcut.keys())
	root.set("shortcut_cells", hidden)
	root.set_meta("eye_height", 1.5)
	root.set_meta("battle_vertical_offset", -0.5)
	root.set_meta("use_battle_room", true)
	root.set_meta("battle_room_scene", BATTLE_PATH)
	root.set_meta("chasm_cells", _plan.chasm.keys())
	root.set_meta("main_cave_cell", _plan.main_cave[0])

	_add_sky(root)
	_add_marker(root, "SpawnPoint", _plan.south_gate)
	_add_marker(root, "SpawnPoint_GloomReach", _plan.north_gate)
	_add_marker(root, "SpawnPoint_StoneTrailCave", _plan.main_cave)
	_add_marker(root, "SpawnPoint_CaveTop", _plan.cave_top)
	for i: int in 3:
		_add_marker(root, "SpawnPoint_Grotto%d" % (i + 1), _typed(_plan.grottos[i]))
	var puzzle := Marker3D.new()
	puzzle.name = "ShortcutPuzzleSpot"
	puzzle.position = _at(StoneTrailLayout.PLAZA)
	root.add_child(puzzle)

	var ground: Node3D = _instance(FLOOR_PATH, "FloorMap")
	ground.unique_name_in_owner = true
	root.add_child(ground)
	# Trees and rock block by having no floor tile; the WallMap is here for hand-painted walls.
	var walls := GridMap.new()
	walls.name = "WallMap"
	walls.unique_name_in_owner = true
	walls.mesh_library = load("res://resources/mesh_library/cliff_mesh_library.tres") as MeshLibrary
	walls.cell_center_y = false
	root.add_child(walls)
	for part: String in ["RockBase", "RockSealed", "RockShortcut", "Skyline"]:
		var rock: Node3D = _instance(ROCK_PATH.replace("_Rock", "_" + part), part)
		rock.visible = part != "RockShortcut"
		root.add_child(rock)

	_reserve()
	_add_forest(root)
	_add_ruins(root)
	_add_gates(root)
	_add_boss(root)
	_add_hazards(root)
	_add_enemies(root)
	_add_dressing(root)
	_add_grass(root)
	return root


static func _add_sky(root: Node3D) -> void:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	var env := Environment.new()
	env.resource_local_to_scene = true
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = load("res://resources/Environment/pixel_sky_cloudy_stars.tres") as Material
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.74, 0.86)
	env.fog_enabled = true
	env.fog_density = 0.009
	env.fog_sky_affect = 0.06
	env.fog_light_color = Color(0.36, 0.44, 0.55)
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.transform.basis = Basis(Vector3(0.87758255, 0, 0.47942555), Vector3(0.34391883, 0.6967067, -0.6295392), Vector3(-0.334019, 0.7173561, 0.61141765))
	root.add_child(sun)
	var cycle := Node3D.new()
	cycle.name = "DayLightCycle"
	cycle.set_script(load("res://Scripts/Environment/day_night_cycle.gd"))
	var moon_light := DirectionalLight3D.new()
	moon_light.name = "MoonLight"
	moon_light.light_color = Color(0.665, 0.798, 1)
	cycle.add_child(moon_light)
	var moon: Node3D = _instance("res://resources/OutdoorParts/moon.glb", "moon")
	moon.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -200))
	moon_light.add_child(moon)
	root.add_child(cycle)
	for pair: Array in [["sun_light", sun], ["moon_light", moon_light], ["world_environment", world], ["moon_mesh_node", moon],
			["moon_rotation_degrees", Vector3(0, 180, 0)], ["day_ambient", Color(0.6, 0.68, 0.8)], ["day_ambient_energy", 0.74],
			["day_background_energy", 0.8], ["night_ambient", Color(0.46, 0.56, 0.83)], ["night_ambient_energy", 0.55], ["night_moon_energy", 0.34]]:
		cycle.set(str(pair[0]), pair[1])
	var setup := Node3D.new()
	setup.name = "WorldSceneInitializer"
	setup.set_script(load("res://Scripts/WorldSceneInitializerModule.gd"))
	for key: String in ["create_floor", "create_ceiling", "setup_dark_retro_environment", "attach_torch_to_player"]:
		setup.set(key, false)
	setup.set("particle_color", Color(0.9, 0.96, 1.0, 0.4))
	root.add_child(setup)
	var title: Node3D = _instance("res://Scenes/UI/LevelTitleTrigger.tscn", "LevelTitle")
	title.set("level_title", "STONE\nTRAIL")
	root.add_child(title)


static func _add_marker(root: Node3D, marker_name: String, mouth: Array[Vector2i]) -> void:
	var marker := Marker3D.new()
	marker.name = marker_name
	marker.unique_name_in_owner = true
	# Back to the door, looking out.
	marker.transform = Transform3D(Basis(Vector3.UP, _yaw(-mouth[2]) + PI), _at(mouth[1]))
	root.add_child(marker)


## Cells no prop or monster may take: doors, arrivals, gates and the plaza where the puzzle goes.
static func _reserve() -> void:
	var mouths: Array[Array] = [_plan.main_cave, _plan.cave_top, _plan.north_gate, _plan.south_gate]
	mouths.append_array(_plan.grottos)
	for mouth: Array in mouths:
		_take(mouth[1] as Vector2i, 2)
	_take(StoneTrailLayout.PLAZA, 2)


static func _add_forest(root: Node3D) -> void:
	# Everything beside a forest path is thick with trees; they thin out as the ground turns to rock.
	var spots: Dictionary[Vector2i, Array] = {}
	for z: int in range(56, 108):
		for x: int in range(StoneTrailLayout.REGION.position.x, 76):
			var cell := Vector2i(x, z)
			if _plan.open.has(cell) or _plan.shortcut.has(cell) or _plan.chasm.has(cell):
				continue
			var edge: int = _edge_distance(cell, 5)
			if edge > 5 or _near_mouth(cell, 2) or _beside_shortcut(cell):
				continue
			var thick: float = smoothstep(62.0, 88.0, float(z))
			var chance: float = (0.75 if edge <= 2 else 0.3) * pow(thick, 2.2)
			if _rng.randf() > chance:
				continue
			for n: int in (2 if thick > 0.9 and edge == 1 else 1):
				# Young trees lean back from the path, old ones stand behind them: roots never fill the trail.
				var at := Vector2(x * 2.0 + 1.0, z * 2.0 + 1.0) + _away_from_path(cell) * 0.75 + Vector2(_rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.35, 0.35))
				var size: float = (_rng.randf_range(0.26, 0.4) if edge == 1 else _rng.randf_range(0.45, 0.8)) * lerpf(0.75, 1.0, thick)
				var pose := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(at.x, _rock.height_at(at) - 0.25, at.y))
				var key := Vector2i(floori(at.x / 48.0), floori(at.y / 48.0))
				if not spots.has(key):
					spots[key] = [[], [], []]
				(spots[key][_rng.randi_range(0, 2)] as Array).append(pose)
	var forest := Node3D.new()
	forest.name = "Forest"
	for key: Vector2i in spots:
		for kind: int in 3:
			var poses: Array = spots[key][kind]
			if poses.is_empty():
				continue
			var node := TreeBatch.new()
			node.tree = load(TREES[kind]) as Mesh
			var typed: Array[Transform3D] = []
			typed.assign(poses)
			node.poses = typed
			node.name = "Trees_%d_%d_%d" % [key.x, key.y, kind]
			forest.add_child(node)
	_bake(root, forest)


## Crumbling brick: wall runs along the path and arches over it, in the Gloom Reach stone.
static func _add_ruins(root: Node3D) -> void:
	var tris: Dictionary[int, PackedVector3Array] = {}
	var normals: Dictionary[int, PackedVector3Array] = {}
	var cells: Array[Vector2i] = _sorted(_plan.open)
	_shuffle(cells)
	var walled: Dictionary[Vector2i, bool] = {}
	var runs: int = 0
	for cell: Vector2i in cells:
		if runs >= 24:
			break
		if cell.y > 80 or walled.has(cell):
			continue
		for step: Vector2i in CaveGenerator.DIRS:
			var along := Vector2i(absi(step.y), absi(step.x))
			var run: Array[Vector2i] = []
			for i: int in 6:
				var c: Vector2i = cell + along * i
				if not _plan.open.has(c) or _plan.open.has(c + step) or _plan.shortcut.has(c + step) or walled.has(c) or _near_mouth(c, 3) or _beside_shortcut(c + step):
					break
				run.append(c)
			if run.size() < 3:
				continue
			for c: Vector2i in run:
				for near: Vector2i in CaveGenerator.DIRS:
					walled[c + near] = true
				walled[c] = true
			_wall_run(tris, normals, run, step, along)
			runs += 1
			break
	# Arches: where the forest turns to stone, on the way to the cave, at the plaza, before the boss.
	var arches: int = 0
	var spaced: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if arches >= 7:
			break
		if cell.y > 82 or walled.has(cell) or _near_mouth(cell, 3):
			continue
		for along: Vector2i in [Vector2i(0, 1), Vector2i(1, 0)]:
			var across := Vector2i(along.y, along.x)
			if _plan.open.has(cell - across) or not _plan.open.has(cell + along) or not _plan.open.has(cell - along):
				continue
			var width: int = 0
			while _plan.open.has(cell + across * width) and width < 4:
				width += 1
			if width > 2 or _plan.chasm.has(cell - across) or _plan.chasm.has(cell + across * width) or _plan.shortcut.has(cell + across * width) or _plan.shortcut.has(cell - across):
				continue
			if spaced.any(func(other: Vector2i) -> bool: return (other - cell).length() < 16.0):
				continue
			spaced.append(cell)
			_arch(tris, normals, cell, across, width)
			arches += 1
			break
	var ruins := Node3D.new()
	ruins.name = "Ruins"
	var brick: Material = load(MATERIALS + "M_Brick.tres") as Material
	for key: int in tris:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = tris[key]
		arrays[Mesh.ARRAY_NORMAL] = normals[key]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance3D.new()
		node.name = "Masonry%d" % key
		node.mesh = mesh
		node.material_override = brick
		ruins.add_child(node)
	_bake(root, ruins)


static func _wall_run(tris: Dictionary[int, PackedVector3Array], normals: Dictionary[int, PackedVector3Array], run: Array[Vector2i], step: Vector2i, along: Vector2i) -> void:
	var out := Vector3(step.x, 0, step.y)
	var side := Vector3(along.x, 0, along.y)
	var tall: float = _rng.randf_range(3.0, 4.6)
	var columns: int = run.size() * 3
	var start: Vector3 = _at(run[0]) - side + out * 1.42
	for i: int in columns:
		# Whole in the middle, broken down toward the ends, with a gap now and then.
		var middle: float = 1.0 - absf((i + 0.5) / columns * 2.0 - 1.0)
		var h: float = tall * clampf(0.3 + middle * 1.1, 0.0, 1.0) - _rng.randi_range(0, 3) * 0.29
		if _rng.randf() < 0.07:
			h = 0.58
		_box(tris, normals, run[0].y, start + side * ((i + 0.5) * 0.6667) + Vector3.UP * (h * 0.5 - 0.1), side * 0.6667 + Vector3(0, h, 0) + out * 0.9)
	# Fallen blocks at the foot.
	for i: int in run.size():
		if _rng.randf() < 0.5:
			_box(tris, normals, run[0].y, start + side * _rng.randf_range(0.3, columns * 0.6) - out * _rng.randf_range(0.6, 0.85) + Vector3.UP * 0.14, Vector3(0.5, 0.3, 0.36))


static func _arch(tris: Dictionary[int, PackedVector3Array], normals: Dictionary[int, PackedVector3Array], cell: Vector2i, across: Vector2i, width: int) -> void:
	var side := Vector3(across.x, 0, across.y)
	var deep := Vector3(absf(side.z), 0, absf(side.x))
	var left: Vector3 = _at(cell) - side * 1.35
	var span: float = width * 2.0 + 0.7
	for i: int in 2:
		_box(tris, normals, cell.y, left + side * (span * i) + Vector3.UP * 1.75, side * 0.95 + deep * 1.2 + Vector3.UP * 3.7)
		_box(tris, normals, cell.y, left + side * (span * i) + Vector3.UP * 3.5, side * 1.2 + deep * 1.45 + Vector3.UP * 0.35)
	var stones: int = 9
	for i: int in stones:
		if i == stones - 3 and _rng.randf() < 0.5:
			continue
		var t: float = (i + 0.5) / stones
		_box(tris, normals, cell.y, left + side * (span * t) + Vector3.UP * (3.55 + sin(t * PI) * 1.15), side * (span / stones + 0.04) + deep * 1.05 + Vector3.UP * (0.95 + _rng.randi_range(0, 2) * 0.16))


static func _box(tris: Dictionary[int, PackedVector3Array], normals: Dictionary[int, PackedVector3Array], z: int, at: Vector3, size: Vector3) -> void:
	var key: int = floori(z / 24.0)
	var verts: PackedVector3Array = tris.get(key, PackedVector3Array())
	var norms: PackedVector3Array = normals.get(key, PackedVector3Array())
	var h: Vector3 = size.abs() * 0.5
	for axis: int in 3:
		for way: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = 1.0
			var c: Vector3 = at + n * h
			var q: Array[Vector3] = [c - u * h - v * h, c + u * h - v * h, c + u * h + v * h, c - u * h + v * h]
			verts.append_array([q[0], q[2], q[1], q[0], q[3], q[2]] if way > 0.0 else [q[0], q[1], q[2], q[0], q[2], q[3]])
			for i: int in 6:
				norms.append(n)
	tris[key] = verts
	normals[key] = norms


static func _add_gates(root: Node3D) -> void:
	var gates := Node3D.new()
	gates.name = "Gates"
	root.add_child(gates)
	var south: Node3D = _gate("StoneGate", _plan.south_gate, "res://Scenes/FeroShaw.tscn", "SpawnPoint_StoneTrail",
		"The trail runs back down into the trees. Return to FERO SHAW?")
	gates.add_child(south)
	gates.add_child(_gate("StoneGate_GloomReach", _plan.north_gate, "res://Scenes/GloomReach.tscn", "SpawnPoint",
		"The pass opens onto a frozen height. Ascend to GLOOM REACH?"))
	# The pass is solid rock up here: the arch stands in front of it, around a dark tunnel.
	var north: Node3D = gates.get_node("StoneGate_GloomReach") as Node3D
	var back := Vector3(-_plan.north_gate[2].x, 0.0, -_plan.north_gate[2].y)
	north.position += back * 1.5
	north.set("initial_cell", _plan.north_gate[0])
	var tunnel := MeshInstance3D.new()
	tunnel.name = "PassTunnel"
	var hole := QuadMesh.new()
	hole.size = Vector2(2.1, 2.8)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.02, 0.035, 0.06)
	hole.material = black
	tunnel.mesh = hole
	tunnel.transform = Transform3D(Basis(Vector3.UP, _yaw(-_plan.north_gate[2])), north.position + Vector3.UP * 1.4)
	gates.add_child(tunnel)
	gates.add_child(CaveFloorBuilder._omni("PassLight", north.position + back * 1.6 + Vector3.UP * 2.6, Color(0.45, 0.75, 1.0), 2.6, 7.0))
	var caves := Node3D.new()
	caves.name = "Caves"
	root.add_child(caves)
	caves.add_child(_cave("MainCave", _plan.main_cave, "StoneTrailCave1", "SpawnPoint",
		"Cold, wet air breathes out of the mountain. The only way up is through. Enter the cave?", Color(1.0, 0.22, 0.12), 1.75))
	# Shut from this side until the party has opened it from inside with both key halves.
	var top: Node3D = _cave("CaveTop", _plan.cave_top, "StoneTrailCave3", "ExitArrival",
		"The stair drops back into the dark. Climb down into the cave?", Color(0.35, 0.6, 1.0), 1.35)
	top.set_script(load("res://Scripts/Environment/TwinKeyDoor.gd"))
	for pair: Array in [["object_id", "stone_trail_cave_top"], ["snap_to_floor_center", false], ["initial_cell", _plan.cave_top[0]], ["from_outside", true],
			["target_dungeon_scene", "res://Scenes/Caves/StoneTrailCave3.tscn"], ["arrival_point_name", "ExitArrival"],
			["prompt_text", "The stair drops back into the dark. Climb down into the cave?"]]:
		top.set(str(pair[0]), pair[1])
	var slab := MeshInstance3D.new()
	slab.name = "Slab"
	slab.mesh = load(MATERIALS + "SM_KeySlab.res") as Mesh
	slab.material_override = load(MATERIALS + "M_RockRoom.tres") as Material
	slab.position = Vector3(0.0, 0.0, 1.0)
	top.add_child(slab)
	caves.add_child(top)
	var words: Array[String] = ["Claw marks ring a low hole in the rock. Crawl inside?", "Something has dragged bones into this crack. Squeeze through?",
		"A faint green glow flickers deep in the ice. Go in?"]
	for i: int in 3:
		caves.add_child(_cave("Grotto%d" % (i + 1), _typed(_plan.grottos[i]), "StoneTrailGrotto%d" % (i + 1), "SpawnPoint", words[i], Color(0.25, 1.0, 0.65), 1.0))
	# Skulls on stakes either side of the way in.
	var side := Vector3(1, 0, 0)
	var front: Vector3 = _at(_plan.main_cave[1])
	for s: float in [-1.0, 1.0]:
		var at: Vector3 = front + side * (s * 3.1) + Vector3(0, 0, -1.0)
		at.y = maxf(0.0, _rock.height_at(Vector2(at.x, at.z)) - 0.3)
		caves.add_child(_prop(SHAW + "bone_charm_totem.glb", "CaveTotem", at, -12.0 * s, 1.5))


static func _gate(gate_name: String, mouth: Array[Vector2i], target: String, arrival: String, words: String) -> Node3D:
	var gate: Node3D = _instance("res://Scenes/Environment/StoneGate.tscn", gate_name)
	gate.set_script(load("res://Scripts/Environment/StoneGate.gd"))
	gate.transform = Transform3D(Basis(Vector3.UP, _yaw(-mouth[2]) + PI * 0.5).scaled(Vector3.ONE * 1.5), _at(mouth[0]))
	gate.set("object_id", "stone_trail_" + gate_name.to_snake_case())
	gate.set("snap_to_floor_center", false)
	gate.set("target_dungeon_scene", target)
	gate.set("arrival_point_name", arrival)
	gate.set("prompt_text", words)
	return gate


static func _cave(cave_name: String, mouth: Array[Vector2i], scene: String, arrival: String, words: String, glow: Color, size: float) -> Node3D:
	var cave: Node3D = _instance(MOUTH_PATH, cave_name)
	cave.transform = Transform3D(Basis(Vector3.UP, _yaw(-mouth[2])).scaled(Vector3.ONE * size), _at(mouth[0]) - Vector3(mouth[2].x, 0, mouth[2].y) * (1.0 - 0.55 * size))
	cave.set("object_id", "stone_trail_" + cave_name.to_snake_case())
	cave.set("initial_cell", mouth[0])
	cave.set("target_dungeon_scene", "res://Scenes/Caves/%s.tscn" % scene)
	cave.set("arrival_point_name", arrival)
	cave.set("prompt_text", words)
	var light := OmniLight3D.new()
	light.name = cave_name + "Glow"
	light.light_color = glow
	light.light_energy = 4.0
	light.omni_range = 6.0
	light.position = Vector3(0, 1.1, 1.5)
	cave.add_child(light)
	return cave


static func _add_boss(root: Node3D) -> void:
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	root.add_child(enemies)
	_take(StoneTrailLayout.BOSS, 2)
	var boss: Node3D = _blob("BlobMonsterBoss", StoneTrailLayout.BOSS, 3.0, 7)
	for pair: Array in [["has_minions", true], ["minion_data", load("res://Data/Enemies/EnBlob.tres")], ["minion_level", 4], ["minion_scale", 1.2],
			["earth_shake_size", 2], ["earth_shake_loops", 2], ["wait_for_quake_before_combat", true], ["arcanum_glow", true],
			["reward_spell_books", 1], ["reward_skill_crystals", 1]]:
		boss.set(str(pair[0]), pair[1])
	enemies.add_child(boss)
	var shard: Node3D = _instance(OBJ + "ArcanumShard.tscn", "ArcanumShard")
	shard.position = _at(StoneTrailLayout.BOSS)
	shard.set("shard_id", "stonetrail_blob")
	shard.set("level_name", "Stone Trail")
	root.add_child(shard)
	shard.set("boss", NodePath("../Enemies/BlobMonsterBoss"))


static func _add_hazards(root: Node3D) -> void:
	# Rock tentacles root in the cliff foot, one step off the path, so they lash but never block.
	var hazards := Node3D.new()
	hazards.name = "Hazards"
	root.add_child(hazards)
	var made: Array[Vector2i] = []
	var cells: Array[Vector2i] = _sorted(_plan.open)
	_shuffle(cells)
	for cell: Vector2i in cells:
		if made.size() >= 15:
			break
		if cell.y > 78 or _used.has(cell) or _near_mouth(cell, 4) or made.any(func(o: Vector2i) -> bool: return (o - cell).length() < 9.0):
			continue
		for step: Vector2i in CaveGenerator.DIRS:
			var rock: Vector2i = cell + step
			if _plan.open.has(rock) or _plan.chasm.has(rock) or _beside_shortcut(rock):
				continue
			var lash: Node3D = _instance("res://Scenes/Environment/RockTentacleHazard.tscn", "RockTentacle%d" % (made.size() + 1))
			lash.transform = Transform3D(Basis(Vector3.UP, _yaw(-step)).scaled(Vector3.ONE * _rng.randf_range(1.5, 2.1)), _at(cell) + Vector3(step.x, 0, step.y) * 1.25)
			lash.set("trigger_radius", 1.7)
			lash.set("min_damage", 5 if cell.y > 36 else 8)
			lash.set("max_damage", 10 if cell.y > 36 else 15)
			hazards.add_child(lash)
			made.append(cell)
			break


static func _add_enemies(root: Node3D) -> void:
	var enemies: Node = root.get_node("Enemies")
	# Blobs need elbow room, so they sit where paths meet.
	var low: Array[Vector2i] = _roomy(38, 82)
	var high: Array[Vector2i] = _roomy(6, 32)
	for i: int in 6:
		var cell: Vector2i = _claim(low, 9.0)
		if cell != Vector2i.MAX:
			enemies.add_child(_blob("BlobMonster%d" % (i + 1), cell, 2.4, 3))
	for i: int in 4:
		var cell: Vector2i = _claim(high, 7.0)
		if cell != Vector2i.MAX:
			var blob: Node3D = _blob("CorruptedBlob%d" % (i + 1), cell, 2.8, 5)
			blob.set("base_data", load("res://Data/Enemies/EnCorruptBlob.tres"))
			blob.set("arcanum_glow", true)
			enemies.add_child(blob)
	var paths_low: Array[Vector2i] = _between(40, 86)
	var paths_high: Array[Vector2i] = _between(6, 32)
	for i: int in 7:
		enemies.add_child(_walker("Beast%d" % (i + 1), "res://Scenes/Enemies/BeastWorldEnemy.tscn", _claim(paths_low, 10.0), 4))
	for i: int in 5:
		enemies.add_child(_walker("CyberLich%d" % (i + 1), "res://Scenes/Enemies/CyberLichWorldEnemy.tscn", _claim(paths_high, 9.0), 6))
	# Glowshell crabs sleep under the path by day and crawl at night.
	var crab_scene: String = "res://Scenes/Enemies/GlowCrabNightEnemy.tscn"
	if ResourceLoader.exists(crab_scene):
		for i: int in 12:
			var crab: Node3D = _instance(crab_scene, "GlowCrab%d" % (i + 1))
			crab.position = _at(_claim(paths_low if i < 8 else paths_high, 7.0))
			crab.set("level", 5 if i < 8 else 7)
			enemies.add_child(crab)
	else:
		push_warning("StoneTrailBuilder: %s is not here yet, no night crabs placed." % crab_scene)


static func _blob(blob_name: String, cell: Vector2i, size: float, level: int) -> Node3D:
	var blob: Node3D = _instance("res://Scenes/Enemies/BlobMonster.tscn", blob_name)
	blob.position = _at(cell)
	blob.set("boss_scale", size)
	blob.set("boss_level", level)
	blob.set("reward_spell_books", 0)
	blob.set("reward_skill_crystals", 0)
	return blob


static func _walker(walker_name: String, scene: String, cell: Vector2i, level: int) -> Node3D:
	var walker: Node3D = _instance(scene, walker_name)
	walker.transform = Transform3D(Basis(Vector3.UP, _rng.randi_range(0, 3) * PI * 0.5), _at(cell))
	walker.set("is_night_only", false)
	walker.set("level", level)
	# Checks for open cells before each step; the plain patrol would walk through rock.
	walker.set("enable_feed_wander", true)
	walker.set("wander_feed_weight", 0.0)
	return walker


static func _add_dressing(root: Node3D) -> void:
	var props := Node3D.new()
	props.name = "Props"
	root.add_child(props)
	# The old camp: someone sat here with their back to a wall that is not quite a wall.
	props.add_child(_prop(OBJ + "Campfire.tscn", "CampFire", _at(StoneTrailLayout.CAMP), 0.0, 1.0))
	_take(StoneTrailLayout.CAMP, 1)
	_add_chest(props, "CampChest", StoneTrailLayout.CAMP + Vector2i(1, -2), 90, ["PotHp50", "PotMana25", "PotRevive"], [])
	_used[StoneTrailLayout.CAMP + Vector2i(1, -2)] = true
	# A reward at the end of every blind path that has no cave.
	var dead: Array[Vector2i] = _plan.dead_lower.duplicate()
	dead.append_array(_plan.dead_upper)
	var chests: int = 0
	for node: Vector2i in dead:
		if _used.has(node) or _near_mouth(node, 3):
			continue
		_used[node] = true
		if chests % 2 == 0:
			var gear: Array[String] = []
			gear.append("TokenPartyGearAdv" if node.y < 36 else "TokenPartyGear")
			_add_chest(props, "TrailChest%d" % (chests + 1), node, 60 + _rng.randi_range(0, 6) * 10, ["PotHp50", "PotMana25"], gear)
		else:
			var heap: Node3D = _instance(OBJ + "BoneHeap.tscn", "TrailBones%d" % (chests + 1))
			heap.position = _at(node)
			heap.set("object_id", "stone_trail_bones_%d" % (chests + 1))
			heap.set("guaranteed_items", _items([], ["TokenPartyGearBone"]))
			heap.set("gold_amount", 40)
			props.add_child(heap)
		chests += 1
	# Bones, stakes and dead trees in the cliff foot beside the path, more of them higher up.
	var edges: Array[Vector2i] = _sorted(_plan.open)
	_shuffle(edges)
	var made: Dictionary[String, int] = {}
	var wanted: Dictionary[String, int] = {"tree": 46, "bones": 20, "totem": 15, "shroom": 26}
	var last: Dictionary[String, Array] = {"tree": [], "bones": [], "totem": [], "shroom": []}
	for cell: Vector2i in edges:
		if _near_mouth(cell, 2):
			continue
		var kind: String = ["tree", "tree", "bones", "totem", "shroom"][_rng.randi_range(0, 4)]
		if int(made.get(kind, 0)) >= wanted[kind] or (kind == "shroom" and cell.y < 50) or (kind == "tree" and cell.y > 86) or (kind == "totem" and cell.y > 84):
			continue
		if (last[kind] as Array).any(func(o: Vector2i) -> bool: return (o - cell).length() < (5.0 if kind == "tree" else 8.0)):
			continue
		for step: Vector2i in CaveGenerator.DIRS:
			var rock: Vector2i = cell + step
			if _plan.open.has(rock) or _plan.chasm.has(rock) or _beside_shortcut(rock):
				continue
			var out := Vector3(step.x, 0, step.y)
			var at: Vector3 = _at(cell) + out * (2.3 if kind == "tree" else 1.15) + Vector3(out.z, 0, out.x) * _rng.randf_range(-0.6, 0.6)
			if kind == "tree":
				at.y = _rock.height_at(Vector2(at.x, at.z)) - 0.5
				if at.y > 7.0:
					break
			var turn: float = _rng.randf() * 360.0
			match kind:
				"tree": props.add_child(_prop(SHAW + "dead_gnarled_tree.glb", "GnarledTree", at, turn, _rng.randf_range(0.8, 1.35)))
				"bones": props.add_child(_prop(SHAW + "BonePile.gltf", "Bones", at - out * 0.5 - Vector3(0.45, 0, 0.5), 0.0, 0.34))
				"totem": props.add_child(_prop(SHAW + "bone_charm_totem.glb", "Totem", at, rad_to_deg(_yaw(-step)), _rng.randf_range(0.95, 1.3)))
				"shroom": props.add_child(_prop(SHAW + "glowing_mushrooms.glb", "Mushrooms", at - out * 0.15, turn, _rng.randf_range(0.5, 0.9)))
			made[kind] = int(made.get(kind, 0)) + 1
			(last[kind] as Array).append(cell)
			break


static func _add_chest(parent: Node3D, chest_name: String, cell: Vector2i, gold: int, potions: Array[String], loot: Array[String]) -> void:
	var chest: Node3D = _instance(OBJ + "chest.tscn", chest_name)
	var face: float = 0.0
	for step: Vector2i in CaveGenerator.DIRS:
		if _plan.open.has(cell + step):
			face = _yaw(step)
	chest.transform = Transform3D(Basis(Vector3.UP, face).scaled(Vector3.ONE * 0.5), _at(cell))
	chest.set("object_id", "stone_trail_" + chest_name.to_snake_case())
	chest.set("gold_amount", gold)
	chest.set("guaranteed_items", _items(potions, loot))
	parent.add_child(chest)


static func _add_grass(root: Node3D) -> void:
	var blue := ShaderMaterial.new()
	blue.shader = load("res://Shaders/environment/pixel_grass.gdshader") as Shader
	blue.set_shader_parameter("atlas", load("res://resources/grass/pixel_grass_atlas.png"))
	blue.set_shader_parameter("frost_amount", 0.7)
	for spec: Array in [["GrassScatter", [FLOOR_FOREST], 9, null], ["GrassScatterMountain", [FLOOR_VERGE], 3, blue]]:
		var grass := Node3D.new()
		grass.name = str(spec[0])
		grass.set_script(load("res://Scripts/Environment/grass_scatter.gd"))
		var ids: Array[int] = []
		ids.assign(spec[1])
		grass.set("valid_floor_item_ids", ids)
		grass.set("tufts_per_tile", int(spec[2]))
		root.add_child(grass)
		grass.set("floor_map", root.get_node("FloorMap"))
		if spec[3] != null:
			grass.set("sprite_material", spec[3])
			grass.set("kind_weights", PackedFloat32Array([1.5, 3.0, 2.5, 0.1, 0.2, 0.6, 2.0, 1.2]))
	# Lets a hand-painted knature tile pick up the pixel ground like on the other maps.
	var applier: Node = (load("res://Shaders/environment/PixelGroundApplier.tscn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	root.add_child(applier)


## Saves a mesh-heavy branch as its own compressed scene and puts an instance of it in the level.
static func _bake(root: Node3D, branch: Node3D) -> void:
	var branch_name: String = branch.name
	var path: String = ROCK_PATH.replace("_Rock", "_" + branch_name)
	if _save(branch, path, ResourceSaver.FLAG_COMPRESS):
		root.add_child(_instance(path, branch_name))


# --- Helpers -----------------------------------------------------------------------------------

static func _typed(mouth: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(mouth)
	return out


static func _at(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * 2.0 + 1.0, 0.0, cell.y * 2.0 + 1.0)


## Y turn that points a +Z-facing model along `step`.
static func _yaw(step: Vector2i) -> float:
	return atan2(float(step.x), float(step.y))


static func _prop(path: String, prop_name: String, at: Vector3, turn_degrees: float, size: float) -> Node3D:
	var node: Node3D = _instance(path, prop_name)
	node.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(turn_degrees)).scaled(Vector3.ONE * size), at)
	return node


static func _instance(path: String, node_name: String) -> Node3D:
	var node: Node3D = (load(path) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	node.name = node_name
	return node


static func _items(potions: Array[String], loot: Array[String]) -> Array[ItemData]:
	var out: Array[ItemData] = []
	for item: String in potions:
		out.append(load(POTIONS + item + ".tres") as ItemData)
	for item: String in loot:
		out.append(load(LOOT + item + ".tres") as ItemData)
	return out


static func _take(cell: Vector2i, radius: int) -> void:
	for z: int in range(-radius, radius + 1):
		for x: int in range(-radius, radius + 1):
			_used[cell + Vector2i(x, z)] = true


static func _near_mouth(cell: Vector2i, radius: int) -> bool:
	var mouths: Array[Array] = [_plan.main_cave, _plan.cave_top, _plan.north_gate, _plan.south_gate]
	mouths.append_array(_plan.grottos)
	return mouths.any(func(m: Array) -> bool: return StoneTrailLayout._near(cell, m[0] as Vector2i) <= radius)


## Nothing may stick out of the rock that vanishes when the shortcut opens.
static func _beside_shortcut(cell: Vector2i) -> bool:
	for z: int in range(-2, 3):
		for x: int in range(-2, 3):
			if _plan.shortcut.has(cell + Vector2i(x, z)):
				return true
	return false


static func _away_from_path(cell: Vector2i) -> Vector2:
	var away := Vector2.ZERO
	for z: int in range(-1, 2):
		for x: int in range(-1, 2):
			if _plan.open.has(cell + Vector2i(x, z)):
				away -= Vector2(x, z)
	return away.limit_length(1.0)


static func _edge_distance(cell: Vector2i, limit: int) -> int:
	for r: int in range(1, limit + 1):
		for z: int in range(-r, r + 1):
			for x: int in range(-r, r + 1):
				if _plan.open.has(cell + Vector2i(x, z)):
					return r
	return limit + 1


static func _between(from_z: int, to_z: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in _sorted(_plan.open):
		if cell.y >= from_z and cell.y < to_z and not _used.has(cell) and (cell - StoneTrailLayout.START).length() > 14.0:
			out.append(cell)
	_shuffle(out)
	return out


## Cells with open ground all round.
static func _roomy(from_z: int, to_z: int) -> Array[Vector2i]:
	return _between(from_z, to_z).filter(func(cell: Vector2i) -> bool: return CaveGenerator._all8_open(_plan.open, cell))


## Takes the next cell that keeps its distance from everything claimed before. MAX when none is left.
static func _claim(from: Array[Vector2i], spacing: float) -> Vector2i:
	for room: float in [spacing, spacing * 0.6]:
		for cell: Vector2i in from:
			if _used.has(cell) or _claimed.any(func(o: Vector2i) -> bool: return (o - cell).length() < room):
				continue
			_claimed.append(cell)
			_used[cell] = true
			return cell
	return Vector2i.MAX


static var _claimed: Array[Vector2i] = []


static func _sorted(cells: Dictionary[Vector2i, bool]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(cells.keys())
	out.sort()
	return out


static func _shuffle(cells: Array[Vector2i]) -> void:
	CaveGenerator._shuffle(cells, _rng)


static func _save(root: Node3D, path: String, flags: int) -> bool:
	CaveFloorBuilder._set_owner_recursive(root, root)
	var packed := PackedScene.new()
	var failed: Error = packed.pack(root)
	root.free()
	if failed == OK:
		failed = ResourceSaver.save(packed, path, flags)
	if failed != OK:
		push_error("StoneTrailBuilder: could not save %s (error %d)." % [path, failed])
		return false
	packed.take_over_path(path)
	print("StoneTrailBuilder: saved %s" % path)
	return true
