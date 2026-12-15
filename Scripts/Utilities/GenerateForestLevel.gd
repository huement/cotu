# res://Scripts/Utilities/GenerateForestLevel.gd
@tool
extends EditorScript

## Builds a new outdoor forest map that can start from any mix of the three shipped forests:
##   VERO  = VeroWood          (bright cloudy sky, KNature tiles, low 1.0 eye height, no bridges)
##   FERO  = FeroShaw          (muted ambient + daytime haze, KNature tiles, bridges, night minotaurs)
##   MARSH = BrokenBoneMarsh   (overcast sky, BlackMarsh tiles, big marsh walls, tree rushers,
##                              night beasts, frequent storms)
##
## How to use: open this script in the Script Editor, edit the CONFIG block in _run(), then
## File -> Run. Pick a "base" forest, then override any single feature with another forest's key.
##
## What it matches in the current levels (Dec 2026):
## - Fog: a MapFogProfile node + PixelFogConfig resource drives the pixel depth / ground-mist
##   shader. Vero, Fero and Marsh all ship with fog_broken_bone_marsh.tres; set fog_config
##   to another resource, or "" for none. Legacy GroundMist particles are on for a Vero base only.
## - Eye height: stored as `eye_height` metadata on the level ROOT node (player.gd reads the
##   active map root). Bridge tiles add player.bridge_eye_lift on top automatically.
## - Rain: MapFogProfile.rain_amount caps how hard storms rain on this map (0 = never rains).
##
## For the starter clearing use Scripts/Utilities/generate_green_grove.gd instead.

const VERO: String = "vero_wood"
const FERO: String = "fero_shaw"
const MARSH: String = "broken_bone_marsh"
const NONE: String = ""

func _run() -> void:
	# --- CONFIGURATION (edit, then File -> Run) ---------------------------------------------
	# Prefer Scripts/Utilities/generate_green_grove.gd for the starter clearing
	# (painted floor, 3-sided tree wall, stone gate, return-visit slime drones).

	var config: Dictionary = {
		"scene_name": "NewForest",            # Saved to res://Scenes/<scene_name>.tscn
		"level_title": "New\nForest",         # LevelTitle banner text ("" = no LevelTitle node)
		"overwrite_existing": false,          # Safety: refuse to replace an existing scene
		# Every feature below that you leave out (or comment out) comes from this forest.
		"base": FERO,

		# Feature picks: VERO, FERO or MARSH.
		# "sky": MARSH,                       # cloudy (Vero/Fero) or overcast (Marsh) pixel sky
		# "lighting": FERO,                   # ambient colours, day ambient energy, daytime haze
		# "ground": MARSH,                    # floor tiles, pixel ground preset, grass density
		# "walls": MARSH,                     # WallMap/2/3 scales + tree chunk scenes
		# "timbers": MARSH,                   # BigTimber (Vero/Fero) or MarshTimber (Marsh)
		# "night_enemies": MARSH,             # NONE, FERO (minotaurs) or MARSH (beasts)

		# Toggles / values (leave out to inherit from base).
		# "bridges": true,                    # Adds the "Bridges" GridMap layer (Fero / Marsh)
		# "tree_ambush": true,                # Marsh tree rushers (needs MarshTimber timbers)
		# "day_minotaurs": 1,                 # Roaming daytime minotaurs placed near spawn (Fero)
		# "eye_height": 1.6,                  # Camera height on this map (Vero 1.0, Fero/Marsh 1.6)
		# "rain_amount": 0.5,                 # 0 = no rain, 1 = full downpour, -1 = global weather
		# "frequent_storms": true,            # Marsh-style storms every 25-60 s
		# "fog_config": "",                    # Replaces the base profile. "" turns fog off.
		# "ground_mist_particles": false,     # Legacy GroundMist particles (on for a Vero base)
		# "chests": true,
		# "spawn_cell": Vector2i(0, 0),       # Grid cell the SpawnPoint stands on
		# "starter_floor_radius": 4,          # Paint a (2r+1)^2 grass patch around spawn (0 = none)
	}
	# -----------------------------------------------------------------------------------------

	var resolved: Dictionary = _resolve_config(config)
	if resolved.is_empty():
		return
	_create_forest_level(resolved)


