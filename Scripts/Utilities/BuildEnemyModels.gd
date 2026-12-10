# res://Scripts/Utilities/BuildEnemyModels.gd
extends SceneTree
## Headless runner for MergeEnemyAnims.
##   godot --path . --headless -s res://Scripts/Utilities/BuildEnemyModels.gd

const _Merger = preload("res://Scripts/Utilities/MergeEnemyAnims.gd")


func _initialize() -> void:
	var count: int = _Merger.merge_all()
	print("BuildEnemyModels: finished (%d merged)." % count)
	quit(0)
