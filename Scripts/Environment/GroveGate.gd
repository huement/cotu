extends StoneGate

const Crafting = preload("res://Scripts/Progression/Crafting.gd")

func is_unlocked() -> bool:
	return Crafting.powered() and super.is_unlocked()

func interact(player: Node3D) -> void:
	if Crafting.powered():
		super.interact(player)
	elif GameState.inventory.get_item_count(Crafting.CELL) > 0:
		SignalBus.nine_choice_requested.emit("grove-unlock", _install)
	elif Crafting.check(GameState.inventory, Crafting.CELL).is_empty():
		SignalBus.nine_speak_requested.emit("grove-ready")
	else:
		SignalBus.nine_speak_requested.emit("grove-gate")

func _install() -> void:
	var bag: Inventory = GameState.inventory
	var cell: ItemData = bag.find_stack(Crafting.CELL)
	if cell == null or Crafting.powered() or not bag.remove_item(cell, 1):
		return
	GameState.set_object_state_flag("GreenGrove", object_id, "powered", true)
	# Installing the cell is a one-time action. Later trips use StoneGate directly.
	if SignalBus.grove_warning_requested.get_connections().is_empty():
		_on_descend_confirmed()
	else:
		SignalBus.grove_warning_requested.emit(_on_descend_confirmed)
