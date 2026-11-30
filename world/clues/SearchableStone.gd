# res://world/clues/SearchableStone.gd
class_name SearchableStone
extends ClueBase
## A pile of stones that hides carved digits. Searching it reveals one or two PIN digits ("the first two
## runes: 42"), assigned through the ClueDirector's slot system like any other clue.
##
## Two ways to use it (world/clues/SearchableStone.tscn):
##  - standalone: instances res://Scenes/Objects/Stones.tscn as its visual (+ that scene's collision);
##  - wrapping: set `existing_stones` to a Stones instance already in the level; no model is added, only
##    a search collider of the same size.

const STONES_SCENE: String = "res://Scenes/Objects/Stones.tscn"

## Optional existing Stones instance (relative to this node) to wrap instead of instancing a new one.
@export var existing_stones: NodePath = NodePath()
@export_multiline var description: String = "You sift through the loose stones."


func _ready() -> void:
	clue_title = clue_title if clue_title != "Clue" else "Carved Stone"
	super._ready()
	_build_visual()


func get_text_style() -> StringName:
	return &"carved"


func get_popup_body() -> String:
	return "%s\n\n%s" % [description.strip_edges(), get_clue_text()]


func _build_visual() -> void:
	var wrapped: Node3D = get_node_or_null(existing_stones) as Node3D if not existing_stones.is_empty() else null
	if wrapped == null and ResourceLoader.exists(STONES_SCENE):
		var packed: PackedScene = load(STONES_SCENE) as PackedScene
		if packed != null:
			var inst: Node3D = packed.instantiate() as Node3D
			inst.name = "StonesVisual"
			add_child(inst)
			return
	# Wrapping (or Stones.tscn missing): provide our own search collider.
	var body := StaticBody3D.new()
	body.name = "Body"
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.65
	cyl.height = 1.0
	shape.shape = cyl
	shape.position = Vector3(0.0, 0.5, 0.0)
	body.add_child(shape)
	add_child(body)
