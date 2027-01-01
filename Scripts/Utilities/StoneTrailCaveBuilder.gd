# res://Scripts/Utilities/StoneTrailCaveBuilder.gd
class_name StoneTrailCaveBuilder
extends RefCounted
## Builds the caves of the Stone Trail on top of CaveFloorBuilder:
##   StoneTrailCave1 (in from the lower trail, statue, first key half)
##     stairs up -> StoneTrailCave2 (big dark caverns, damp torches, ghosts)
##       stairs up -> StoneTrailCave3 (second key half, sealed door) -> the plaza above
##   StoneTrailGrotto1-3: one-room dens with treasure.
## Run: GenerateStoneTrail.gd -- caves. Overwrites all six scenes. Change a "seed" for another layout.

const CAVES: String = "res://Scenes/Caves/"
const TRAIL: String = "res://Scenes/StoneTrail.tscn"
const LEVEL_SCRIPT: String = "res://Scripts/Environment/StoneTrailCave.gd"
const MATERIALS: String = "res://resources/Environment/stone_trail/"
const SLAB_PATH: String = MATERIALS + "SM_KeySlab.res"
const HALF_PATH: String = MATERIALS + "SM_KeyHalf.res"
const GLOW_PATH: String = MATERIALS + "M_KeyGlow.tres"
const STATUE: String = "res://Scenes/Objects/OldScriptStatue.tscn"
const KEY_HALF: String = "res://Scenes/Objects/StoneKeyHalf.tscn"
const KEY_DOOR: String = "res://Scenes/Objects/TwinKeyDoor.tscn"
const HEAP: String = "res://Scenes/Objects/BoneHeap.tscn"
const SHAW: String = "res://resources/Evershaw/"
const POT: String = "res://Data/Items/Consumables/"
const LOOT: String = "res://Data/Items/Loot/"
const FOE: String = "res://Data/Enemies/"

const CRAB: String = FOE + "EnGlowCrab.tres"

static var _rng: RandomNumberGenerator
static var _taken: Dictionary[Vector2i, bool]


static func build() -> bool:
	for cfg: Dictionary in _floors():
		cfg["script"] = LEVEL_SCRIPT
		cfg["decorate"] = _decorate.bind(cfg)
		if CaveFloorBuilder.build_and_save(cfg).is_empty():
			return false
	return true


