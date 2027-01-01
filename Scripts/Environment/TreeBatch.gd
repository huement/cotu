@tool
# res://Scripts/Environment/TreeBatch.gd
class_name TreeBatch
extends MultiMeshInstance3D
## Many copies of one tree in one draw call, built from a saved list of poses.
## (A MultiMesh resource saved by a headless generator loses its transforms, so they live here.)

@export var tree: Mesh
@export var poses: Array[Transform3D] = []


func _ready() -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = tree
	batch.instance_count = poses.size()
	for i: int in poses.size():
		batch.set_instance_transform(i, poses[i])
	multimesh = batch
