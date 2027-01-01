# res://Scripts/Environment/BoneHeap.gd
class_name BoneHeap
extends DungeonChest
## A huge pile of bones left by whatever drags its kills here. Works like a chest (same loot, same
## save data), but the party digs through it instead of opening a lid.

const DIG_TEXT: String = "You dig through the bones. Something glints underneath..."
const EMPTY_TEXT: String = "Only bones are left."


func interact(player: Node3D) -> void:
	if is_looted:
		SignalBus.show_toast.emit(EMPTY_TEXT, false)
		return
	if not is_opened:
		SignalBus.show_toast.emit(DIG_TEXT, false)
	super.interact(player)
