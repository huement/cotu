# res://world/clues/MaskRiddleClue.gd
class_name MaskRiddleClue
extends ClueBase
## A hidden Bastet mask that speaks in riddles. Touching it plays the mask sound and shows one riddle per
## PIN digit; the answers, in order, are the PIN. The ClueDirector writes the riddle (style &"riddle",
## seeded from puzzle_id). Visual: res://resources/DungeonParts/bastet_mask.glb, set up the same way as
## Scenes/Objects/WallMask.tscn (that scene and WallMask.gd are not touched).

const MASK_GLB: String = "res://resources/DungeonParts/bastet_mask.glb"

## Argument for AudioManager.play_mask_sound ("bad", "good", "default").
@export var aura_type: String = "bad"


func _ready() -> void:
	snap_to_floor_center = false # keep the wall height placed in the editor
	is_blocking = false
	clue_title = clue_title if clue_title != "Clue" else "The Cat Mask Speaks"
	fallback_text = "The mask's golden eyes watch you, and say nothing."
	super._ready()
	_build_visual()


func get_text_style() -> StringName:
	return &"riddle"


func interact(player: Node3D) -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_mask_sound(aura_type)
	super.interact(player)


func _build_visual() -> void:
	if not ResourceLoader.exists(MASK_GLB):
		return
	var packed: PackedScene = load(MASK_GLB) as PackedScene
	if packed == null:
		return
	var scene: Node3D = packed.instantiate() as Node3D
	scene.name = "MaskVisual"
	scene.position = Vector3(0.0, -2.0, 0.0)
	add_child(scene)
	# Same orientation fix WallMask.tscn applies to the imported model.
	var model: Node = scene.get_node_or_null("Sketchfab_model")
	if model != null and model.get_child_count() > 0:
		var inner: Node3D = model.get_child(0) as Node3D
		if inner != null:
			inner.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(0, 0, 2.2))
	var body := StaticBody3D.new()
	body.name = "Body"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 2.0, 1.2)
	shape.shape = box
	body.add_child(shape)
	add_child(body)
