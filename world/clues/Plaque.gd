# res://world/clues/Plaque.gd
class_name Plaque
extends ClueBase
## Wall-mounted inscription (world/clues/Plaque.tscn). Face it and interact to read the text in a
## LORE_POPUP. Keeps its editor height so it can hang on a wall.


func _ready() -> void:
	snap_to_floor_center = false
	clue_title = clue_title if clue_title != "Clue" else "Inscription"
	super._ready()
