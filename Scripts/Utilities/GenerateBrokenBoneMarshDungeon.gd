# res://Scripts/Utilities/GenerateBrokenBoneMarshDungeon.gd
@tool
extends EditorScript
## Builds the Broken Bone Marsh dungeon ("the Bone Den") - one floor under the marsh's west bank:
##
##   BrokenBoneMarsh CryptHole_Den -> BrokenBoneMarshDungeon (SpawnPoint)
##       ... level 3-4 marsh enemies + two ghost haunts
##       ... boss chamber: the Beast King (sheet level 7, x1.2 boss stats - a bit harder than the
##           one on the marsh bridge) flanked by two level-4 Feral Beasts.
##           Beat it: the Arcanum Shard "brokenbonemarsh_dungeon" appears where it stood, the west
##           wall sinks (reward room: a full Bone armor set for the party), and the north gate
##           leads back up to the marsh (DungeonExitArrival).
##   The entry stairs lead back up to the marsh (DungeonExitArrival).
##
## Use: open this script -> File -> Run (Ctrl/Cmd+Shift+X). Re-running overwrites the floor
## (the shard is rebuilt with it). Don't like the layout? Change "seed" and run again.
## Headless: godot --path . --headless -s res://Scripts/Utilities/BuildBrokenBoneMarshDungeon.gd
##
## Difficulty knobs (per enemy type): "pack" = how many in the fight, "level" = level of that
## placement (0 / missing = the sheet's level), "multiplier" = stat_multiplier.
## Boss: "level" 0 keeps every sheet level (Beast King 7, Feral Beast 4); "boss_stat_multiplier"
## scales the Beast King only. Boss chamber loot / exit come from Data/Lore/Bosses.csv row BOSS_ID.

const SAVE_DIR: String = "res://Scenes/Dungeons"
const BOSS_ID: int = 14

const ROOMS: Array[String] = [
	"res://Scenes/Dungeons/Parts/SmallRoom.tscn",
	"res://Scenes/Dungeons/Parts/WideRoom.tscn",
	"res://Scenes/Dungeons/Parts/LargeRoom.tscn",
	"res://Scenes/Dungeons/Parts/CornerRoom.tscn",
]
const ROOM_WEIGHTS: Array[int] = [2, 3, 3, 2]

## Shard in the boss chamber (ShardLedger.CATALOG row "brokenbonemarsh_dungeon").
const SHARD_SCENE: String = "res://Scenes/Objects/ArcanumShard.tscn"
const SHARD_ID: String = "brokenbonemarsh_dungeon"
const SHARD_PLACE: String = "Broken Bone Marsh Dungeon"

const POT_HP25: String = "res://Data/Items/Consumables/PotHp25.tres"
const POT_HP50: String = "res://Data/Items/Consumables/PotHp50.tres"
const POT_MANA25: String = "res://Data/Items/Consumables/PotMana25.tres"
const POT_MANA50: String = "res://Data/Items/Consumables/PotMana50.tres"
const POT_REVIVE: String = "res://Data/Items/Consumables/PotRevive.tres"
const POT_CATNIP: String = "res://Data/Items/Consumables/PotCatnip.tres"
const POT_GROUP25: String = "res://Data/Items/Consumables/PotGroupHp25.tres"
const PARTY_GEAR: String = "res://Data/Items/Loot/TokenPartyGear.tres"

const EN_BEAST: String = "res://Data/Enemies/EnBeast.tres"            # Feral Beast, level 4
const EN_STALKER: String = "res://Data/Enemies/EnMarshStalker.tres"   # Marsh Stalker, level 4
const EN_GUARD: String = "res://Data/Enemies/EnZombieGuard.tres"      # Corrupted Guard, level 4
const EN_SAVAGE: String = "res://Data/Enemies/EnZombieSavage.tres"    # Savage Corrupted, level 3
const EN_OCULAT: String = "res://Data/Enemies/EnOculatStriker.tres"   # Oculat Striker, level 3
const EN_BEAST_KING: String = "res://Data/Enemies/EnBeastKing.tres"   # Beast King, level 7

## Ghosts: between Fero Shaw (x0.6, level 1) and Vero Wood (x0.75, level 2).
const GHOST: Dictionary = {
	"data": "res://Data/Enemies/EnGhost.tres",
	"multiplier": 0.7,
	"level": 1,
	"haunt_radius": 15,
}