# =============================================================================================
# Feature presets, lifted from the shipped scenes. Add a new forest by adding a key everywhere.
# =============================================================================================

const SKY_PRESETS: Dictionary = {
	VERO: "res://resources/Environment/pixel_sky_cloudy.tres",
	FERO: "res://resources/Environment/pixel_sky_cloudy.tres",
	MARSH: "res://resources/Environment/pixel_sky_overcast.tres",
}

## env_* = WorldEnvironment; day_* = DayNightCycle exports.
const LIGHTING_PRESETS: Dictionary = {
	VERO: {
		"env_ambient": Color(0.62, 1.0, 0.85, 1.0),
		"day_ambient": Color(0.62, 1.0, 0.85, 1.0),
		"day_ambient_energy": 1.0,
		"day_background_energy": 1.0,
		"day_fog_density": 0.0,
		"env_fog_light_color": null,
		"env_fog_sky_affect": -1.0,
	},
	FERO: {
		"env_ambient": Color(0.56, 0.62, 0.58, 1.0),
		"day_ambient": Color(0.56, 0.62, 0.58, 1.0),
		"day_ambient_energy": 0.55,
		"day_background_energy": 1.0,
		"day_fog_density": 0.018,
		"env_fog_light_color": Color(0.3, 0.34, 0.29, 1.0),
		"env_fog_sky_affect": 0.3,
	},
	MARSH: {
		"env_ambient": Color(0.62, 1.0, 0.85, 1.0),
		"day_ambient": Color(0.55, 0.66, 0.62, 1.0),
		"day_ambient_energy": 0.78,
		"day_background_energy": 1.05,
		"day_fog_density": 0.0,
		"env_fog_light_color": null,
		"env_fog_sky_affect": -1.0,
	},
}

const GROUND_PRESETS: Dictionary = {
	VERO: {
		"mesh_library": "res://resources/mesh_library/knature_mesh_library.tres",
		"octant_size": 0,
		"grass_tufts_per_tile": 7,
		"grass_kind_weights": [],
		"pixel_ground_grass": "",
	},
	FERO: {
		"mesh_library": "res://resources/mesh_library/knature_mesh_library.tres",
		"octant_size": 0,
		"grass_tufts_per_tile": 7,
		"grass_kind_weights": [],
		"pixel_ground_grass": "",
	},
	MARSH: {
		"mesh_library": "res://resources/mesh_library/blackmarsh_mesh_library.tres",
		"octant_size": 24,
		"grass_tufts_per_tile": 3,
		"grass_kind_weights": [2.0, 2.0, 2.2, 0.1, 0.15, 0.5, 2.2, 0.6],
		"pixel_ground_grass": "res://Shaders/environment/presets/PG_KGrassWorn.tres",
	},
}

const WALL_LIBRARY: String = "res://resources/mesh_library/forestwall_mesh_library.tres"
const FOREST_CHUNK: String = "res://Scenes/Environment/forest_wall_chunk.tscn"
const FOREST_CHUNK_THICK: String = "res://Scenes/Environment/forest_wall_chunk_thick.tscn"
const MARSH_CHUNK_MIXED: String = "res://Scenes/Environment/marsh_wall_mixed_chunk.tscn"
const MARSH_CHUNK_THICK: String = "res://Scenes/Environment/marsh_wall_chunk_thick.tscn"

## One entry per wall GridMap: cell_scale, node scale (transform), tree chunk scene.
const WALL_PRESETS: Dictionary = {
	VERO: {
		"octant_size": 0,
		"maps": [
			{"name": "WallMap", "cell_scale": 2.0, "scale": 1.0, "chunk": ""},
			{"name": "WallMap2", "cell_scale": 2.0, "scale": 1.0, "chunk": FOREST_CHUNK},
			{"name": "WallMap3", "cell_scale": 2.0, "scale": 1.0, "chunk": FOREST_CHUNK_THICK},
		],
	},
	FERO: {
		"octant_size": 0,
		"maps": [
			{"name": "WallMap", "cell_scale": 2.0, "scale": 1.0, "chunk": ""},
			{"name": "WallMap2", "cell_scale": 1.0, "scale": 1.0, "chunk": FOREST_CHUNK},
			{"name": "WallMap3", "cell_scale": 1.0, "scale": 1.0, "chunk": FOREST_CHUNK_THICK},
		],
	},
	MARSH: {
		"octant_size": 16,
		"maps": [
			{"name": "WallMap", "cell_scale": 2.6, "scale": 1.0, "chunk": MARSH_CHUNK_MIXED},
			{"name": "WallMap2", "cell_scale": 2.0, "scale": 1.5, "chunk": MARSH_CHUNK_THICK},
			{"name": "WallMap3", "cell_scale": 1.6, "scale": 2.0, "chunk": MARSH_CHUNK_THICK},
		],
	},
}

