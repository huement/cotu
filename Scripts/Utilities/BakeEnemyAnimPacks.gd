# res://Scripts/Utilities/BakeEnemyAnimPacks.gd
@tool
extends EditorScript

## Scans res://resources/Enemies/* for folders containing Fight_Idle.glb and bakes all
## 6 Mixamo clips into one compressed `battle_anims.res` (~130-160 KB) per enemy.
## After baking, you can delete Attack.glb, Special_Attack.glb, Damage.glb, Death.glb,
## Battlecry.glb and any duplicate *_Material_0_* textures — only Fight_Idle.glb + battle_anims.res are needed!

const ENEMIES_DIR: String = "res://resources/Enemies/"


func _run() -> void:
	var da: DirAccess = DirAccess.open(ENEMIES_DIR)
	if da == null:
		printerr("BakeEnemyAnimPacks: Cannot open ", ENEMIES_DIR)
		return
	var baked_count: int = 0
	for subdir: String in da.get_directories():
		var full_dir: String = ENEMIES_DIR + subdir
		if EnemyAnimPackLoader.has_pack(full_dir):
			var out: String = EnemyAnimPackLoader.bake_pack(full_dir)
			if not out.is_empty():
				print("Baked: ", out)
				baked_count += 1
	print("BakeEnemyAnimPacks: Baked %d enemy animation pack(s)." % baked_count)
