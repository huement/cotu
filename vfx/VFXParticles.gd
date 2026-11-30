# res://vfx/VFXParticles.gd
class_name VFXParticles
extends RefCounted
## Particle helpers for the effect scenes. Effect scenes author GPUParticles2D / GPUParticles3D
## (supported by the GL Compatibility renderer since Godot 4.2); when the CPU path is selected
## they are converted in place to CPUParticles2D / CPUParticles3D via convert_from_particles().

enum Mode { AUTO, GPU, CPU, OFF }

## ProjectSettings switch to force CPU particles everywhere (e.g. weak GLES3 drivers).
const SETTING_CPU_PARTICLES: String = "shards/vfx/cpu_particles"


## Pure decision used by AUTO: CPU when forced by the setting or on the web export.
static func should_use_cpu(mode: Mode, force_cpu_setting: bool, is_web: bool) -> bool:
	match mode:
		Mode.CPU:
			return true
		Mode.GPU, Mode.OFF:
			return false
		_:
			return force_cpu_setting or is_web


static func resolve_cpu(mode: Mode) -> bool:
	var forced: bool = bool(ProjectSettings.get_setting(SETTING_CPU_PARTICLES, false))
	return should_use_cpu(mode, forced, OS.has_feature("web"))


static func is_particles(n: Node) -> bool:
	return n is GPUParticles2D or n is GPUParticles3D or n is CPUParticles2D or n is CPUParticles3D


## Direct particle children of `root` (GPU or CPU, 2D or 3D).
static func collect(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	for c: Node in root.get_children():
		if is_particles(c):
			out.append(c)
	return out


## Prepares an effect's particles for `mode`: OFF frees them, CPU converts GPU nodes in place.
## Returns the particle nodes to drive.
static func prepare(root: Node, mode: Mode) -> Array[Node]:
	var nodes: Array[Node] = collect(root)
	if mode == Mode.OFF:
		for n: Node in nodes:
			n.queue_free()
		return []
	if not resolve_cpu(mode):
		for n: Node in nodes:
			n.set(&"emitting", false)
		return nodes
	var result: Array[Node] = []
	for n: Node in nodes:
		var cpu: Node = _to_cpu(n)
		result.append(cpu)
	return result


static func _to_cpu(n: Node) -> Node:
	var cpu: Node = null
	if n is GPUParticles2D:
		var c2: CPUParticles2D = CPUParticles2D.new()
		c2.convert_from_particles(n)
		c2.material = (n as GPUParticles2D).material
		cpu = c2
	elif n is GPUParticles3D:
		var c3: CPUParticles3D = CPUParticles3D.new()
		c3.convert_from_particles(n)
		cpu = c3
	else:
		n.set(&"emitting", false)
		return n
	cpu.name = n.name
	cpu.set(&"emitting", false)
	var parent: Node = n.get_parent()
	var idx: int = n.get_index()
	parent.remove_child(n)
	n.free()
	parent.add_child(cpu)
	parent.move_child(cpu, idx)
	return cpu


static func start(nodes: Array[Node]) -> void:
	for n: Node in nodes:
		if is_instance_valid(n):
			n.set(&"emitting", true)
			n.call(&"restart")


static func stop(nodes: Array[Node]) -> void:
	for n: Node in nodes:
		if is_instance_valid(n):
			n.set(&"emitting", false)


## Longest particle lifetime (seconds) so the effect can wait for its last particle.
static func max_lifetime(nodes: Array[Node]) -> float:
	var m: float = 0.0
	for n: Node in nodes:
		if is_instance_valid(n):
			m = maxf(m, float(n.get(&"lifetime")))
	return m


## 2D only: tint particles toward `c` (alpha 0 = leave as authored).
static func tint_2d(nodes: Array[Node], c: Color) -> void:
	for n: Node in nodes:
		if n is CanvasItem:
			(n as CanvasItem).modulate = Color.WHITE if c.a <= 0.0 else c.lerp(Color.WHITE, 0.35)
