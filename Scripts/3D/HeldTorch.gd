class_name HeldTorch
extends Node3D
## First-person torch: the dungeon wall torch model, scaled down, with a flame in the gem's colour.
## Placed and moved by PlayerTorchController.

@onready var _flame: GPUParticles3D = %Flame as GPUParticles3D


func set_flame_color(color: Color) -> void:
	var mesh: QuadMesh = _flame.draw_pass_1 as QuadMesh
	(mesh.material as StandardMaterial3D).albedo_color = color


## 1 = full flame, lower = a small flame on a torch that is nearly spent.
func set_flame_strength(strength: float) -> void:
	_flame.amount_ratio = strength
	_flame.scale = Vector3.ONE * lerpf(0.4, 1.0, strength)
