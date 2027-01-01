@tool
extends Control
## The original three commands stay in place when either optional action is hidden.
signal craft_requested

const FRAMES: Array[Texture2D] = [
	preload("res://ui/HUD/commands/cmd_bg_three_icon.png"),
	preload("res://ui/HUD/commands/cmd_bg_four_icon.png"),
	preload("res://ui/HUD/commands/cmd_bg_five_icon.png"),
]

@export var show_torch: bool = true:
	set(value):
		show_torch = value
		_layout()
@export var show_craft: bool = true:
	set(value):
		show_craft = value
		_layout()


func _ready() -> void:
	_layout()
	if Engine.is_editor_hint():
		return
	%TorchButton.pressed.connect(_toggle_torch)
	%CraftButton.pressed.connect(craft_requested.emit)


func _layout() -> void:
	if not is_node_ready():
		return
	%TorchButton.visible = show_torch
	%CraftButton.visible = show_craft
	var frame: Texture2D = FRAMES[int(show_torch) + int(show_craft)]
	%ToolbarBackground.texture = frame
	custom_minimum_size = frame.get_size()
	size = custom_minimum_size


func _toggle_torch() -> void:
	var controller: PlayerTorchController = get_tree().get_first_node_in_group(&"player_torch") as PlayerTorchController
	if controller != null:
		controller.toggle()
