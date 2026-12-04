@tool
extends Node3D

enum TreeType {
	TALL_DARK,
	PLATEAU_DARK,
	PINE_TALL,
	PINE_ROUND,
	PINE_GROUND,
	OAK_FALL,
	OAK_DARK,
	DETAILED_DARK,
	CONE
}

const VISUAL_NODE_NAME: String = "_ActiveTreeVisual"
const MODEL_SCALE: Vector3 = Vector3(2.8, 2.8, 2.8)

const TREE_SCENES: Dictionary = {
	TreeType.TALL_DARK: "res://resources/Environment/Trees/pixel/pixel_tree_tall_dark.glb",
	TreeType.PLATEAU_DARK: "res://resources/Environment/Trees/pixel/pixel_tree_plateau_dark.glb",
	TreeType.PINE_TALL: "res://resources/Environment/Trees/pixel/pixel_tree_pine_tall.glb",
	TreeType.PINE_ROUND: "res://resources/Environment/Trees/pixel/pixel_tree_pine_round.glb",
	TreeType.PINE_GROUND: "res://resources/Environment/Trees/pixel/pixel_tree_pine_ground.glb",
	TreeType.OAK_FALL: "res://resources/Environment/Trees/pixel/pixel_tree_oak_fall.glb",
	TreeType.OAK_DARK: "res://resources/Environment/Trees/pixel/pixel_tree_oak_dark.glb",
	TreeType.DETAILED_DARK: "res://resources/Environment/Trees/pixel/pixel_tree_detailed_dark.glb",
	TreeType.CONE: "res://resources/Environment/Trees/pixel/pixel_tree_cone.glb",
}

static var _scene_cache: Dictionary = {}

## World-space trunk radius used for movement blocking (ignores visual scale).
@export var collision_radius: float = 0.7

@export var tree_type: TreeType = TreeType.TALL_DARK:
	set(value):
		tree_type = value
		if is_inside_tree():
			_update_visibility()

var _loaded_scene_path: String = ""

func _ready() -> void:
	_update_visibility()
	_normalize_collision_scale()

func _normalize_collision_scale() -> void:
	# Visual meshes are often scaled 2–3x on the root; if the StaticBody inherits that,
	# a 0.8 radius cylinder becomes a multi-cell invisible wall. Keep collision in world units.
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
	var scene_path: String = str(TREE_SCENES.get(tree_type, TREE_SCENES[TreeType.TALL_DARK]))
	var existing: Node = get_node_or_null(VISUAL_NODE_NAME)
	if existing != null and _loaded_scene_path == scene_path:
		return
	if existing != null:
		existing.queue_free()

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
	visual.scale = MODEL_SCALE
	_enforce_pixel_filter(visual)
	add_child(visual)
	visual.owner = null
	_loaded_scene_path = scene_path

func _enforce_pixel_filter(root: Node) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.material_override is BaseMaterial3D:
			(mi.material_override as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		if mi.mesh != null:
			for i: int in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(i)
				if mat is BaseMaterial3D:
					(mat as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for child in root.get_children():
		_enforce_pixel_filter(child)
