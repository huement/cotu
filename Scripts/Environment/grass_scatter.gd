extends Node3D
## Scatters grass over the FloorMap's grass tiles in one MultiMesh draw call.
##
## Default style is PIXEL_SPRITES: camera-facing pixel-art sprites from
## resources/grass/pixel_grass_atlas.png (8 kinds: short, medium and long grass, two flowering
## tufts, clover, dry grass, fern), drawn by Shaders/environment/pixel_grass.gdshader.
## Kinds are mixed by weight and grouped by world-space noise, so long grass and flowers grow in
## patches instead of one tuft repeated evenly everywhere. Placement is seeded from the scene path,
## so a level looks the same every visit.
##
## LEGACY_MESH keeps the old behaviour (grass_mesh repeated with random rotation/scale).

enum Style { PIXEL_SPRITES, LEGACY_MESH }

## Atlas cell order (matches tools/pixel_grass/paint_grass.py).
enum Kind { SHORT, MEDIUM, LONG, FLOWERS_YELLOW, FLOWERS_WHITE, CLOVER, DRY, FERN }

const DEFAULT_MATERIAL_PATH: String = "res://resources/grass/M_PixelGrass.tres"

@export var floor_map: GridMap
@export var style: Style = Style.PIXEL_SPRITES
@export var valid_floor_item_ids: Array[int] = [1, 8] # Tile IDs in MeshLibrary corresponding to green grass floor
## Average sprites per tile (the noise below thins some tiles out).
@export var tufts_per_tile: int = 12
@export var position_jitter: float = 0.95 # Random scatter radius inside each cell
## 0 = derive from the scene file path (stable per level).
@export var scatter_seed: int = 0

@export_group("Pixel sprites")
@export var sprite_material: Material
## World size of one 32 px atlas cell. 1.0 m = 32 px/m, twice the ground shader's 16 px/m.
@export var sprite_size_m: float = 1.0
## Uniform scale range; kept narrow so pixel sizes stay consistent.
@export var sprite_scale_range: Vector2 = Vector2(0.85, 1.1)
## Relative weight per Kind (SHORT, MEDIUM, LONG, FLOWERS_YELLOW, FLOWERS_WHITE, CLOVER, DRY, FERN).
@export var kind_weights: PackedFloat32Array = PackedFloat32Array([3.0, 3.0, 1.3, 0.5, 0.45, 1.0, 0.35, 0.35])
## How strongly the patch noise boosts long grass / flowers / ferns inside their patches (0 = uniform mix).
@export_range(0.0, 1.0, 0.05) var patchiness: float = 0.75
## Size of grass patches in metres (noise wavelength).
@export var patch_size_m: float = 9.0
## Fraction of tiles that are thinned out (sparse lawn) by the density noise.
@export_range(0.0, 1.0, 0.05) var sparse_amount: float = 0.45

@export_group("Legacy mesh")
@export var grass_mesh: Mesh
@export var min_scale: Vector3 = Vector3(0.8, 0.8, 0.8)
@export var max_scale: Vector3 = Vector3(1.2, 1.5, 1.2)

## A streaming map supplies only the cells owned by this batch.
var section_cells: Array[Vector3i] = []
## Optional straight path tile. Keep the centre tread open along its local Z axis.
var path_item: int = -1
var multimesh_instance: MultiMeshInstance3D


func _ready() -> void:
	if not floor_map:
		floor_map = get_node_or_null("%FloorMap") as GridMap
	if floor_map == null:
		return
	if style == Style.LEGACY_MESH:
		if grass_mesh != null:
			generate_grass()
		return
	generate_pixel_grass()


func _target_cells() -> Array[Vector3i]:
	var target_cells: Array[Vector3i] = []
	for cell: Vector3i in (floor_map.get_used_cells() if section_cells.is_empty() else section_cells):
		if floor_map.get_cell_item(cell) in valid_floor_item_ids:
			target_cells.append(cell)
	return target_cells


func _resolve_seed() -> int:
	if scatter_seed != 0:
		return scatter_seed
	var key: String = owner.scene_file_path if owner != null else ""
	if key.is_empty():
		key = str(get_path())
	return hash(key)


## Builds the pixel sprite MultiMesh. Returns the number of sprites placed.
func generate_pixel_grass() -> int:
	var placements: Dictionary = compute_pixel_placements()
	var transforms: Array[Transform3D] = placements["transforms"]
	var customs: Array[Color] = placements["customs"]
	if transforms.is_empty():
		return 0
	var material: Material = sprite_material
	if material == null:
		material = load(DEFAULT_MATERIAL_PATH) as Material

	var quad := QuadMesh.new()
	quad.size = Vector2(sprite_size_m, sprite_size_m)
	quad.center_offset = Vector3(0.0, sprite_size_m * 0.5, 0.0)
	quad.material = material

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = transforms.size()
	for i: int in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
		multimesh.set_instance_custom_data(i, customs[i])

	_replace_instance(multimesh)
	# Billboards: the quad's own AABB is too thin; pad so culling never pops sprites.
	multimesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh_instance.extra_cull_margin = sprite_size_m
	return transforms.size()