const TIMBER_PRESETS: Dictionary = {
	VERO: "res://Scenes/Objects/BigTimber.tscn",
	FERO: "res://Scenes/Objects/BigTimber.tscn",
	MARSH: "res://Scenes/Objects/MarshTimber.tscn",
}

const NIGHT_ENEMY_PRESETS: Dictionary = {
	FERO: {
		"scene": "res://Scenes/Enemies/MinotaurWorldEnemy.tscn",
		"settings": {},
		"root_meta": {"minotaur_base_level": 1},
	},
	MARSH: {
		"scene": "res://Scenes/Enemies/BeastWorldEnemy.tscn",
		"settings": {
			"density_tile_ratio": 1500,
			"max_enemies": 7,
			"min_enemy_spacing": 14.0,
			"player_safe_radius": 16.0,
		},
		"root_meta": {},
	},
}

## The one outdoor PixelFogConfig. VeroWood, FeroShaw and BrokenBoneMarsh all use it.
const OUTDOOR_FOG: String = "res://resources/Environment/fog_broken_bone_marsh.tres"

## Values every forest gets when "base" is set to it.
const BASE_DEFAULTS: Dictionary = {
	VERO: {
		"bridges": false, "night_enemies": NONE, "tree_ambush": false, "day_minotaurs": 0,
		"eye_height": 1.0, "rain_amount": -1.0, "frequent_storms": false,
		"fog_config": OUTDOOR_FOG, "ground_mist_particles": true,
	},
	FERO: {
		"bridges": true, "night_enemies": FERO, "tree_ambush": false, "day_minotaurs": 1,
		"eye_height": 1.6, "rain_amount": -1.0, "frequent_storms": false,
		"fog_config": OUTDOOR_FOG, "ground_mist_particles": false,
	},
	MARSH: {
		"bridges": true, "night_enemies": MARSH, "tree_ambush": true, "day_minotaurs": 0,
		"eye_height": 1.6, "rain_amount": -1.0, "frequent_storms": true,
		"fog_config": OUTDOOR_FOG, "ground_mist_particles": false,
	},
}

const COMMON_DEFAULTS: Dictionary = {
	"level_title": "",
	"overwrite_existing": false,
	"chests": true,
	"spawn_cell": Vector2i(0, 0),
	"starter_floor_radius": 4,
}

const FEATURE_KEYS: Array[String] = ["sky", "lighting", "ground", "walls", "timbers"]
const FLOOR_GRASS_ID: int = 1
const GRASS_FLOOR_IDS: Array[int] = [1, 46]


func _resolve_config(config: Dictionary) -> Dictionary:
	var base: String = String(config.get("base", FERO))
	if not BASE_DEFAULTS.has(base):
		push_error("ForestLevelGenerator: unknown base '%s' (use VERO, FERO or MARSH)." % base)
		return {}

	var out: Dictionary = COMMON_DEFAULTS.duplicate()
	out.merge(BASE_DEFAULTS[base], true)
	for key: String in FEATURE_KEYS:
		out[key] = base
	out.merge(config, true)

	for key: String in FEATURE_KEYS:
		if not SKY_PRESETS.has(String(out[key])):
			push_error("ForestLevelGenerator: '%s' must be VERO, FERO or MARSH (got '%s')." % [key, out[key]])
			return {}
	var night: String = String(out["night_enemies"])
	if night != NONE and not NIGHT_ENEMY_PRESETS.has(night):
		push_error("ForestLevelGenerator: night_enemies must be NONE, FERO or MARSH (got '%s')." % night)
		return {}
	if bool(out["tree_ambush"]) and String(out["timbers"]) != MARSH:
		push_warning("ForestLevelGenerator: tree_ambush only works with MarshTimber timbers; switching timbers to MARSH.")
		out["timbers"] = MARSH

	var clean_name: String = String(out.get("scene_name", "")).strip_edges()
	if clean_name.is_empty():
		push_error("ForestLevelGenerator: Please enter a valid 'scene_name'.")
		return {}
	out["scene_name"] = clean_name
	out["save_path"] = "res://Scenes/".path_join(clean_name + ".tscn")
	if ResourceLoader.exists(out["save_path"]) and not bool(out["overwrite_existing"]):
		push_error("ForestLevelGenerator: %s already exists. Pick a new scene_name or set overwrite_existing = true." % out["save_path"])
		return {}
	return out


