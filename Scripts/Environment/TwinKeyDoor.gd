# res://Scripts/Environment/TwinKeyDoor.gd
class_name TwinKeyDoor
extends StoneGate
## The sealed slab at the top of the Stone Trail cave. Opens for good once both key halves are found.
## Place one on each side: `from_outside` is the plaza side, which only works after the slab was
## opened from within.

const SAVE_ID: String = "twin_key_door"
const SINK_METERS: float = 2.9

@export var from_outside: bool = false
@export_multiline var sealed_outside_text: String = "A slab of rock seals the cave. It will not move from this side."


static func is_open() -> bool:
	return bool(GameState.get_object_state(StoneKeyHalf.SAVE_MAP, SAVE_ID).get("open", false))


func _ready() -> void:
	super._ready()
	_light_sockets()
	var slab: Node3D = get_node_or_null("Slab") as Node3D
	if slab != null and is_open():
		slab.position.y -= SINK_METERS


func is_unlocked() -> bool:
	return is_open() and super.is_unlocked()


func interact(player: Node3D) -> void:
	if is_open():
		super.interact(player)
		return
	if from_outside:
		_show_message("Sealed", sealed_outside_text)
		return
	_light_sockets()
	if not StoneKeyHalf.has_both():
		var found: int = int(StoneKeyHalf.has_half(StoneKeyHalf.LOWER)) + int(StoneKeyHalf.has_half(StoneKeyHalf.UPPER))
		_show_message("Sealed Door", "A round socket is cut into the slab, made for a key in two halves.\n(Key halves: %d / 2)" % found)
		return
	_open_slab()


func _open_slab() -> void:
	GameState.set_object_state_flag(StoneKeyHalf.SAVE_MAP, SAVE_ID, "open", true)
	for item: ItemData in GameState.inventory.get_items():
		if item.item_id.begins_with("trail_key_"):
			GameState.inventory.remove_item(item)
	SignalBus.camera_shake_requested.emit(0.5)
	SignalBus.show_toast.emit("The halves turn together. The slab grinds down into the floor.", false)
	AudioManager.play_environment("teleport")
	var slab: Node3D = get_node_or_null("Slab") as Node3D
	if slab != null:
		var tween: Tween = create_tween()
		tween.tween_property(slab, "position:y", slab.position.y - SINK_METERS, 2.2).set_trans(Tween.TRANS_SINE)
	GameState.save_game()


## Each half of the socket glows while the party carries that half.
func _light_sockets() -> void:
	for which: String in [StoneKeyHalf.LOWER, StoneKeyHalf.UPPER]:
		var socket: Node3D = get_node_or_null("Slab/Socket" + which.capitalize()) as Node3D
		if socket != null:
			socket.visible = StoneKeyHalf.has_half(which) or is_open()
