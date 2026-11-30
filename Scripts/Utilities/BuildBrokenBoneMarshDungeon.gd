# res://Scripts/Utilities/BuildBrokenBoneMarshDungeon.gd
extends SceneTree
## Headless runner for GenerateBrokenBoneMarshDungeon.
##   godot --path . --headless -s res://Scripts/Utilities/BuildBrokenBoneMarshDungeon.gd

func _initialize() -> void:
	var script: GDScript = load("res://Scripts/Utilities/GenerateBrokenBoneMarshDungeon.gd") as GDScript
	if script == null:
		push_error("BuildBrokenBoneMarshDungeon: could not load GenerateBrokenBoneMarshDungeon.gd")
		quit(1)
		return
	var saved: Variant = script.call("build_all")
	if typeof(saved) != TYPE_ARRAY or (saved as Array).is_empty():
		push_error("BuildBrokenBoneMarshDungeon: build failed.")
		quit(1)
		return
	print("BuildBrokenBoneMarshDungeon: built %s." % ", ".join(saved as Array))
	quit(0)