static func _floors() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{
			"name": "StoneTrailCave1", "title": "THE\nBONE DEN", "seed": 41, "grid_size": Vector2i(36, 36), "room_count": 9, "enemy_count": 9,
			"enemies": [
				{"data": CRAB, "pack": Vector2i(2, 3), "world_scale": 0.65, "level": 5},
				{"data": FOE + "EnScavengerCyclops.tres", "pack": Vector2i(2, 3), "level": 5},
				{"data": CRAB, "pack": Vector2i(2, 3), "world_scale": 0.65, "level": 5},
				{"data": FOE + "EnZombieSavage.tres", "pack": Vector2i(1, 2), "level": 5},
			],
			"chests": [{"gold": 60, "items": [POT + "PotHp50.tres", POT + "PotMana25.tres"]}, {"gold": 45, "items": [POT + "PotRevive.tres", POT + "PotHp25.tres"]}],
			"entry_kind": "mouth", "previous_scene": TRAIL, "previous_arrival": "SpawnPoint_StoneTrailCave", "entry_prompt": "Daylight. Step back out onto the STONE TRAIL?",
			"exit_is_stairs": true, "next_scene": CAVES + "StoneTrailCave2.tscn", "exit_prompt": "Wet steps climb into the dark. Go up to the second floor?",
			"ambient_energy": 0.5, "fill_light": 0.3, "eyes": 0.3,
			"statue": true, "key": StoneKeyHalf.LOWER, "dens": 3, "den_loot": ["TokenPartyGearBone", "TokenPartyGearAdv", "TokenPartyGearBone"],
		},
		{
			"name": "StoneTrailCave2", "title": "THE\nDROWNED DARK", "seed": 52, "grid_size": Vector2i(46, 46), "room_count": 5, "room_radius": Vector2i(5, 8), "pillar_cells": 20,
			"enemy_count": 5,
			"enemies": [{"data": CRAB, "pack": Vector2i(2, 3), "world_scale": 0.65, "level": 6}],
			"chests": [{"gold": 80, "items": [POT + "PotGroupHp25.tres", POT + "PotMana50.tres"]}, {"gold": 70, "items": [LOOT + "TokenPartyGearAdv.tres", POT + "PotRevive.tres"]},
				{"gold": 90, "items": [POT + "PotHp100.tres", POT + "PotCatnip.tres"]}],
			"entry_kind": "hole", "previous_scene": CAVES + "StoneTrailCave1.tscn", "previous_arrival": "ExitArrival", "entry_prompt": "The steps drop away below. Climb back down to the first floor?",
			"exit_is_stairs": true, "next_scene": CAVES + "StoneTrailCave3.tscn", "exit_prompt": "The air is drier up there. Climb to the third floor?",
			"bgm": "Environment/dungeon-creepy", "ambient_color": Color(0.16, 0.24, 0.34), "ambient_energy": 0.12, "fog_begin": 3.0, "fog_end": 17.0,
			"fill_light": 0.03, "torch_damp": 0.5, "eyes": 0.75, "line": "trail-damp", "whisper": 24.0, "haunts": 7, "lights": 0.45,
		},
		{
			"name": "StoneTrailCave3", "title": "THE\nHIGH DEN", "seed": 63, "grid_size": Vector2i(38, 38), "room_count": 10, "enemy_count": 10,
			"enemies": [
				{"data": CRAB, "pack": Vector2i(2, 3), "world_scale": 0.65, "level": 7},
				{"data": FOE + "EnRageWraith.tres", "pack": Vector2i(1, 2), "level": 6},
				{"data": CRAB, "pack": Vector2i(2, 3), "world_scale": 0.65, "level": 7},
				{"data": FOE + "EnOculatStriker.tres", "pack": Vector2i(1, 2), "level": 6},
				{"data": FOE + "EnZombieSavage.tres", "pack": Vector2i(2, 3), "level": 6},
			],
			"chests": [{"gold": 90, "items": [POT + "PotHp100.tres", POT + "PotMana50.tres"]}, {"gold": 75, "items": [POT + "PotGroupHp50.tres", POT + "PotRevive.tres"]}],
			"entry_kind": "hole", "previous_scene": CAVES + "StoneTrailCave2.tscn", "previous_arrival": "ExitArrival", "entry_prompt": "Something whispers below. Climb back down into the dark?",
			"exit_is_stairs": true, "next_scene": TRAIL, "next_arrival": "SpawnPoint_CaveTop", "exit_prompt": "Cold clean wind pours down the stair. Climb out to the top of the pass?",
			"ambient_energy": 0.5, "fill_light": 0.26, "eyes": 0.4,
			"door": true, "key": StoneKeyHalf.UPPER, "dens": 3, "den_loot": ["TokenPartyGearBone", "TokenPartyGearBoneSet", "TokenPartyGearAdv"],
		},
	]
	var small: Array[Dictionary] = [
		{"title": "CRAB\nNEST", "seed": 7, "enemies": [{"data": CRAB, "pack": Vector2i(3, 3), "world_scale": 0.65, "level": 5}], "enemy_count": 2,
			"chests": [{"gold": 120, "items": [LOOT + "TokenPartyGear.tres", POT + "PotHp50.tres"]}], "dens": 1, "den_loot": ["TokenPartyGearBone"]},
		{"title": "GNAWED\nHOLLOW", "seed": 18, "enemies": [{"data": FOE + "EnScavengerCyclops.tres", "pack": Vector2i(3, 3), "level": 6}, {"data": FOE + "EnZombieSavage.tres", "pack": Vector2i(2, 2), "level": 5}], "enemy_count": 2,
			"chests": [{"gold": 100, "items": [LOOT + "TokenPartyGearAdv.tres", POT + "PotRevive.tres"]}], "dens": 2, "den_loot": ["TokenPartyGearBone", "TokenPartyGear"]},
		{"title": "FROZEN\nCACHE", "seed": 29, "enemies": [{"data": FOE + "EnCyberLichPrime.tres", "pack": Vector2i(1, 1), "level": 7}, {"data": CRAB, "pack": Vector2i(2, 3), "world_scale": 0.65, "level": 7}], "enemy_count": 2,
			"chests": [{"gold": 200, "items": [LOOT + "TokenPartyGearBoneSet.tres", POT + "PotGroupHp50.tres"]}], "dens": 1, "den_loot": ["TokenPartyGearAdv"]},
	]
	for i: int in small.size():
		var cave: Dictionary = small[i]
		cave.merge({"name": "StoneTrailGrotto%d" % (i + 1), "grid_size": Vector2i(17, 17), "room_count": 1, "room_radius": Vector2i(4, 5), "no_exit": true, "exit_is_stairs": true,
			"pillar_cells": 30, "entry_kind": "mouth", "previous_scene": TRAIL, "previous_arrival": "SpawnPoint_Grotto%d" % (i + 1), "entry_prompt": "Crawl back out onto the STONE TRAIL?",
			"ambient_energy": 0.5, "fill_light": 0.3, "eyes": 0.25})
		out.append(cave)
	return out


