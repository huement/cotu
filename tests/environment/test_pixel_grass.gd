# res://tests/environment/test_pixel_grass.gd
extends GutTest
## GrassScatter pixel sprites + PixelGroundApplier wiring.

const GrassScatter: GDScript = preload("res://Scripts/Environment/grass_scatter.gd")
const APPLIER_SCENE: String = "res://Shaders/environment/PixelGroundApplier.tscn"
const KNATURE: String = "res://resources/mesh_library/knature_mesh_library.tres"
const GRASS_ITEM: int = 1
const PATH_ITEM: int = 13
const LEVELS: Array[String] = [
	"res://Scenes/GreenGrove.tscn", "res://Scenes/VeroWood.tscn", "res://Scenes/StoneTrail.tscn",
	"res://Scenes/BrokenBoneMarsh.tscn", "res://Scenes/CastleHollow.tscn", "res://Scenes/FeroShaw.tscn",
	"res://Scenes/GloomReach.tscn",
]


func _make_floor(grass_cells: int, path_cells: int) -> GridMap:
	var gm := GridMap.new()
	gm.mesh_library = load(KNATURE) as MeshLibrary
	for i: int in grass_cells:
		gm.set_cell_item(Vector3i(i, 0, 0), GRASS_ITEM)
	for i: int in path_cells:
		gm.set_cell_item(Vector3i(i, 0, 1), PATH_ITEM)
	return gm


func _make_scatter(floor_map: GridMap, seed_value: int) -> Node3D:
	var scatter: Node3D = GrassScatter.new() as Node3D
	scatter.set("floor_map", floor_map)
	scatter.set("valid_floor_item_ids", [GRASS_ITEM] as Array[int])
	scatter.set("tufts_per_tile", 6)
	scatter.set("scatter_seed", seed_value)
	return scatter


func test_pixel_scatter_places_sprites_only_on_grass() -> void:
	var gm: GridMap = autofree(_make_floor(10, 10))
	var scatter: Node3D = autofree(_make_scatter(gm, 42))
	var placed: int = scatter.call("generate_pixel_grass")
	assert_gt(placed, 10, "some sprites per grass tile")
	assert_lt(placed, 10 * 6 * 2, "density capped near tufts_per_tile")
	var mm: MultiMesh = (scatter.get("multimesh_instance") as MultiMeshInstance3D).multimesh
	assert_eq(mm.instance_count, placed)
	assert_true(mm.use_custom_data, "sprite kind travels in custom data")
	assert_true(mm.mesh is QuadMesh)
	var placements: Dictionary = scatter.call("compute_pixel_placements")
	var transforms: Array[Transform3D] = placements["transforms"]
	var customs: Array[Color] = placements["customs"]
	assert_eq(transforms.size(), placed)
	for i: int in transforms.size():
		var cell: Vector3i = gm.local_to_map(transforms[i].origin)
		assert_eq(cell.z, 0, "instance %d landed on a path row" % i)
		assert_true(customs[i].r >= 0.0 and customs[i].r <= 7.0, "atlas cell in range")
		assert_true(absf(customs[i].g) == 1.0, "flip is +-1")


func test_pixel_scatter_mixes_kinds_and_is_deterministic() -> void:
	var gm: GridMap = autofree(_make_floor(40, 0))
	var a: Node3D = autofree(_make_scatter(gm, 7))
	var b: Node3D = autofree(_make_scatter(gm, 7))
	var pa: Dictionary = a.call("compute_pixel_placements")
	var pb: Dictionary = b.call("compute_pixel_placements")
	var ta: Array[Transform3D] = pa["transforms"]
	var tb: Array[Transform3D] = pb["transforms"]
	assert_eq(ta.size(), tb.size(), "same seed, same count")
	assert_eq(ta, tb, "same seed, same layout")
	var kinds: Dictionary[int, int] = {}
	for c: Color in pa["customs"]:
		kinds[int(c.r)] = kinds.get(int(c.r), 0) + 1
	assert_gte(kinds.size(), 6, "not one tuft repeated everywhere: %s" % [kinds])
	var most: int = 0
	for k: int in kinds:
		most = maxi(most, kinds[k])
	assert_lt(float(most) / float(ta.size()), 0.5, "no single kind dominates")


func test_legacy_style_still_uses_grass_mesh() -> void:
	var gm: GridMap = autofree(_make_floor(3, 0))
	var scatter: Node3D = autofree(_make_scatter(gm, 1))
	scatter.set("style", 1)
	var tuft: Mesh = load("res://resources/meshes/grass_tuft.tres") as Mesh
	scatter.set("grass_mesh", tuft)
	scatter.call("generate_grass")
	var mm: MultiMesh = (scatter.get("multimesh_instance") as MultiMeshInstance3D).multimesh
	assert_eq(mm.mesh, tuft)
	assert_eq(mm.instance_count, 3 * 6)


func test_default_grass_material_loads() -> void:
	var mat: ShaderMaterial = load("res://resources/grass/M_PixelGrass.tres") as ShaderMaterial
	assert_not_null(mat)
	assert_not_null(mat.get_shader_parameter("atlas"))
	assert_eq(mat.shader.resource_path, "res://Shaders/environment/pixel_grass.gdshader")


func test_applier_swaps_knature_grass_and_respects_overrides() -> void:
	var gm: GridMap = autofree(_make_floor(1, 1))
	var applier: Node = autofree((load(APPLIER_SCENE) as PackedScene).instantiate())
	var worn: Material = load("res://Shaders/environment/presets/PG_KGrassWorn.tres") as Material
	applier.set("surface_overrides", {"grass": worn} as Dictionary[String, Material])
	applier.set("grid_maps", [gm] as Array[GridMap])
	add_child(gm)
	add_child(applier)
	var lib: MeshLibrary = gm.mesh_library
	assert_ne(lib, load(KNATURE), "library copied, .tres untouched")
	var mesh: ArrayMesh = lib.get_item_mesh(GRASS_ITEM) as ArrayMesh
	var found_worn: bool = false
	for s: int in mesh.get_surface_count():
		var m: Material = mesh.surface_get_material(s)
		assert_true(m is ShaderMaterial, "surface %d swapped" % s)
		if m == worn:
			found_worn = true
	assert_true(found_worn, "grass surface uses the level override")


## Reads the .tscn text rather than loading the levels, so unrelated warnings in the levels'
## sub-scenes cannot fail this test.
func test_every_grass_level_has_applier_and_pixel_scatter() -> void:
	for path: String in LEVELS:
		var text: String = FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s readable" % path)
		assert_string_contains(text, 'path="res://Shaders/environment/PixelGroundApplier.tscn"')
		assert_string_contains(text, '[node name="PixelGroundApplier" parent="."')
		var start: int = text.find('[node name="GrassScatter"')
		assert_gt(start, -1, "%s has GrassScatter" % path)
		var end: int = text.find("\n[", start + 1)
		var block: String = text.substr(start, end - start if end > start else -1)
		assert_false(block.contains("grass_mesh ="), "%s GrassScatter no longer pins the old tuft" % path)
		assert_false(block.contains("style ="), "%s GrassScatter uses pixel sprites" % path)
