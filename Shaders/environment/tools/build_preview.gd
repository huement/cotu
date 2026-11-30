extends SceneTree
## Builds the drop-in applier scene and the preview scene (both under Shaders/environment/).
##   godot --headless --path . -s res://Shaders/environment/tools/build_preview.gd

const APPLIER_SCRIPT: String = "res://Shaders/environment/pixel_ground_applier.gd"
const APPLIER_SCENE: String = "res://Shaders/environment/PixelGroundApplier.tscn"
const PREVIEW_SCENE: String = "res://Shaders/environment/preview/PixelGroundPreview.tscn"
const KNATURE_LIB: String = "res://resources/mesh_library/knature_mesh_library.tres"
const FOREST_LIB: String = "res://resources/mesh_library/forest_mesh_tiles.tres"
const WOOD_PATH_SCENE: String = "res://Scenes/Objects/WoodPath.tscn"
const PRESETS: String = "res://Shaders/environment/presets/"

# knature_mesh_library item ids
const K_PATH_BEND: int = 0
const K_GRASS: int = 1
const K_PATH_CORNER: int = 3
const K_PATH_END: int = 6
const K_PATH_STRAIGHT: int = 13
const K_PATH_TILE: int = 14


func _init() -> void:
	var ok: bool = _build_applier_scene() and _build_preview_scene()
	quit(0 if ok else 1)


func _material_map() -> Dictionary[String, Material]:
	var green: Material = load(PRESETS + "PG_GrassGreen.tres") as Material
	var mid: Material = load(PRESETS + "PG_GrassMid.tres") as Material
	var worn: Material = load(PRESETS + "PG_GrassWorn.tres") as Material
	var path: Material = load(PRESETS + "PG_Path.tres") as Material
	var path_dark: Material = load(PRESETS + "PG_PathDark.tres") as Material
	var map: Dictionary[String, Material] = {
		# knature_mesh_library.tres (GreenGrove, VeroWood, StoneTrail FloorMap) + path_wood*.glb
		"grass": load(PRESETS + "PG_KGrass.tres") as Material,
		"dirt": path,
		"dirtDark": path_dark,
		# forest_mesh_tiles.tres / ForestTileSet.tscn
		"res://Materials/M_GrassGreen.tres": green,
		"res://Materials/M_GrassMid.tres": mid,
		"res://Materials/M_GrassWorn.tres": worn,
	}
	return map


func _new_applier() -> Node:
	var applier := Node.new()
	applier.name = "PixelGroundApplier"
	applier.set_script(load(APPLIER_SCRIPT) as Script)
	applier.set("material_map", _material_map())
	return applier


func _build_applier_scene() -> bool:
	var applier: Node = _new_applier()
	var ok: bool = _save(applier, APPLIER_SCENE)
	applier.free()
	return ok


