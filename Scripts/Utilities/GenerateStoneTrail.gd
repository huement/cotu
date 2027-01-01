# res://Scripts/Utilities/GenerateStoneTrail.gd
extends SceneTree
## Builds the Stone Trail mountain level and its battle room.
##   godot --headless --path . -s Scripts/Utilities/GenerateStoneTrail.gd
## Overwrites Scenes/StoneTrail.tscn with everything in it, hand-placed nodes included.
##
##   ... -s Scripts/Utilities/GenerateStoneTrail.gd -- caves
## Builds the caves instead: StoneTrailCave1-3 and StoneTrailGrotto1-3 (StoneTrailCaveBuilder.gd).
##
##   ... -s Scripts/Utilities/GenerateStoneTrail.gd -- rock
## Only rebuilds the rock around the FloorMap as it is now: paint or erase floor tiles in
## Scenes/Environment/StoneTrail_FloorMap.scn, run this, and the walls follow. Keeps every node.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Loaded late: the builder needs the autoloads.
	var builder: GDScript = load("res://Scripts/Utilities/StoneTrailBuilder.gd") as GDScript
	var ok: bool = false
	if OS.get_cmdline_user_args().has("rock"):
		ok = bool(builder.call("rebuild_rock"))
	elif OS.get_cmdline_user_args().has("caves"):
		ok = bool((load("res://Scripts/Utilities/StoneTrailCaveBuilder.gd") as GDScript).call("build"))
	else:
		ok = bool(builder.call("build"))
	quit(0 if ok else 1)
