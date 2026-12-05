@tool
extends Node3D
## Marsh tree with a swappable model (lightweight: only loads the 1 active tree .glb
## instead of embedding 7 hidden .glb scenes per instance -> 7x fewer editor & runtime nodes).
## One shared collision cylinder (StaticBody3D) blocks the grid cell.

enum TreeType {
	ELM_GREEN,
	MAPLE_RED,
	OAK_LARGE_GREEN,
	OAK_MEDIUM_GREEN,
	PARK_LARGE_GREEN,
	SIMPLE_LARGE,
	WINDSWEPT_DARK_GREEN,
}

const TREE_SCENES: Dictionary = {
	TreeType.ELM_GREEN: "res://resources/tile_sets/marsh/pixel/alien_tree_fungal_elm.glb",
	TreeType.MAPLE_RED: "res://resources/tile_sets/marsh/pixel/meshy_alien_tree_2_crimson.glb",
	TreeType.OAK_LARGE_GREEN: "res://resources/tile_sets/marsh/pixel/meshy_alien_tree_1_violet.glb",
	TreeType.OAK_MEDIUM_GREEN: "res://resources/tile_sets/marsh/pixel/alien_tree_lantern_oak.glb",
	TreeType.PARK_LARGE_GREEN: "res://resources/tile_sets/marsh/pixel/alien_tree_spore_cypress.glb",
	TreeType.SIMPLE_LARGE: "res://resources/tile_sets/marsh/pixel/meshy_alien_tree_3_weeping.glb",
	TreeType.WINDSWEPT_DARK_GREEN: "res://resources/tile_sets/marsh/pixel/alien_tree_windswept_mire.glb",
}

const MODEL_SCALE := Vector3(0.33, 0.33, 0.33)
static var _scene_cache: Dictionary = {}

@export var tree_type: TreeType = TreeType.ELM_GREEN:
	set(value):
		if tree_type == value and is_instance_valid(_active_model):
			return
		tree_type = value
		if is_inside_tree():
			_rebuild_model()

var _active_model: Node3D = null


func _ready() -> void:
	_rebuild_model()


func _rebuild_model() -> void:
	if not is_inside_tree():
		return

	if is_instance_valid(_active_model):
		_active_model.queue_free()
		_active_model = null

	# Clean up any leftover preview nodes if reloaded in editor
	var old_holder: Node = get_node_or_null("_ActiveTreeVisual")
	if is_instance_valid(old_holder):
		old_holder.queue_free()

	var path: String = str(TREE_SCENES.get(tree_type, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return

	var packed: PackedScene = _scene_cache.get(path) as PackedScene
	if packed == null:
		packed = load(path) as PackedScene
		if packed != null:
			_scene_cache[path] = packed
	if packed == null:
		return

	var inst: Node3D = packed.instantiate() as Node3D
	if not is_instance_valid(inst):
		return
	inst.name = "_ActiveTreeVisual"
	inst.scale = MODEL_SCALE
	_enforce_pixel_filter(inst)
	# Do NOT set owner so the .glb isn't serialized into parent map .tscn files
	add_child(inst)
	_active_model = inst


func _enforce_pixel_filter(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if is_instance_valid(mi.mesh):
			for s_idx: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(s_idx)
				if mat is BaseMaterial3D:
					var bmat := mat as BaseMaterial3D
					if bmat.texture_filter != BaseMaterial3D.TEXTURE_FILTER_NEAREST:
						bmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for child: Node in node.get_children():
		_enforce_pixel_filter(child)