static func _decorate(root: Node3D, layout: CaveGenerator.CaveLayout, cfg: Dictionary) -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = int(cfg["seed"]) + 77
	_taken = layout.blocked.duplicate()
	for cell: Vector2i in layout.enemies:
		_taken[cell] = true
	for chest: Node3D in root.get_node("Chests").get_children():
		_taken[_cell_of(chest)] = true
		_keep_reachable(_cell_of(chest))
	# Walls to keep the way in and out clear.
	for special: Vector2i in [layout.spawn_cell, layout.arrival_cell]:
		for z: int in range(-1, 2):
			for x: int in range(-1, 2):
				_taken[special + Vector2i(x, z)] = true
	var solid: Dictionary[Vector2i, bool] = layout.blocked.duplicate()
	for chest: Node3D in root.get_node("Chests").get_children():
		solid[_cell_of(chest)] = true
	var from_start: Dictionary[Vector2i, int] = CaveGenerator.bfs(layout.open_cells, layout.spawn_cell, solid)
	var from_end: Dictionary[Vector2i, int] = CaveGenerator.bfs(layout.open_cells, layout.arrival_cell, solid)

	# Same eye level as the trail outside. The map root is where the player script looks for it.
	root.set_meta("eye_height", 1.5)
	root.set_meta("battle_vertical_offset", -0.5)
	root.set("fill_light", float(cfg["fill_light"]))
	root.set("torch_damp", float(cfg.get("torch_damp", 1.0)))
	root.set("eyes", float(cfg["eyes"]))
	root.set("arrival_line", str(cfg.get("line", "")))
	root.set("whisper_seconds", float(cfg.get("whisper", 0.0)))
	var lights: Node3D = root.get_node("Lights") as Node3D
	for light: OmniLight3D in lights.get_children():
		light.light_energy *= float(cfg.get("lights", 1.0))
	if str(cfg["entry_kind"]) == "mouth":
		_add_daylight(root.get_node("EntryStairs") as Node3D, lights.get_node("EntryLight") as OmniLight3D)
	if bool(cfg.get("door", false)):
		_swap_door(root, layout, cfg)

	var props := Node3D.new()
	props.name = "Props"
	root.add_child(props)
	if bool(cfg.get("statue", false)):
		# In sight of the way in, a few steps ahead.
		var ahead: Vector2i = CaveGenerator.DIRS[CaveGenerator.DIR_ANGLES.find(layout.spawn_angle)]
		var spot: Vector2i = _spot(layout, solid, func(c: Vector2i) -> float:
			var off: Vector2i = c - layout.spawn_cell
			var forward: int = off.x * ahead.x + off.y * ahead.y
			var aside: int = absi(off.x * ahead.y) + absi(off.y * ahead.x)
			return -1000.0 if forward < 2 or forward > 5 else 10.0 - absf(forward - 3.0) - absf(aside - 1.0) * 2.0)
		var statue: Node3D = CaveFloorBuilder._instance(STATUE)
		statue.name = "OldScriptStatue"
		statue.position = _at(spot)
		statue.rotation.y = atan2(float(layout.spawn_cell.x - spot.x), float(layout.spawn_cell.y - spot.y))
		props.add_child(statue)
	if cfg.has("key"):
		# The hiding place: a far corner, off the way through.
		var spot: Vector2i = _spot(layout, solid, func(c: Vector2i) -> float:
			return float(from_start.get(c, 0) + from_end.get(c, 0)) + minf(12.0, float(mini(from_start.get(c, 0), from_end.get(c, 0)))))
		var key: Node3D = CaveFloorBuilder._instance(KEY_HALF)
		key.name = "StoneKeyHalf"
		key.position = _at(spot)
		key.set("object_id", "trail_key_" + str(cfg["key"]))
		key.set("half", str(cfg["key"]))
		props.add_child(key)
	_add_dens(root, props, lights, layout, solid, from_start, cfg)
	_add_haunts(root, layout, solid, from_start, int(cfg.get("haunts", 0)))


