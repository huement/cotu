# res://Scripts/Utilities/BuildEnemyModels.gd
extends SceneTree
## Headless runner for MergeEnemyAnims.
##   godot --path . --headless -s res://Scripts/Utilities/BuildEnemyModels.gd
## One enemy only, optionally shrinking its textures to a maximum size:
##   godot --path . --headless -s res://Scripts/Utilities/BuildEnemyModels.gd -- dread_golem 1024

const _Merger = preload("res://Scripts/Utilities/MergeEnemyAnims.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.is_empty():
		var max_texture_size: int = int(args[1]) if args.size() > 1 else 0
		var written: String = _Merger.merge_enemy_folder(_Merger.ENEMIES_DIR + args[0] + "/", args[0], max_texture_size)
		quit(1 if written.is_empty() else 0)
		return
	var count: int = _Merger.merge_all()
	print("BuildEnemyModels: finished (%d merged)." % count)
	quit(0)
