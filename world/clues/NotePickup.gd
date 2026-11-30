# res://world/clues/NotePickup.gd
class_name NotePickup
extends ClueBase
## A scrap of paper. Interacting reads it, files it in the session ClueJournal and removes it from the
## world for good (persisted via GameState object state flag "discovered"). Re-read it later through
## ClueBase.reread(clue_id) or the journal data.

var _gone: bool = false


func _ready() -> void:
	clue_title = clue_title if clue_title != "Clue" else "Scrap of Paper"
	super._ready()


func interact(_player: Node3D) -> void:
	if _gone:
		return
	show_popup(clue_title, get_popup_body())
	discover()
	_vanish(true)


## Collected in a previous session: stay inert but keep the node so a ClueDirector can still hand us
## the generated text for the journal.
func _on_loaded_discovered() -> void:
	_vanish(false)


func _vanish(animated: bool) -> void:
	if _gone:
		return
	_gone = true
	is_blocking = false
	remove_from_group(&"dungeon_interactables")
	remove_from_group(&"interactable")
	remove_from_group(&"searchable")
	var body: CollisionObject3D = get_node_or_null("Body") as CollisionObject3D
	if is_instance_valid(body):
		body.collision_layer = 0
		body.collision_mask = 0
	var visual: Node3D = get_node_or_null("Visual") as Node3D
	if not is_instance_valid(visual):
		return
	if not animated:
		visual.visible = false
		return
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(visual, "position:y", visual.position.y + 0.5, 0.35)
	tw.tween_property(visual, "scale", Vector3.ONE * 0.05, 0.35)
	tw.chain().tween_callback(visual.hide)