## Huge searchable heaps, bones all around them, blood and claw marks on the walls (StoneTrailCave).
static func _add_dens(root: Node3D, props: Node3D, lights: Node3D, layout: CaveGenerator.CaveLayout, solid: Dictionary[Vector2i, bool], from_start: Dictionary[Vector2i, int], cfg: Dictionary) -> void:
	var dens: Array[Vector2i] = []
	var loot: Array = cfg.get("den_loot", [])
	for i: int in int(cfg.get("dens", 0)):
		var spot: Vector2i = _spot(layout, solid, func(c: Vector2i) -> float:
			var open: int = 0
			for z: int in range(-1, 2):
				for x: int in range(-1, 2):
					open += int(layout.open_cells.has(c + Vector2i(x, z)))
			var apart: int = 14
			for other: Vector2i in dens:
				apart = mini(apart, CaveGenerator._manhattan(c, other))
			return apart * 2.0 + (4.0 if open in [6, 7, 8] else 0.0) + minf(8.0, float(from_start.get(c, 0))) * 0.5)
		dens.append(spot)
		var heap: Node3D = CaveFloorBuilder._instance(HEAP)
		heap.name = "BoneHeap%d" % (i + 1)
		heap.transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * 1.3), _at(spot))
		heap.set("object_id", "%s_bones_%d" % [str(cfg["name"]).to_snake_case(), i + 1])
		heap.set("gold_amount", 35 + _rng.randi_range(0, 5) * 5)
		var items: Array[ItemData] = [load(LOOT + str(loot[i]) + ".tres") as ItemData]
		heap.set("guaranteed_items", items)
		props.add_child(heap)
		lights.add_child(CaveFloorBuilder._omni("DenLight%d" % (i + 1), _at(spot) + Vector3.UP * 2.3, Color(1.0, 0.16, 0.07), 1.25, 7.0))
	var spots: PackedVector3Array = PackedVector3Array()
	for den: Vector2i in dens:
		spots.append(_at(den))
	root.set("den_spots", spots)

	# Loose bones and stakes against the walls: thick near a den, thin elsewhere. They block nothing.
	var cells: Array[Vector2i] = []
	cells.assign(layout.open_cells.keys())
	cells.sort()
	CaveGenerator._shuffle(cells, _rng)
	var last_totem: Array[Vector2i] = []
	var n: int = 0
	for cell: Vector2i in cells:
		if _taken.has(cell):
			continue
		var near: int = 99
		for den: Vector2i in dens:
			near = mini(near, CaveGenerator._manhattan(cell, den))
		for step: Vector2i in CaveGenerator.DIRS:
			if layout.open_cells.has(cell + step):
				continue
			var out := Vector3(step.x, 0.0, step.y)
			var roll: float = _rng.randf()
			n += 1
			if roll < (0.6 if near <= 4 else 0.1):
				var size: float = _rng.randf_range(0.3, 0.46) * (1.0 if near <= 4 else 0.75)
				var turn := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
				var bones: Node3D = CaveFloorBuilder._instance(SHAW + "BonePile.gltf")
				# The model's origin is in one corner.
				bones.transform = Transform3D(turn, _at(cell) + out * 0.62 + turn * Vector3(-1.28, 0.0, -1.51))
				bones.name = "Bones%d" % n
				props.add_child(bones)
			elif roll < 0.72 and near <= 6 and not CaveGenerator._near_any(cell, last_totem, 2):
				var totem: Node3D = CaveFloorBuilder._instance(SHAW + "bone_charm_totem.glb")
				totem.transform = Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z)).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.05)), _at(cell) + out * 0.7)
				totem.name = "Totem%d" % n
				props.add_child(totem)
				last_totem.append(cell)
			elif roll > 0.95:
				var shrooms: Node3D = CaveFloorBuilder._instance(SHAW + "glowing_mushrooms.glb")
				shrooms.transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.35, 0.6)), _at(cell) + out * 0.65)
				shrooms.name = "Mushrooms%d" % n
				props.add_child(shrooms)
			break