func _create_forest_level(cfg: Dictionary) -> void:
	var root := Node3D.new()
	root.name = cfg["scene_name"]
	# Player reads eye height from the active map root (Scripts/player.gd _resolve_eye_height).
	root.set_meta("eye_height", float(cfg["eye_height"]))

	var world_env: WorldEnvironment = _add_environment(root, cfg)
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.transform = Transform3D(Basis.from_euler(Vector3(-0.8, -0.5, 0)), Vector3.ZERO)
	root.add_child(sun)

	# --- Tile layers -------------------------------------------------------------------------
	var ground: Dictionary = GROUND_PRESETS[cfg["ground"]]
	var floor_lib: MeshLibrary = _load_or_null(ground["mesh_library"]) as MeshLibrary
	var spawn_point := Marker3D.new()
	spawn_point.name = "SpawnPoint"
	spawn_point.unique_name_in_owner = true
	root.add_child(spawn_point)

	var floor_map := GridMap.new()
	floor_map.name = "FloorMap"
	floor_map.unique_name_in_owner = true
	floor_map.mesh_library = floor_lib
	floor_map.cell_scale = 2.0
	floor_map.cell_center_y = false
	if int(ground["octant_size"]) > 0:
		floor_map.cell_octant_size = int(ground["octant_size"])
	root.add_child(floor_map)

	if bool(cfg["bridges"]):
		# MapManager picks this up by name; player raises the camera on bridge tiles.
		var bridges := GridMap.new()
		bridges.name = "Bridges"
		bridges.unique_name_in_owner = true
		bridges.mesh_library = floor_lib
		bridges.cell_scale = 2.0
		bridges.cell_center_y = false
		root.add_child(bridges)

	var wall_maps: Array[GridMap] = _add_wall_maps(root, WALL_PRESETS[cfg["walls"]])

	# --- Spawn + starter floor ---------------------------------------------------------------
	var spawn_cell: Vector2i = cfg["spawn_cell"]
	spawn_point.position = _cell_to_world(floor_map, spawn_cell)
	var radius: int = int(cfg["starter_floor_radius"])
	if radius > 0:
		for x: int in range(spawn_cell.x - radius, spawn_cell.x + radius + 1):
			for z: int in range(spawn_cell.y - radius, spawn_cell.y + radius + 1):
				floor_map.set_cell_item(Vector3i(x, 0, z), FLOOR_GRASS_ID)

	# --- Object containers -------------------------------------------------------------------
	var wood_paths := Node3D.new()
	wood_paths.name = "WoodPaths"
	root.add_child(wood_paths)

	var timbers := Node3D.new()
	timbers.name = "BigTimbers"
	timbers.unique_name_in_owner = true
	# Paint timbers in here with the "timbers" preset scene (BigTimber or MarshTimber).
	if bool(cfg["tree_ambush"]):
		# Spawner caches children named MarshTimber* at runtime; paint MarshTimbers in here.
		_try_set_script(timbers, "res://Scripts/Enemies/MarshTreeAmbushSpawner.gd")
	root.add_child(timbers)

	var shrooms := Node3D.new()
	shrooms.name = "Shrooms"
	root.add_child(shrooms)

	var initializer := Node3D.new()
	initializer.name = "WorldSceneInitializer"
	if ResourceLoader.exists("res://Scripts/WorldSceneInitializerModule.gd"):
		initializer.set_script(load("res://Scripts/WorldSceneInitializerModule.gd"))
		initializer.set("create_floor", true)
		initializer.set("create_ceiling", false)
		initializer.set("setup_dark_retro_environment", true)
		initializer.set("attach_torch_to_player", false)
		initializer.set("particle_color", Color(0.94, 1.01, 0.77, 0.4))
	root.add_child(initializer)

	if bool(cfg["ground_mist_particles"]):
		root.add_child(_make_legacy_ground_mist(spawn_point.position))

	_add_day_night(root, cfg, sun, world_env)
	_add_ground_dressing(root, cfg, floor_map)

	if bool(cfg["chests"]):
		var treasure := Node3D.new()
		treasure.name = "Treasure"
		root.add_child(treasure)
		var chest_scene: PackedScene = _load_or_null("res://Scenes/Objects/chest.tscn") as PackedScene
		if chest_scene != null:
			var chest: Node3D = chest_scene.instantiate()
			chest.name = "Chest"
			var chest_cell := spawn_cell + Vector2i(0, -maxi(1, radius - 1))
			chest.position = _cell_to_world(floor_map, chest_cell) + Vector3(0.0, -0.24, 0.0)
			treasure.add_child(chest)

	_add_enemies(root, cfg, floor_map, wall_maps, spawn_point)

	if not String(cfg["level_title"]).is_empty():
		var title_scene: PackedScene = _load_or_null("res://Scenes/UI/LevelTitleTrigger.tscn") as PackedScene
		if title_scene != null:
			var title: Node = title_scene.instantiate()
			title.name = "LevelTitle"
			title.set("level_title", cfg["level_title"])
			root.add_child(title)

	_add_fog_profile(root, cfg)

	_set_owner_recursive(root, root)

	var packed_scene := PackedScene.new()
	if packed_scene.pack(root) == OK:
		if ResourceSaver.save(packed_scene, cfg["save_path"]) == OK:
			print("✅ Forest level created at %s (base %s, sky %s, lighting %s, ground %s, walls %s, timbers %s, night %s, eye %.2f, rain %s)" % [
				cfg["save_path"], cfg["base"], cfg["sky"], cfg["lighting"], cfg["ground"], cfg["walls"],
				cfg["timbers"], cfg["night_enemies"] if cfg["night_enemies"] != NONE else "none",
				float(cfg["eye_height"]),
				"global" if float(cfg["rain_amount"]) < 0.0 else str(cfg["rain_amount"])])
		else:
			push_error("Failed to save scene file at: " + String(cfg["save_path"]))
	else:
		push_error("Failed to pack scene root node.")

	root.free()


