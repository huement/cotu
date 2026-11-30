# res://world/clues/RuinStone.gd
class_name RuinStone
extends Node3D
## One countable ruin (world/clues/RuinStone.tscn). The player counts how many of each kind a level
## holds; RuinCountClue validates / spawns the right numbers for a puzzle's PIN.
##
## Visual: loads res://Scenes/Objects/RuinedObjects.tscn when it exists (shows only the model for
## `kind`), otherwise instances the tracked statue glb for the kind directly.

enum Kind { CUBE, COLUMN, OBELISK, RING }

const RUINED_SCENE: String = "res://Scenes/Objects/RuinedObjects.tscn"
const MODEL_NODE: Dictionary = {
	Kind.CUBE: "statue_block_model",
	Kind.COLUMN: "statue_column_model",
	Kind.OBELISK: "statue_obelisk_model",
	Kind.RING: "statue_ring_model",
}
const MODEL_GLB: Dictionary = {
	Kind.CUBE: "res://resources/tile_sets/nature/statue_block.glb",
	Kind.COLUMN: "res://resources/tile_sets/nature/statue_column.glb",
	Kind.OBELISK: "res://resources/tile_sets/nature/statue_obelisk.glb",
	Kind.RING: "res://resources/tile_sets/nature/statue_ring.glb",
}
const KIND_NAMES: Dictionary = {
	Kind.CUBE: &"cube", Kind.COLUMN: &"column", Kind.OBELISK: &"obelisk", Kind.RING: &"ring",
}

@export var kind: Kind = Kind.COLUMN:
	set(value):
		kind = value
		if is_inside_tree():
			_build_visual()
## Add a StaticBody3D (0.88 x 1.46 x 0.78) so the stone is solid and visible to grid queries.
@export var with_collision: bool = true

var _visual: Node3D = null


func _ready() -> void:
	add_to_group(&"ruin_stones")
	_build_visual()


## Kind as the name used by ClueText / puzzles (&"cube", &"column", &"obelisk", &"ring").
func get_kind_name() -> StringName:
	return KIND_NAMES[kind] as StringName


static func kind_from_name(kind_name: StringName) -> int:
	for k: int in KIND_NAMES:
		if KIND_NAMES[k] == kind_name:
			return k
	return -1


func _build_visual() -> void:
	if is_instance_valid(_visual):
		_visual.queue_free()
		_visual = null
	var node: Node3D = null
	if ResourceLoader.exists(RUINED_SCENE):
		var packed: PackedScene = load(RUINED_SCENE) as PackedScene
		if packed != null:
			node = packed.instantiate() as Node3D
	if node != null:
		var wanted: String = MODEL_NODE[kind] as String
		for child: Node in node.get_children():
			if child is StaticBody3D:
				child.queue_free() # we add our own body below
			elif child is Node3D:
				(child as Node3D).visible = child.name == wanted
	else:
		var glb: PackedScene = load(MODEL_GLB[kind] as String) as PackedScene
		if glb == null:
			push_warning("RuinStone: missing model for kind %s" % get_kind_name())
			return
		node = glb.instantiate() as Node3D
	node.name = "RuinVisual"
	add_child(node)
	_visual = node
	if with_collision and get_node_or_null("Body") == null:
		var body := StaticBody3D.new()
		body.name = "Body"
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.88, 1.46, 0.78)
		shape.shape = box
		shape.position = Vector3(0.0, 0.73, 0.0)
		body.add_child(shape)
		add_child(body)
