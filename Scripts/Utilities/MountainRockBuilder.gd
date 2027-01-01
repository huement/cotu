# res://Scripts/Utilities/MountainRockBuilder.gd
class_name MountainRockBuilder
extends RefCounted
## Turns a set of open 2 m floor cells into mountain: everything that is not floor becomes rock that
## climbs steeply from the edge of the path, or (for "chasm" cells) drops away into the mist.
## Pure mesh code, no scene access. Used by GenerateStoneTrail.gd; drawn with MountainRock.gdshader.
##
## The surface is a height field with one vertex per metre. Vertices that touch a floor cell stay on
## the floor, so the rock can never poke into a cell the party can stand on.

const CELL: int = 2
const CHUNK_M: int = 32
const DIAGONAL: float = 1.4142

## Cells covered, in floor cells.
var region: Rect2i = Rect2i()
var open: Dictionary[Vector2i, bool] = {}
var chasm: Dictionary[Vector2i, bool] = {}
## Wall height in metres at a world position (x, z). Set before build().
var wall_height: Callable = Callable()
var noise_seed: int = 1

var _w: int = 0
var _h: int = 0
var _points: PackedVector3Array = PackedVector3Array()
var _noise: FastNoiseLite = FastNoiseLite.new()


func prepare() -> void:
	_w = region.size.x * CELL + 1
	_h = region.size.y * CELL + 1
	_noise.seed = noise_seed
	_noise.frequency = 0.11
	_noise.fractal_octaves = 3
	var dist: PackedFloat32Array = _distances()
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed + 7
	_points.resize(_w * _h)
	for z: int in _h:
		for x: int in _w:
			var i: int = z * _w + x
			var wx: float = float(region.position.x * CELL + x)
			var wz: float = float(region.position.y * CELL + z)
			var d: float = dist[i]
			var jx: float = rng.randf_range(-1.0, 1.0)
			var jz: float = rng.randf_range(-1.0, 1.0)
			if d <= 0.0:
				_points[i] = Vector3(wx, -0.04, wz)
				continue
			var n: float = _noise.get_noise_2d(wx, wz)
			var y: float = 0.0
			if _vertex_in_chasm(x, z):
				y = -minf(26.0, 2.6 * d + 0.35 * d * d) + n * 1.6
			else:
				var tall: float = float(wall_height.call(Vector2(wx, wz)))
				var ramp: float = 0.6 if d < 1.2 else (0.86 if d < 2.2 else 1.0)
				y = tall * ramp * (1.0 + n * 0.55) + maxf(0.0, d - 3.0) * 0.55 * minf(1.0, tall / 4.0)
				y = maxf(0.25, y)
			var loose: float = 0.14 if d < 1.2 else 0.34
			_points[i] = Vector3(wx + jx * loose, y, wz + jz * loose)


## Ground or rock height at a world position, for standing props on ledges.
func height_at(world: Vector2) -> float:
	var x: int = clampi(roundi(world.x) - region.position.x * CELL, 0, _w - 1)
	var z: int = clampi(roundi(world.y) - region.position.y * CELL, 0, _h - 1)
	return _points[z * _w + x].y


## Meshes by chunk key. `filter` (Vector2i cell -> bool) limits which cells are drawn.
func build(filter: Callable = Callable()) -> Dictionary[Vector2i, ArrayMesh]:
	var tools: Dictionary[Vector2i, PackedVector3Array] = {}
	for cz: int in range(region.position.y, region.end.y):
		for cx: int in range(region.position.x, region.end.x):
			var cell := Vector2i(cx, cz)
			if open.has(cell) or (filter.is_valid() and not bool(filter.call(cell))):
				continue
			var key := Vector2i(floori(float(cx * CELL) / CHUNK_M), floori(float(cz * CELL) / CHUNK_M))
			var verts: PackedVector3Array = tools.get(key, PackedVector3Array())
			for qz: int in CELL:
				for qx: int in CELL:
					_add_quad(verts, (cx - region.position.x) * CELL + qx, (cz - region.position.y) * CELL + qz)
			tools[key] = verts
	var out: Dictionary[Vector2i, ArrayMesh] = {}
	for key: Vector2i in tools:
		out[key] = mesh_from(tools[key])
	return out