func _add_environment(root: Node3D, cfg: Dictionary) -> WorldEnvironment:
	var light: Dictionary = LIGHTING_PRESETS[cfg["lighting"]]
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	# Pixel-art sky (clouds, storms + night stars live in the shader; DayNightCycle / WeatherController drive it).
	var sky_mat: Material = _load_or_null(SKY_PRESETS[cfg["sky"]]) as Material
	sky.sky_material = sky_mat if sky_mat != null else ProceduralSkyMaterial.new()
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = light["env_ambient"]
	if light["env_fog_light_color"] != null:
		env.fog_light_color = light["env_fog_light_color"]
		env.fog_density = 0.0 # DayNightCycle.day_fog_density drives the haze.
	if float(light["env_fog_sky_affect"]) >= 0.0:
		env.fog_sky_affect = float(light["env_fog_sky_affect"])
	world_env.environment = env
	root.add_child(world_env)
	return world_env


func _add_wall_maps(root: Node3D, preset: Dictionary) -> Array[GridMap]:
	var wall_lib: MeshLibrary = _load_or_null(WALL_LIBRARY) as MeshLibrary
	var replacer: Script = _load_or_null("res://Scripts/Environment/forest_grid_map_replacer.gd") as Script
	var maps: Array[GridMap] = []
	for entry: Dictionary in preset["maps"]:
		var gm := GridMap.new()
		gm.name = entry["name"]
		gm.unique_name_in_owner = gm.name == "WallMap"
		gm.mesh_library = wall_lib
		gm.cell_scale = float(entry["cell_scale"])
		if int(preset["octant_size"]) > 0:
			gm.cell_octant_size = int(preset["octant_size"])
		var s: float = float(entry["scale"])
		if not is_equal_approx(s, 1.0):
			gm.transform = Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3.ZERO)
		if replacer != null:
			gm.set_script(replacer)
			var chunk: PackedScene = _load_or_null(entry["chunk"]) as PackedScene
			if chunk != null:
				gm.set("forest_chunk_scene", chunk)
		root.add_child(gm)
		maps.append(gm)
	return maps


