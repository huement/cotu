# res://Scripts/Environment/OldScriptStatue.gd
class_name OldScriptStatue
extends DungeonInteractable
## A rock statue with writing in the old script. Inspect it and NINE reads it out.

## Key in NineLines.gd.
@export var nine_line: String = "trail-statue"


func interact(_player: Node3D) -> void:
	SignalBus.nine_speak_requested.emit(nine_line)