static func _add_haunts(root: Node3D, layout: CaveGenerator.CaveLayout, solid: Dictionary[Vector2i, bool], from_start: Dictionary[Vector2i, int], count: int) -> void:
	if count <= 0:
		return
	var ghosts := Node3D.new()
	ghosts.name = "Ghosts"
	root.add_child(ghosts)
	var made: Array[Vector2i] = []
	for i: int in count:
		var spot: Vector2i = _spot(layout, solid, func(c: Vector2i) -> float:
			var apart: int = 30
			for other: Vector2i in made:
				apart = mini(apart, CaveGenerator._manhattan(c, other))
			return -1000.0 if int(from_start.get(c, 0)) < 11 else float(apart), false)
		made.append(spot)
		CaveFloorBuilder._add_ghost(ghosts, "Ghost%d" % (i + 1), spot, {"level": 2, "haunt_radius": 7})


## Pale light falls in through the mouth.
static func _add_daylight(mouth: Node3D, light: OmniLight3D) -> void:
	light.position = mouth.transform * Vector3(0.0, 1.6, 1.9)
	light.light_color = Color(0.7, 0.85, 1.0)
	light.light_energy = 2.4


static func _swap_door(root: Node3D, layout: CaveGenerator.CaveLayout, cfg: Dictionary) -> void:
	root.get_node("Exit").free()
	var door: Node3D = CaveFloorBuilder._instance(KEY_DOOR)
	door.name = "Exit"
	door.transform = CaveFloorBuilder._cell_transform(layout.exit_cell, layout.exit_angle)
	door.set("object_id", "stone_trail_twin_key_door")
	door.set("target_dungeon_scene", str(cfg["next_scene"]))
	door.set("arrival_point_name", str(cfg["next_arrival"]))
	door.set("prompt_text", str(cfg["exit_prompt"]))
	root.add_child(door)


