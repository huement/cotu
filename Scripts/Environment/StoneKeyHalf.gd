# res://Scripts/Environment/StoneKeyHalf.gd
class_name StoneKeyHalf
extends DungeonInteractable
## One half of the stone key for the sealed door on the top floor of the Stone Trail cave.
## Which halves the party has is saved under one fixed id, so the door and both floors agree.
## The pack item is only a keepsake: a full pack never loses the key.

const SAVE_MAP: String = "StoneTrail"
const LOWER: String = "lower"
const UPPER: String = "upper"

@export_enum("lower", "upper") var half: String = LOWER

@onready var _model: Node3D = get_node_or_null("Model") as Node3D


static func has_half(which: String) -> bool:
	return bool(GameState.get_object_state(SAVE_MAP, "key_" + which).get("found", false))


static func has_both() -> bool:
	return has_half(LOWER) and has_half(UPPER)


func _ready() -> void:
	super._ready()
	if has_half(half):
		_take_away()


func _process(delta: float) -> void:
	if _model != null and _model.visible:
		_model.rotate_y(delta * 0.9)


func interact(_player: Node3D) -> void:
	if has_half(half):
		SignalBus.show_toast.emit("Only an empty hollow in the stones.", false)
		return
	GameState.set_object_state_flag(SAVE_MAP, "key_" + half, "found", true)
	var item := ItemData.new()
	item.item_id = "trail_key_" + half
	item.item_name = "Stone Key (%s Half)" % half.capitalize()
	item.item_type = ItemData.ItemType.QUEST
	item.icon_path = "res://ui/icons/loot/diamond.png"
	item.description = "Half of the key to the sealed door at the top of the Stone Trail cave."
	GameState.inventory.add_item(item)
	AudioManager.play_environment("collect-loot")
	SignalBus.edge_flash_requested.emit(Color(0.35, 0.9, 1.0, 0.8), 0.6)
	SignalBus.show_toast.emit("Found: %s" % item.item_name, false)
	SignalBus.nine_speak_requested.emit("trail-key-" + half)
	_take_away()
	GameState.save_game()


func _take_away() -> void:
	if _model != null:
		_model.hide()
	var light: Light3D = get_node_or_null("Light") as Light3D
	if light != null:
		light.hide()
