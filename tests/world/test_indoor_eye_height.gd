extends GutTest
## Every cave and dungeon map sets its own camera height on its root node. Without it the player
## falls back to the 2.5 in Player.tscn and nearly sees over the walls (Root Hollow had this).

const DIRS: Array[String] = ["res://Scenes/Caves/", "res://Scenes/Dungeons/"]
## Battle rooms only borrow the party's view from the map it stands in, so that map's height counts.
const BATTLE_ROOMS: Array[String] = ["CaveBattle.tscn", "DungeonBattle.tscn"]
const MAX_EYE_HEIGHT: float = 1.5


func test_every_indoor_map_keeps_the_eye_below_the_walls() -> void:
	var checked: int = 0
	for dir: String in DIRS:
		for file: String in DirAccess.get_files_at(dir):
			if file.get_extension() != "tscn" or file in BATTLE_ROOMS:
				continue
			var height: float = _root_eye_height(dir + file)
			assert_between(height, 0.5, MAX_EYE_HEIGHT, "%s root eye_height" % file)
			checked += 1
	assert_gt(checked, 20, "found the indoor maps")


## Reads the root node's text in the scene file (the first [node] block), so no level has to load.
func _root_eye_height(path: String) -> float:
	var text: String = FileAccess.get_file_as_string(path)
	var start: int = text.find("[node ")
	var block: String = text.substr(start, text.find("\n[", start) - start)
	var key: String = "metadata/eye_height = "
	var at: int = block.find(key)
	return block.substr(at + key.length()).get_slice("\n", 0).to_float() if at >= 0 else -1.0