## Pure placement pass (no rendering): { "transforms": Array[Transform3D], "customs": Array[Color] }.
## Custom = (kind, flip, wind phase, tint step), read by pixel_grass.gdshader as INSTANCE_CUSTOM.
func compute_pixel_placements() -> Dictionary:
	var transforms: Array[Transform3D] = []
	var customs: Array[Color] = []
	var result: Dictionary = {"transforms": transforms, "customs": customs}
	var target_cells: Array[Vector3i] = _target_cells()
	if target_cells.is_empty() or tufts_per_tile < 1:
		return result

	var rng := RandomNumberGenerator.new()
	rng.seed = _resolve_seed()

	var density_noise := FastNoiseLite.new()
	density_noise.seed = rng.randi()
	density_noise.frequency = 1.0 / maxf(patch_size_m * 1.6, 0.5)
	var patch_noise := FastNoiseLite.new()
	patch_noise.seed = rng.randi()
	patch_noise.frequency = 1.0 / maxf(patch_size_m, 0.5)
	var flower_noise := FastNoiseLite.new()
	flower_noise.seed = rng.randi()
	flower_noise.frequency = 1.0 / maxf(patch_size_m * 0.6, 0.5)

	for cell: Vector3i in target_cells:
		var tile_center: Vector3 = floor_map.map_to_local(cell)
		var dn: float = density_noise.get_noise_2d(tile_center.x, tile_center.z) * 0.5 + 0.5
		var density: float = lerpf(1.0, clampf((dn - 0.25) * 1.6, 0.15, 1.0), sparse_amount)
		var count: int = maxi(1, roundi(float(tufts_per_tile) * density * rng.randf_range(0.75, 1.25)))
		var verge: bool = path_item >= 0 and floor_map.get_cell_item(cell) == path_item
		for _i: int in count:
			var pos := tile_center + Vector3(
				rng.randf_range(-position_jitter, position_jitter),
				0.0,
				rng.randf_range(-position_jitter, position_jitter)
			)
			if verge:
				var offset: Vector3 = pos - tile_center
				offset.x = (1.0 if offset.x >= 0.0 else -1.0) * rng.randf_range(0.54, 0.98)
				pos = tile_center + floor_map.get_cell_item_basis(cell) * offset
			var kind: int = _pick_kind(rng, patch_noise.get_noise_2d(pos.x, pos.z), flower_noise.get_noise_2d(pos.x, pos.z))
			var s: float = rng.randf_range(sprite_scale_range.x, sprite_scale_range.y)
			transforms.append(Transform3D(Basis.from_scale(Vector3(s, s, s)), pos))
			var flip: float = -1.0 if rng.randf() < 0.5 else 1.0
			var tint: float = float(rng.randi_range(-1, 1))
			customs.append(Color(float(kind), flip, rng.randf_range(0.0, TAU), tint))
	return result


## Weighted pick, with long grass / ferns favoured inside "patch" noise and flowers inside
## "flower" noise. Noise values are in [-1, 1].
func _pick_kind(rng: RandomNumberGenerator, patch_n: float, flower_n: float) -> int:
	var weights: PackedFloat32Array = kind_weights.duplicate()
	weights.resize(Kind.size())
	var in_patch: float = clampf(patch_n * 2.0, -1.0, 1.0) * patchiness
	var in_flowers: float = clampf((flower_n - 0.2) * 3.0, 0.0, 1.0) * patchiness
	weights[Kind.LONG] *= 1.0 + in_patch * 2.5
	weights[Kind.FERN] *= 1.0 + in_patch * 1.5
	weights[Kind.SHORT] *= 1.0 - in_patch * 0.6
	weights[Kind.DRY] *= 1.0 - in_patch * 0.5
	weights[Kind.FLOWERS_YELLOW] *= in_flowers * 6.0 + (1.0 - patchiness) * 1.0
	weights[Kind.FLOWERS_WHITE] *= in_flowers * 6.0 + (1.0 - patchiness) * 1.0
	var total: float = 0.0
	for i: int in weights.size():
		weights[i] = maxf(weights[i], 0.0)
		total += weights[i]
	if total <= 0.0:
		return Kind.SHORT
	var r: float = rng.randf() * total
	for i: int in weights.size():
		r -= weights[i]
		if r <= 0.0:
			return i
	return Kind.SHORT


func _replace_instance(multimesh: MultiMesh) -> void:
	if multimesh_instance != null and is_instance_valid(multimesh_instance):
		multimesh_instance.queue_free()
	multimesh_instance = MultiMeshInstance3D.new()
	multimesh_instance.name = "GrassMultiMesh"
	multimesh_instance.multimesh = multimesh
	add_child(multimesh_instance)


## Legacy: one mesh repeated with random yaw / scale.
func generate_grass() -> void:
	var target_cells: Array[Vector3i] = _target_cells()
	if target_cells.is_empty() or tufts_per_tile < 1:
		return

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = grass_mesh
	multimesh.instance_count = target_cells.size() * tufts_per_tile

	var instance_idx: int = 0
	for cell: Vector3i in target_cells:
		var tile_center: Vector3 = floor_map.map_to_local(cell)
		for _i: int in tufts_per_tile:
			var pos := tile_center + Vector3(
				randf_range(-position_jitter, position_jitter),
				0.0,
				randf_range(-position_jitter, position_jitter)
			)
			var scale_factor := Vector3(
				randf_range(min_scale.x, max_scale.x),
				randf_range(min_scale.y, max_scale.y),
				randf_range(min_scale.z, max_scale.z)
			)
			var xform := Transform3D(Basis(Vector3.UP, randf_range(0.0, TAU)).scaled(scale_factor), pos)
			multimesh.set_instance_transform(instance_idx, xform)
			instance_idx += 1

	_replace_instance(multimesh)