func _build_preview_scene() -> bool:
	var root := Node3D.new()
	root.name = "PixelGroundPreview"

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color8(120, 150, 190)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(190, 200, 220)
	env.ambient_light_energy = 0.55
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	_add(root, world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	_add(root, sun)

	var cam := Camera3D.new()
	cam.name = "OverviewCamera"
	cam.fov = 50.0
	cam.current = true
	_add(root, cam)
	cam.look_at_from_position(Vector3(0.0, 10.5, 12.5), Vector3(0.0, 0.0, 1.5), Vector3.UP)

	var fp_cam := Camera3D.new()
	fp_cam.name = "FirstPersonCamera"
	fp_cam.fov = 75.0
	_add(root, fp_cam)
	# Party eye height is 1 m; stand on the pixel side looking down the path.
	fp_cam.look_at_from_position(Vector3(3.0, 1.0, 7.0), Vector3(3.0, 0.6, 0.0), Vector3.UP)

	# Left half (x < 0) = original materials, right half (x >= 0) = pixel presets.
	var sides: Array[String] = ["Original", "Pixel"]
	for side: String in sides:
		var x0: int = -4 if side == "Original" else 0
		var knature := _grid(side + "FloorMap", KNATURE_LIB, 2.0)
		_add(root, knature)
		var forest := _grid(side + "ForestTiles", FOREST_LIB, 1.0)
		_add(root, forest)
		_paint(knature, forest, x0)
		var paths := Node3D.new()
		paths.name = side + "WoodPaths"
		_add(root, paths)
		var wood_scene: PackedScene = load(WOOD_PATH_SCENE) as PackedScene
		for i: int in 2:
			var wood: Node3D = wood_scene.instantiate() as Node3D
			wood.name = "WoodPath%d" % i
			# WoodPath pieces are 1 m kit meshes; scale 2 like the GridMap cell_scale, centred on a cell.
			wood.transform = Transform3D(Basis.from_scale(Vector3(2.0, 2.0, 2.0)), Vector3(float(2 * (x0 + 3) + 1), 0.0, float(2 * (i - 1) + 1)))
			wood.rotate_y(PI * 0.5)
			paths.add_child(wood)
			wood.owner = root

	_add(root, _cutout_decal())

	var applier: Node = _new_applier()
	_add(root, applier)
	var maps: Array[GridMap] = [root.get_node("PixelFloorMap") as GridMap, root.get_node("PixelForestTiles") as GridMap]
	var roots: Array[Node3D] = [root.get_node("PixelWoodPaths") as Node3D]
	applier.set("grid_maps", maps)
	applier.set("mesh_roots", roots)

	var label := Label3D.new()
	label.name = "Caption"
	label.text = "original  |  pixel_ground"
	label.pixel_size = 0.01
	label.font_size = 64
	label.outline_size = 12
	label.rotation_degrees = Vector3(-60.0, 0.0, 0.0)
	label.position = Vector3(0.0, 0.1, -5.0)
	_add(root, label)

	var ok: bool = _save(root, PREVIEW_SCENE)
	root.free()
	return ok


## A flat 2 m quad with a soft round alpha mask, shaded by pixel_ground_cutout: checks the
## alpha-scissor variant compiles and that its texel grid matches the tiles underneath.
func _cutout_decal() -> MeshInstance3D:
	var grad := Gradient.new()
	grad.set_color(0, Color(0.55, 0.42, 0.28, 1.0))
	grad.set_color(1, Color(0.55, 0.42, 0.28, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var mat := ShaderMaterial.new()
	mat.shader = load("res://Shaders/environment/pixel_ground_cutout.gdshader") as Shader
	mat.set_shader_parameter("albedo_texture", tex)
	mat.set_shader_parameter("detail_contrast", 1.0)
	mat.set_shader_parameter("texel_noise", 0.14)
	mat.set_shader_parameter("palette_texture", load("res://Shaders/environment/palettes/forest_20.png") as Texture2D)
	mat.set_shader_parameter("alpha_scissor_threshold", 0.5)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.orientation = PlaneMesh.FACE_Y
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "CutoutDecal"
	mi.mesh = quad
	# Centre of cell (2, -1) on the pixel side, 1 cm above the grass.
	mi.position = Vector3(5.0, 0.01, -1.0)
	return mi


func _grid(grid_name: String, lib_path: String, scale: float) -> GridMap:
	var grid := GridMap.new()
	grid.name = grid_name
	grid.mesh_library = load(lib_path) as MeshLibrary
	grid.cell_size = Vector3(2.0, 2.0, 2.0)
	grid.cell_scale = scale
	grid.cell_center_y = false
	return grid


## 4 x 5 cells starting at column x0. Row z=-2: forest_mesh_tiles green/mid/worn + kenney grass.
## Column x0+1: a Kenney dirt path (end, straight, straight, corner). Column x0+3: wood path pieces.
func _paint(knature: GridMap, forest: GridMap, x0: int) -> void:
	var rot90: int = knature.get_orthogonal_index_from_basis(Basis(Vector3.UP, PI * 0.5))
	forest.set_cell_item(Vector3i(x0 + 0, 0, -2), 0)
	forest.set_cell_item(Vector3i(x0 + 1, 0, -2), 1)
	forest.set_cell_item(Vector3i(x0 + 2, 0, -2), 2)
	knature.set_cell_item(Vector3i(x0 + 3, 0, -2), K_GRASS)
	for z: int in range(-1, 3):
		for c: int in 4:
			knature.set_cell_item(Vector3i(x0 + c, 0, z), K_GRASS)
	knature.set_cell_item(Vector3i(x0 + 1, 0, -1), K_PATH_END)
	knature.set_cell_item(Vector3i(x0 + 1, 0, 0), K_PATH_STRAIGHT)
	knature.set_cell_item(Vector3i(x0 + 1, 0, 1), K_PATH_STRAIGHT)
	knature.set_cell_item(Vector3i(x0 + 1, 0, 2), K_PATH_CORNER)
	knature.set_cell_item(Vector3i(x0 + 2, 0, 2), K_PATH_STRAIGHT, rot90)
	knature.set_cell_item(Vector3i(x0 + 0, 0, 1), K_PATH_TILE)
	knature.set_cell_item(Vector3i(x0 + 2, 0, 0), K_PATH_BEND)


func _add(root: Node, child: Node) -> void:
	root.add_child(child)
	child.owner = root


func _save(root: Node, path: String) -> bool:
	var packed := PackedScene.new()
	var err: Error = packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, path)
	if err != OK:
		push_error("build_preview: failed to save %s (%d)" % [path, err])
		return false
	print("build_preview: wrote ", path)
	return true