## Best-scoring free cell. A blocking prop may never cut off another part of the cave.
static func _spot(layout: CaveGenerator.CaveLayout, solid: Dictionary[Vector2i, bool], score: Callable, blocks: bool = true) -> Vector2i:
	var ranked: Array[Vector2i] = []
	var points: Dictionary[Vector2i, float] = {}
	var whole: int = CaveGenerator.bfs(layout.open_cells, layout.spawn_cell, solid).size()
	for cell: Vector2i in layout.open_cells:
		if not _taken.has(cell) and not solid.has(cell):
			points[cell] = float(score.call(cell)) + CaveGenerator._manhattan(cell, Vector2i.ZERO) * 0.0001
			ranked.append(cell)
	ranked.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return points[a] > points[b])
	for cell: Vector2i in ranked:
		if blocks:
			solid[cell] = true
			if CaveGenerator.bfs(layout.open_cells, layout.spawn_cell, solid).size() < whole - 1:
				solid.erase(cell)
				continue
		_taken[cell] = true
		if blocks:
			_keep_reachable(cell)
		return cell
	push_error("StoneTrailCaveBuilder: no free cell left.")
	return layout.spawn_cell


## Nothing solid may stand right beside a thing the party has to walk up to.
static func _keep_reachable(cell: Vector2i) -> void:
	for step: Vector2i in CaveGenerator.DIRS:
		_taken[cell + step] = true


static func _at(cell: Vector2i) -> Vector3:
	return CaveFloorBuilder._cell_center(cell, 0.0)


static func _cell_of(node: Node3D) -> Vector2i:
	return Vector2i(floori(node.position.x / 2.0), floori(node.position.z / 2.0))


# --- Shared props ------------------------------------------------------------------------------

## Statue, key half and sealed door. Called by StoneTrailBuilder, which also uses the slab outside.
static func save_props() -> bool:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.1, 0.3, 0.34)
	glow.emission_enabled = true
	glow.emission = Color(0.25, 0.95, 1.0)
	glow.emission_energy_multiplier = 1.4
	ResourceSaver.save(glow, GLOW_PATH)
	var slab: PackedVector3Array = PackedVector3Array()
	_prism(slab, PackedVector2Array([Vector2(-1.05, 0), Vector2(1.05, 0), Vector2(1.05, 2.1), Vector2(0.72, 2.62), Vector2(-0.72, 2.62), Vector2(-1.05, 2.1)]), -0.16, 0.16)
	_prism(slab, _half_ring(0.62, 0.0, 0.0, TAU, Vector2(0, 1.35)), 0.14, 0.24)
	ResourceSaver.save(_faceted(slab), SLAB_PATH)
	var half: PackedVector3Array = PackedVector3Array()
	_prism(half, _half_ring(0.4, 0.13, -PI * 0.5, PI * 0.5, Vector2.ZERO), -0.06, 0.06)
	for tooth: int in 3:
		var angle: float = -0.9 + tooth * 0.9
		var at := Vector2(cos(angle), sin(angle))
		var side := Vector2(-at.y, at.x) * 0.06
		_prism(half, PackedVector2Array([at * 0.37 - side, at * 0.52 - side, at * 0.52 + side, at * 0.37 + side]), -0.05, 0.05)
	ResourceSaver.save(_faceted(half), HALF_PATH)
	return _save_statue() and _save_key_half() and _save_door()