func _add_day_night(root: Node3D, cfg: Dictionary, sun: DirectionalLight3D, world_env: WorldEnvironment) -> void:
	var light: Dictionary = LIGHTING_PRESETS[cfg["lighting"]]
	var cycle := Node3D.new()
	cycle.name = "DayLightCycle"
	var has_script: bool = _try_set_script(cycle, "res://Scripts/Environment/day_night_cycle.gd")

	var moon_light := DirectionalLight3D.new()
	moon_light.name = "MoonLight"
	moon_light.light_color = Color(0.665, 0.798, 1.0, 1.0)
	cycle.add_child(moon_light)

	var moon_scene: PackedScene = _load_or_null("res://resources/OutdoorParts/moon.glb") as PackedScene
	var moon_mesh: Node3D = null
	if moon_scene != null:
		moon_mesh = moon_scene.instantiate()
		moon_mesh.name = "moon"
		moon_mesh.position = Vector3(0, 0, -200)
		moon_mesh.rotation_degrees = Vector3(0, 180, 0)
		moon_light.add_child(moon_mesh)
	root.add_child(cycle)

	if has_script:
		cycle.set("sun_light", sun)
		cycle.set("moon_light", moon_light)
		cycle.set("world_environment", world_env)
		if moon_mesh != null:
			cycle.set("moon_mesh_node", moon_mesh)
		cycle.set("moon_rotation_degrees", Vector3(0, 180, 0))
		cycle.set("day_ambient", light["day_ambient"])
		cycle.set("day_ambient_energy", float(light["day_ambient_energy"]))
		cycle.set("day_background_energy", float(light["day_background_energy"]))
		cycle.set("day_fog_density", float(light["day_fog_density"]))


func _add_ground_dressing(root: Node3D, cfg: Dictionary, floor_map: GridMap) -> void:
	var ground: Dictionary = GROUND_PRESETS[cfg["ground"]]

	var grass := Node3D.new()
	grass.name = "GrassScatter"
	if _try_set_script(grass, "res://Scripts/Environment/grass_scatter.gd"):
		grass.set("floor_map", floor_map)
		grass.set("valid_floor_item_ids", GRASS_FLOOR_IDS.duplicate())
		grass.set("tufts_per_tile", int(ground["grass_tufts_per_tile"]))
		var weights: Array = ground["grass_kind_weights"]
		if not weights.is_empty():
			grass.set("kind_weights", PackedFloat32Array(weights))
	root.add_child(grass)

	var applier_scene: PackedScene = _load_or_null("res://Shaders/environment/PixelGroundApplier.tscn") as PackedScene
	if applier_scene != null:
		var applier: Node = applier_scene.instantiate()
		applier.name = "PixelGroundApplier"
		var grass_mat: Material = _load_or_null(ground["pixel_ground_grass"]) as Material
		if grass_mat != null:
			var overrides: Dictionary[String, Material] = {"grass": grass_mat}
			applier.set("surface_overrides", overrides)
		root.add_child(applier)