const FLOOR: Dictionary = {
	"name": "BrokenBoneMarshDungeon",
	"title": "Broken Bone\nDen",
	"seed": 157,
	"room_count": 8,
	"enemy_count": 7,
	"enemies": [
		{"data": EN_BEAST, "pack": 2, "level": 4, "multiplier": 1.0},
		{"data": EN_SAVAGE, "pack": 2, "level": 3, "multiplier": 1.0},
		{"data": EN_STALKER, "pack": 1, "level": 4, "multiplier": 1.0},
		{"data": EN_OCULAT, "pack": 2, "level": 3, "multiplier": 1.0},
		{"data": EN_GUARD, "pack": 2, "level": 4, "multiplier": 1.0},
	],
	"ghost_count": 2,
	"ghost": GHOST,
	"chests": [
		{"gold": 120, "items": [POT_HP50, POT_HP25, POT_MANA25]},
		{"gold": 150, "items": [PARTY_GEAR, POT_CATNIP]},
		{"gold": 180, "items": [POT_REVIVE, POT_GROUP25, POT_MANA50]},
	],
	"has_boss": true,
	"boss_id": BOSS_ID,
	## The Beast King with two Feral Beasts. level 0 = each keeps its sheet level (7 / 4);
	## boss_stat_multiplier 1.2 on the King only: ~580 HP / ~55 battle attack
	## (the marsh-bridge Beast King is ~484 HP / ~46).
	"boss_enemy": {
		"data": EN_BEAST_KING,
		"minion_data": EN_BEAST,
		"minion_count": 2,
		"level": 0,
		"multiplier": 1.0,
		"boss_stat_multiplier": 1.2,
		"model_scale_multiplier": 1.6,
	},
	"previous_scene": "res://Scenes/BrokenBoneMarsh.tscn",
	"previous_arrival": "DungeonExitArrival",
	"entry_prompt": "Climb back up into the marsh?",
}


## Builds the floor. Returns saved paths, or an empty array on failure.
## Callable from the editor (_run) or a headless SceneTree runner.
static func build_all() -> Array[String]:
	var cfg: Dictionary = FLOOR.duplicate(true)
	cfg["save_dir"] = SAVE_DIR
	cfg["room_scenes"] = ROOMS
	cfg["room_weights"] = ROOM_WEIGHTS
	cfg["inject"] = _add_boss_shard
	var path: String = DungeonFloorBuilder.build_and_save(cfg)
	if path.is_empty():
		push_error("GenerateBrokenBoneMarshDungeon: %s failed - see errors above." % cfg["name"])
		return []
	var saved: Array[String] = [path]
	return saved


## Puts the Arcanum Shard in the boss chamber. It stays hidden until the boss is beaten, then
## appears where the boss stood (ArcanumShard.boss / appear_at_boss).
static func _add_boss_shard(root: Node3D, _layout: Variant) -> void:
	var shard_scene: PackedScene = load(SHARD_SCENE) as PackedScene
	if shard_scene == null:
		push_error("GenerateBrokenBoneMarshDungeon: could not load %s." % SHARD_SCENE)
		return
	var shard: Node3D = shard_scene.instantiate() as Node3D
	shard.name = "ArcanumShard"
	shard.set("shard_id", SHARD_ID)
	shard.set("level_name", SHARD_PLACE)
	var spawn: Node3D = root.get_node_or_null("BossSpawn") as Node3D
	if spawn != null:
		shard.position = Vector3(spawn.position.x, 0.0, spawn.position.z)
	var boss: Node = root.find_child("Boss", true, false)
	if boss != null:
		# Boss-only multiplier (also set by DungeonFloorBuilder; set here too, like Gloom Reach).
		var boss_cfg: Dictionary = FLOOR.get("boss_enemy", {})
		if "boss_stat_multiplier" in boss:
			boss.set("boss_stat_multiplier", float(boss_cfg.get("boss_stat_multiplier", 1.0)))
		# Path from the shard (a child of root) to the boss: "../<path from root>".
		var parts: PackedStringArray = []
		var node: Node = boss
		while node != null and node != root:
			parts.insert(0, String(node.name))
			node = node.get_parent()
		shard.set("boss", NodePath("../" + "/".join(parts)))
	else:
		push_warning("GenerateBrokenBoneMarshDungeon: no Boss found - the shard will just be lying there.")
	root.add_child(shard)


func _run() -> void:
	var saved: Array[String] = build_all()
	if saved.is_empty():
		return

	EditorInterface.get_resource_filesystem().scan()
	for path: String in saved:
		if EditorInterface.get_open_scenes().has(path):
			EditorInterface.reload_scene_from_path(path)
	EditorInterface.open_scene_from_path(saved[0])
	print("GenerateBrokenBoneMarshDungeon: built %s." % ", ".join(saved))
