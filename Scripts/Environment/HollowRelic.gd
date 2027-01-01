@tool
extends Node3D
## Keep the weathered finish local to these instances, including nested GLB meshes.
@export var finish: Material

func _ready() -> void:
	if finish:
		for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = finish