func _add_enemies(root: Node3D, cfg: Dictionary, floor_map: GridMap, wall_maps: Array[GridMap], spawn_point: Marker3D) -> void:
	var day_minotaurs: int = int(cfg["day_minotaurs"])
	if day_minotaurs > 0:
		var minotaur_scene: PackedScene = _load_or_null("res://Scenes/Enemies/MinotaurWorldEnemy.tscn") as PackedScene
		if minotaur_scene != null:
			var enemies := Node3D.new()
			enemies.name = "Enemies"
			root.add_child(enemies)
			var spawn_cell: Vector2i = cfg["spawn_cell"]
			for i: int in day_minotaurs:
				var m: Node3D = minotaur_scene.instantiate()
				m.name = "MinotaurWorldEnemy" if i == 0 else "MinotaurWorldEnemy%d" % (i + 1)
				# Parked outside the starter patch; move them where they should roam.
				m.position = _cell_to_world(floor_map, spawn_cell + Vector2i(0, -(int(cfg["starter_floor_radius"]) + 4 + i * 3)))
				m.set("is_night_only", false)
				enemies.add_child(m)

	var night: String = String(cfg["night_enemies"])
	if night == NONE:
		return
	var preset: Dictionary = NIGHT_ENEMY_PRESETS[night]
	var root_meta: Dictionary = preset["root_meta"]
	for key: String in root_meta:
		root.set_meta(key, root_meta[key])

	var spawner := Node3D.new()
	spawner.name = "NightEnemySpawner"
	if _try_set_script(spawner, "res://Scripts/Environment/night_enemy_spawner.gd"):
		spawner.set("floor_map", floor_map)
		spawner.set("wall_maps", wall_maps)
		spawner.set("spawn_point", spawn_point)
		var enemy_scene: PackedScene = _load_or_null(preset["scene"]) as PackedScene
		if enemy_scene != null:
			spawner.set("enemy_scene", enemy_scene)
		var settings: Dictionary = preset["settings"]
		for key: String in settings:
			spawner.set(key, settings[key])
	root.add_child(spawner)


func _add_fog_profile(root: Node3D, cfg: Dictionary) -> void:
	var fog := Node.new()
	fog.name = "MapFogProfile"
	if not _try_set_script(fog, "res://Scripts/Environment/MapFogProfile.gd"):
		push_warning("ForestLevelGenerator: MapFogProfile.gd missing; no fog / storm settings added.")
		root.add_child(fog)
		return
	var fog_cfg: Resource = _load_or_null(String(cfg["fog_config"]))
	if fog_cfg != null:
		fog.set("fog_config", fog_cfg)
	else:
		push_warning("ForestLevelGenerator: fog_config '%s' not found; fog will be off." % cfg["fog_config"])
	fog.set("enable_frequent_storms", bool(cfg["frequent_storms"]))
	var rain: float = float(cfg["rain_amount"])
	if rain >= 0.0:
		fog.set("override_rain_amount", true)
		fog.set("rain_amount", clampf(rain, 0.0, 1.0))
	root.add_child(fog)


## Old CPU particle mist. The PixelFogConfig ground-mist shader replaced it on Fero / Marsh.
func _make_legacy_ground_mist(center: Vector3) -> CPUParticles3D:
	var mist := CPUParticles3D.new()
	mist.name = "GroundMist"
	mist.unique_name_in_owner = true
	mist.position = Vector3(center.x, 0.4, center.z)
	mist.amount = 60
	mist.lifetime = 8.0
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(35.0, 0.3, 35.0)
	mist.gravity = Vector3(0.0, -0.02, 0.0)
	mist.scale_amount_min = 0.8
	mist.scale_amount_max = 1.6
	mist.color = Color(0.7, 0.8, 0.75, 0.3)

	var quad := QuadMesh.new()
	quad.size = Vector2(6, 6)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.45, 0.55, 0.5, 0.18)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = mat
	mist.mesh = quad
	return mist


func _cell_to_world(grid: GridMap, cell: Vector2i) -> Vector3:
	var p: Vector3 = grid.map_to_local(Vector3i(cell.x, 0, cell.y))
	return Vector3(p.x, 0.0, p.z)


func _load_or_null(path: String) -> Resource:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path)


func _try_set_script(node: Node, path: String) -> bool:
	var script: Script = _load_or_null(path) as Script
	if script == null:
		return false
	node.set_script(script)
	return true


func _set_owner_recursive(node: Node, root_node: Node) -> void:
	for child in node.get_children():
		if child != root_node:
			child.owner = root_node
			# Only recurse into children if this node is NOT an instantiated sub-scene (.glb / .tscn)
			if child.scene_file_path.is_empty():
				_set_owner_recursive(child, root_node)
