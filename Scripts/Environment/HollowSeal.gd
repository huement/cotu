extends DungeonInteractable

signal activated

func interact(_player: Node3D) -> void:
	activated.emit()
