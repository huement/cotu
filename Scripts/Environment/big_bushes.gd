@tool
extends Node3D
## Pixel-art marsh/forest bush with a swappable model (matches BigTimber / MarshTimber).
## Pick the model in the Inspector with `bush_type`; only that one is loaded and shown.
## One shared collision cylinder (StaticBody3D) blocks the grid cell in world units.

enum BushType {
	LARGE,
	WITH_FLOWERS,
	MEDIUM,
	CLUMPS_MEDIUM,
}

const VISUAL_NODE_NAME: String = "_ActiveBushVisual"

const BUSH_SCENES: Dictionary = {
	BushType.LARGE: "res://resources/Environment/Trees/pixel/pixel_bush_large.glb",
	BushType.WITH_FLOWERS: "res://resources/Environment/Trees/pixel/pixel_bush_flowers.glb",
	BushType.MEDIUM: "res://resources/Environment/Trees/pixel/pixel_bush_medium.glb",
	BushType.CLUMPS_MEDIUM: "res://resources/Environment/Trees/pixel/pixel_bush_clumps.glb",
}

static var _scene_cache: Dictionary = {}

## World-space collision radius used for movement blocking (ignores visual root scale).
@export var collision_radius: float = 0.75

@export var bush_type: BushType = BushType.LARGE:
	set(value):
		bush_type = value
		if is_inside_tree():
			_update_visibility()

var _loaded_scene_path: String = ""


func _ready() -> void:
	_update_visibility()
	_normalize_collision_scale()


func _normalize_collision_scale() -> void:
	var body: StaticBody3D = get_node_or_null("StaticBody3D") as StaticBody3D
	if body == null:
		return
	var shape_node: CollisionShape3D = body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node == null:
		return

	var parent_scale: Vector3 = global_transform.basis.get_scale()
	var safe_x: float = parent_scale.x if absf(parent_scale.x) > 0.001 else 1.0
	var safe_y: float = parent_scale.y if absf(parent_scale.y) > 0.001 else 1.0
	var safe_z: float = parent_scale.z if absf(parent_scale.z) > 0.001 else 1.0
	shape_node.scale = Vector3(1.0 / safe_x, 1.0 / safe_y, 1.0 / safe_z)

	var cylinder: CylinderShape3D = shape_node.shape as CylinderShape3D
	if cylinder != null:
		var unique_shape: CylinderShape3D = cylinder.duplicate() as CylinderShape3D
		unique_shape.radius = collision_radius
		shape_node.shape = unique_shape


func _update_visibility() -> void:
	if not is_inside_tree():
		return

	# Clean up legacy embedded nodes if any old scene state had them
	for legacy_name: String in ["BushLarge", "BushFlowers", "BushMedium", "BushClumps"]:
		var old_node: Node = get_node_or_null(legacy_name)
		if is_instance_valid(old_node):
			old_node.queue_free()

	var scene_path: String = str(BUSH_SCENES.get(bush_type, BUSH_SCENES[BushType.LARGE]))
	var existing: Node = get_node_or_null(VISUAL_NODE_NAME)
	if is_instance_valid(existing) and _loaded_scene_path == scene_path:
		return
	if is_instance_valid(existing):
		existing.queue_free()

	if not ResourceLoader.exists(scene_path):
		return

	var packed: PackedScene = _scene_cache.get(scene_path) as PackedScene
	if packed == null:
		packed = load(scene_path) as PackedScene
		if packed != null:
			_scene_cache[scene_path] = packed
	if packed == null:
		return

	var visual: Node3D = packed.instantiate() as Node3D
	if visual == null:
		return
	visual.name = VISUAL_NODE_NAME
	_enforce_pixel_filter(visual)
	add_child(visual)
	visual.owner = null
	_loaded_scene_path = scene_path


func _enforce_pixel_filter(root: Node) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.material_override is BaseMaterial3D:
			(mi.material_override as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		if is_instance_valid(mi.mesh):
			for i: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(i)
				if mat is BaseMaterial3D:
					(mat as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for child: Node in root.get_children():
		_enforce_pixel_filter(child)
