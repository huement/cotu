extends SceneTree
## Overwrites only the starter cave.
const GROVE: String = "res://Scenes/GreenGrove.tscn"
const POTIONS: String = "res://Data/Items/Consumables/"

func _initialize() -> void:
	call_deferred("_build")

func _build() -> void:
	var builder: Script = load("res://Scripts/Utilities/CaveFloorBuilder.gd") as Script
	var path: String = builder.call("build_and_save", {
		"name": "GroveCave", "title": "Root Hollow", "seed": 457,
		"grid_size": Vector2i(20, 20), "room_count": 4, "enemy_count": 2,
		"enemies": [{"data": "res://Data/Enemies/EnGroveSlime.tres", "pack": Vector2i(1, 2)}],
		"chests": [
			{"gold": 10, "items": [POTIONS + "PotHp25.tres", POTIONS + "PotMana5.tres"]},
			{"gold": 15, "items": [POTIONS + "PotRevive.tres"]},
		],
		"exit_is_stairs": true, "previous_scene": GROVE, "next_scene": GROVE,
		"previous_arrival": "CaveExitArrival", "next_arrival": "CaveExitArrival",
		"entry_prompt": "Climb back to Green Grove?", "exit_prompt": "Return to Green Grove?",
	})
	quit(1 if path.is_empty() else 0)