## Upright walls on every floor edge: they stop sight lines and steps, also across a chasm.
func edge_collider(filter: Callable = Callable()) -> ConcavePolygonShape3D:
	var faces: PackedVector3Array = PackedVector3Array()
	for cell: Vector2i in open:
		for step: Vector2i in CaveGenerator.DIRS:
			var other: Vector2i = cell + step
			if open.has(other) or (filter.is_valid() and not bool(filter.call(other))):
				continue
			var mid := Vector3(cell.x * 2.0 + 1.0 + step.x * 1.1, 0.0, cell.y * 2.0 + 1.0 + step.y * 1.1)
			var side := Vector3(float(step.y), 0.0, float(step.x)) * 1.1
			var a: Vector3 = mid - side
			var b: Vector3 = mid + side
			var up := Vector3(0.0, 4.5, 0.0)
			faces.append_array([a, b, b + up, a, b + up, a + up])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	return shape


## Shares vertices and lets the shader work out the facets, which keeps the file small.
static func mesh_from(triangles: PackedVector3Array) -> ArrayMesh:
	var index_of: Dictionary[Vector3, int] = {}
	var verts: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for v: Vector3 in triangles:
		if not index_of.has(v):
			index_of[v] = verts.size()
			verts.append(v)
		indices.append(index_of[v])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_quad(verts: PackedVector3Array, x: int, z: int) -> void:
	var a: Vector3 = _points[z * _w + x]
	var b: Vector3 = _points[z * _w + x + 1]
	var c: Vector3 = _points[(z + 1) * _w + x + 1]
	var d: Vector3 = _points[(z + 1) * _w + x]
	# Split along the flatter diagonal; gives ridges instead of a saw-tooth.
	if absf(a.y - c.y) < absf(b.y - d.y):
		verts.append_array([a, b, c, a, c, d])
	else:
		verts.append_array([a, b, d, b, c, d])


func _vertex_in_chasm(x: int, z: int) -> bool:
	# A vertex belongs to the chasm when every cell around it does, or when it only meets floor and chasm.
	var found: bool = false
	for oz: int in [-1, 0]:
		for ox: int in [-1, 0]:
			var cell := Vector2i(floori(float(x + ox) / CELL), floori(float(z + oz) / CELL)) + region.position
			if chasm.has(cell):
				found = true
			elif not open.has(cell) and region.has_point(cell):
				return false
	return found


## Distance in metres from each vertex to the nearest floor cell (two-pass chamfer).
func _distances() -> PackedFloat32Array:
	var dist: PackedFloat32Array = PackedFloat32Array()
	dist.resize(_w * _h)
	dist.fill(999.0)
	for cell: Vector2i in open:
		if not region.has_point(cell):
			continue
		var bx: int = (cell.x - region.position.x) * CELL
		var bz: int = (cell.y - region.position.y) * CELL
		for z: int in range(bz, bz + CELL + 1):
			for x: int in range(bx, bx + CELL + 1):
				dist[z * _w + x] = 0.0
	for z: int in _h:
		for x: int in _w:
			var i: int = z * _w + x
			var v: float = dist[i]
			if x > 0: v = minf(v, dist[i - 1] + 1.0)
			if z > 0: v = minf(v, dist[i - _w] + 1.0)
			if x > 0 and z > 0: v = minf(v, dist[i - _w - 1] + DIAGONAL)
			if x < _w - 1 and z > 0: v = minf(v, dist[i - _w + 1] + DIAGONAL)
			dist[i] = v
	for z: int in range(_h - 1, -1, -1):
		for x: int in range(_w - 1, -1, -1):
			var i: int = z * _w + x
			var v: float = dist[i]
			if x < _w - 1: v = minf(v, dist[i + 1] + 1.0)
			if z < _h - 1: v = minf(v, dist[i + _w] + 1.0)
			if x < _w - 1 and z < _h - 1: v = minf(v, dist[i + _w + 1] + DIAGONAL)
			if x > 0 and z < _h - 1: v = minf(v, dist[i + _w - 1] + DIAGONAL)
			dist[i] = v
	return dist