## A crouched figure of stacked rock holding a tablet.
static func _save_statue() -> bool:
	var root := OldScriptStatue.new()
	root.name = "OldScriptStatue"
	root.object_id = "old_script_statue"
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var tris: PackedVector3Array = PackedVector3Array()
	for part: Array in [
			[Vector3(0, 0.14, -0.05), Vector3(0.82, 0.16, 0.74)], [Vector3(0, 0.62, -0.25), Vector3(0.5, 0.42, 0.36)], [Vector3(0, 1.22, -0.28), Vector3(0.58, 0.42, 0.36)],
			[Vector3(-0.62, 1.42, -0.2), Vector3(0.25, 0.26, 0.28)], [Vector3(0.62, 1.42, -0.2), Vector3(0.25, 0.26, 0.28)],
			[Vector3(-0.66, 0.95, 0.02), Vector3(0.15, 0.36, 0.17)], [Vector3(0.66, 0.95, 0.02), Vector3(0.15, 0.36, 0.17)],
			[Vector3(-0.56, 0.7, 0.3), Vector3(0.14, 0.14, 0.26)], [Vector3(0.56, 0.7, 0.3), Vector3(0.14, 0.14, 0.26)],
			[Vector3(-0.38, 0.38, 0.22), Vector3(0.2, 0.2, 0.34)], [Vector3(0.38, 0.38, 0.22), Vector3(0.2, 0.2, 0.34)],
			[Vector3(0, 1.85, -0.08), Vector3(0.28, 0.33, 0.29)], [Vector3(0, 1.98, 0.14), Vector3(0.31, 0.09, 0.17)],
			[Vector3(-0.27, 2.14, -0.1), Vector3(0.1, 0.26, 0.1)], [Vector3(0.27, 2.14, -0.1), Vector3(0.1, 0.26, 0.1)]]:
		StoneTrailBuilder._boulder(tris, part[0] as Vector3, part[1] as Vector3, rng)
	_prism(tris, PackedVector2Array([Vector2(-0.46, 0.42), Vector2(0.46, 0.42), Vector2(0.48, 1.3), Vector2(0.2, 1.42), Vector2(-0.46, 1.36)]), 0.34, 0.48)
	root.add_child(_mesh("Figure", _faceted(tris), load(MATERIALS + "M_CaveStone.tres") as Material))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.78, 0.82)
	var script := ShaderMaterial.new()
	script.shader = load("res://Shaders/environment/OldScript.gdshader") as Shader
	quad.material = script
	var runes: MeshInstance3D = _mesh("Runes", quad, null)
	runes.position = Vector3(0, 0.87, 0.5)
	root.add_child(runes)
	for side: float in [-1.0, 1.0]:
		var eye := SphereMesh.new()
		eye.radius = 0.035
		eye.height = 0.07
		eye.radial_segments = 6
		eye.rings = 3
		var node: MeshInstance3D = _mesh("EyeLeft" if side < 0.0 else "EyeRight", eye, load(GLOW_PATH) as Material)
		node.position = Vector3(0.11 * side, 1.86, 0.2)
		root.add_child(node)
	root.add_child(CaveFloorBuilder._omni("Light", Vector3(0, 1.0, 1.2), Color(0.3, 0.9, 1.0), 1.5, 4.5))
	return StoneTrailBuilder._save(root, STATUE, 0)


static func _save_key_half() -> bool:
	var root := StoneKeyHalf.new()
	root.name = "StoneKeyHalf"
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var tris: PackedVector3Array = PackedVector3Array()
	for i: int in 7:
		var angle: float = TAU * i / 7.0
		StoneTrailBuilder._boulder(tris, Vector3(cos(angle) * 0.48, 0.16, sin(angle) * 0.48), Vector3(0.24, rng.randf_range(0.18, 0.34), 0.22), rng)
	StoneTrailBuilder._boulder(tris, Vector3(0, 0.2, 0), Vector3(0.36, 0.24, 0.36), rng)
	root.add_child(_mesh("Cairn", _faceted(tris), load(MATERIALS + "M_CaveStone.tres") as Material))
	var model: MeshInstance3D = _mesh("Model", load(HALF_PATH) as Mesh, load(GLOW_PATH) as Material)
	model.position = Vector3(0, 1.05, 0)
	root.add_child(model)
	root.add_child(CaveFloorBuilder._omni("Light", Vector3(0, 1.2, 0), Color(0.3, 0.95, 1.0), 1.6, 5.0))
	return StoneTrailBuilder._save(root, KEY_HALF, 0)


