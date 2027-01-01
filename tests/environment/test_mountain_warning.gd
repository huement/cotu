extends GutTest

const WARNING: PackedScene = preload("res://cutscenes/lore/MountainWarning.tscn")
const FOREST: PackedScene = preload("res://cutscenes/lore/GroveWarning.tscn")
const WarningPlayer: GDScript = preload("res://Scripts/Cutscenes/GroveWarning.gd")

var _finished: int = 0


func _on_finished() -> void:
	_finished += 1


func test_summit_plays_alone_and_cancel_restores_exploration() -> void:
	var forest: WarningPlayer = autofree(FOREST.instantiate()) as WarningPlayer
	var summit: WarningPlayer = autofree(WARNING.instantiate()) as WarningPlayer
	add_child(forest)
	add_child(summit)
	var before: bool = get_tree().paused
	SignalBus.mountain_warning_requested.emit(_on_finished)
	assert_true(summit.visible)
	assert_false(forest.visible)
	assert_true(get_tree().paused)
	summit._process(2.0)
	assert_false(summit.has_node("Footfall"))
	assert_gt(summit._summit_pose(1, .1).z, summit._summit_pose(1, .3).z)
	summit._process(25.0)
	assert_eq(summit._shot, 7)
	assert_eq(WarningPlayer.SUMMIT_LINES[7], "END\nYOU")
	var pose: Vector3 = summit._summit_pose(7, .5)
	assert_lt(pose.x + pose.z * .5, .5)
	var cancel: InputEventAction = InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	summit._input(cancel)
	assert_false(summit.visible)
	assert_eq(get_tree().paused, before)
	assert_eq(_finished, 1)