## The way out: stairs up behind a slab with a round socket. Faces +Z.
static func _save_door() -> bool:
	var root := TwinKeyDoor.new()
	root.name = "TwinKeyDoor"
	root.snap_to_floor_center = false
	var stairs: Node3D = CaveFloorBuilder._instance("res://resources/DungeonParts/stairs.glb")
	stairs.name = "StairsModel"
	stairs.scale = Vector3.ONE * 2.0
	root.add_child(stairs)
	var stone: Material = load(MATERIALS + "M_CaveStone.tres") as Material
	var rng := RandomNumberGenerator.new()
	rng.seed = 15
	var tris: PackedVector3Array = PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		for i: int in 3:
			StoneTrailBuilder._boulder(tris, Vector3(side * 1.12, 0.45 + i * 0.85, 0.95), Vector3(0.24, 0.5, 0.34), rng)
	for i: int in 4:
		StoneTrailBuilder._boulder(tris, Vector3(-0.9 + i * 0.6, 2.95, 0.95), Vector3(0.42, 0.42, 0.42), rng)
		StoneTrailBuilder._boulder(tris, Vector3(-0.9 + i * 0.6, 3.75, 0.8), Vector3(0.5, 0.62, 0.4), rng)
	root.add_child(_mesh("Frame", _faceted(tris), stone))
	var slab: MeshInstance3D = _mesh("Slab", load(SLAB_PATH) as Mesh, stone)
	slab.position = Vector3(0, 0, 0.95)
	root.add_child(slab)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.03, 0.04)
	for side: float in [-1.0, 1.0]:
		var socket: MeshInstance3D = _mesh("SocketLower" if side < 0.0 else "SocketUpper", load(HALF_PATH) as Mesh, load(GLOW_PATH) as Material)
		socket.position = Vector3(0.03 * side, 1.35, 0.24)
		socket.rotation.z = 0.0 if side > 0.0 else PI
		socket.visible = false
		slab.add_child(socket)
		# The empty hollow the half fits into.
		var hollow: MeshInstance3D = _mesh("HollowLower" if side < 0.0 else "HollowUpper", load(HALF_PATH) as Mesh, dark)
		hollow.transform = socket.transform.scaled_local(Vector3(1.12, 1.12, 1.0))
		hollow.position.z = 0.2
		slab.add_child(hollow)
	root.add_child(CaveFloorBuilder._omni("Light", Vector3(0, 2.3, 2.1), Color(0.75, 0.88, 1.0), 1.6, 5.5))
	return StoneTrailBuilder._save(root, KEY_DOOR, 0)


## Flat-shaded mesh for plain materials (MountainRock.gdshader works its facets out by itself).
static func _faceted(tris: PackedVector3Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for point: Vector3 in tris:
		tool.add_vertex(point)
	tool.generate_normals()
	return tool.commit()


static func _mesh(mesh_name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = mesh_name
	node.mesh = mesh
	node.material_override = material
	return node


## Outline of a ring piece (or a full disc when `inner` is 0) around `center`.
static func _half_ring(outer: float, inner: float, from: float, to: float, center: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var steps: int = 14
	for i: int in steps + (0 if inner <= 0.0 else 1):
		out.append(center + Vector2.from_angle(lerpf(from, to, float(i) / steps)) * outer)
	if inner > 0.0:
		for i: int in range(steps, -1, -1):
			out.append(center + Vector2.from_angle(lerpf(from, to, float(i) / steps)) * inner)
	return out


## Extrudes a counter-clockwise outline along Z.
static func _prism(tris: PackedVector3Array, outline: PackedVector2Array, back: float, front: float) -> void:
	var faces: PackedInt32Array = Geometry2D.triangulate_polygon(outline)
	for i: int in range(0, faces.size(), 3):
		var a: Vector2 = outline[faces[i]]
		var b: Vector2 = outline[faces[i + 1]]
		var c: Vector2 = outline[faces[i + 2]]
		if (b - a).cross(c - a) > 0.0:
			var swap: Vector2 = b
			b = c
			c = swap
		tris.append_array([Vector3(a.x, a.y, front), Vector3(b.x, b.y, front), Vector3(c.x, c.y, front), Vector3(a.x, a.y, back), Vector3(c.x, c.y, back), Vector3(b.x, b.y, back)])
	for i: int in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		tris.append_array([Vector3(a.x, a.y, back), Vector3(a.x, a.y, front), Vector3(b.x, b.y, front), Vector3(a.x, a.y, back), Vector3(b.x, b.y, front), Vector3(b.x, b.y, back)])
