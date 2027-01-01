# res://Scripts/Utilities/StoneTrailLayout.gd
class_name StoneTrailLayout
extends RefCounted
## Plans the Stone Trail mountain maze on the 2 m grid: which cells are path, where the caves, the
## gates and the hidden shortcut sit. Pure logic, no scenes (GenerateStoneTrail.gd builds from it).
##
## South (+Z) is the bottom, north (-Z) the top:
##   forest clearing + old camp  ->  lower maze (about 3/4 of the trail)  ->  main cave mouth
##   ... three cave floors ...   ->  plaza  ->  upper maze  ->  boss ground  ->  Gloom Reach gate
## The two mazes never touch. The only other link is `shortcut`: a passage along the west flank from
## the plaza down to the old camp by the start. It is carved here but stays sealed in the level.

const NODE_STEP: int = 7
const LOWER_COLS: int = 9
const LOWER_ROWS: int = 6
const LOWER_ORIGIN: Vector2i = Vector2i(8, 44)
const UPPER_COLS: int = 7
const UPPER_ROWS: int = 3
const UPPER_ORIGIN: Vector2i = Vector2i(14, 11)
const REGION: Rect2i = Rect2i(-16, -12, 98, 124)
const FOREST_Z: int = 84

const START: Vector2i = Vector2i(36, 96)
const CAMP: Vector2i = Vector2i(18, 91)
const PLAZA: Vector2i = Vector2i(9, 30)
const BOSS: Vector2i = Vector2i(50, 2)

var open: Dictionary[Vector2i, bool] = {}
var shortcut: Dictionary[Vector2i, bool] = {}
var chasm: Dictionary[Vector2i, bool] = {}
var nodes_lower: Array[Vector2i] = []
var nodes_upper: Array[Vector2i] = []
var dead_lower: Array[Vector2i] = []
var dead_upper: Array[Vector2i] = []

## Each mouth / gate: the rock cell it fills, the open cell in front of it, and the step back out.
var main_cave: Array[Vector2i] = []
var cave_top: Array[Vector2i] = []
var grottos: Array[Array] = []
var south_gate: Array[Vector2i] = []
var north_gate: Array[Vector2i] = []

var steps_to_cave: int = 0
var steps_plaza_to_boss: int = 0
var steps_shortcut: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func plan(seed_value: int) -> StoneTrailLayout:
	var out := StoneTrailLayout.new()
	return out if out._plan(seed_value) else null


func _plan(seed_value: int) -> bool:
	_rng.seed = seed_value
	var lower_degree: Dictionary[int, int] = {}
	_carve_maze(LOWER_ORIGIN, LOWER_COLS, LOWER_ROWS, 0.16, nodes_lower, lower_degree)
	# Forest clearing, old camp and the path between them.
	_blob(START, 5, 3)
	_blob(CAMP, 3, 2)
	_walk(START + Vector2i(-4, -2), CAMP + Vector2i(2, 0), 2)
	var first: Vector2i = nodes_lower[(LOWER_ROWS - 1) * LOWER_COLS + 4]
	_walk(START + Vector2i(0, -3), first, 2)
	var empty: Dictionary[Vector2i, bool] = {}
	var dist: Dictionary[Vector2i, int] = CaveGenerator.bfs(open, START, empty)

	# The main cave opens off the far end of the top row.
	var best: int = -1
	for i: int in LOWER_COLS:
		var node: Vector2i = nodes_lower[i]
		if int(dist.get(node, -1)) > best:
			best = dist[node]
			main_cave = _mouth(node, Vector2i(0, -1))
	if main_cave.is_empty():
		return false
	steps_to_cave = dist[main_cave[1]]

	for i: int in nodes_lower.size():
		if lower_degree[i] == 1 and _near(nodes_lower[i], main_cave[1]) > 8 and nodes_lower[i] != first:
			dead_lower.append(nodes_lower[i])
	if dead_lower.size() < 6:
		return false

	var upper_degree: Dictionary[int, int] = {}
	_carve_maze(UPPER_ORIGIN, UPPER_COLS, UPPER_ROWS, 0.2, nodes_upper, upper_degree)
	_blob(PLAZA, 3, 2)
	_walk(PLAZA + Vector2i(2, -1), nodes_upper[(UPPER_ROWS - 1) * UPPER_COLS], 2)
	_blob(BOSS, 4, 3)
	_walk(nodes_upper[5], BOSS + Vector2i(0, 2), 2)
	# The way out of the cave faces the plaza from the south.
	cave_top = _mouth(PLAZA, Vector2i(0, 1))
	north_gate = _mouth(BOSS, Vector2i(0, -1))
	south_gate = _mouth(START, Vector2i(0, 1))
	dist = CaveGenerator.bfs(open, PLAZA, empty)
	if dist.has(START) or not dist.has(BOSS):
		return false
	steps_plaza_to_boss = dist[BOSS]
	for i: int in nodes_upper.size():
		if upper_degree[i] == 1 and _near(nodes_upper[i], BOSS) > 9 and _near(nodes_upper[i], PLAZA) > 9:
			dead_upper.append(nodes_upper[i])
	if dead_upper.is_empty():
		return false

	if not _pick_grottos():
		return false
	_carve_shortcut()
	if not _shortcut_is_apart():
		return false
	_pick_chasms()
	var with_shortcut: Dictionary[Vector2i, bool] = open.duplicate()
	with_shortcut.merge(shortcut)
	steps_shortcut = CaveGenerator.bfs(with_shortcut, START, empty).get(PLAZA, -1)
	return steps_shortcut > 0


## Two at the bottom (far from each other), one at the top.
func _pick_grottos() -> bool:
	var best: Array[Array] = []
	var spread: int = -1
	for a: int in dead_lower.size():
		for b: int in range(a + 1, dead_lower.size()):
			var mouth_a: Array[Vector2i] = _any_mouth(dead_lower[a])
			var mouth_b: Array[Vector2i] = _any_mouth(dead_lower[b])
			if mouth_a.is_empty() or mouth_b.is_empty():
				continue
			var apart: int = _near(dead_lower[a], dead_lower[b])
			if apart > spread:
				spread = apart
				best = [mouth_a, mouth_b]
	if best.is_empty():
		return false
	for node: Vector2i in dead_upper:
		var mouth: Array[Vector2i] = _any_mouth(node)
		if not mouth.is_empty():
			best.append(mouth)
			break
	grottos = best
	return grottos.size() == 3


## A mouth faces the camera best when the party walks north into it, so try north first.
func _any_mouth(node: Vector2i) -> Array[Vector2i]:
	for step: Vector2i in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
		var mouth: Array[Vector2i] = _mouth(node, step)
		if not mouth.is_empty():
			return mouth
	return []


## From `from`, walk along `step` to the rock. Returns [rock cell, open cell in front, step] or [].
func _mouth(from: Vector2i, step: Vector2i) -> Array[Vector2i]:
	var stand: Vector2i = from
	while open.has(stand + step):
		stand += step
	var cell: Vector2i = stand + step
	var side := Vector2i(step.y, step.x)
	for depth: int in 3:
		for across: int in range(-1, 2):
			if open.has(cell + step * depth + side * across):
				return []
	return [cell, stand, step]


func _carve_shortcut() -> void:
	# West flank: out of the plaza, down the ledge, in behind the old camp.
	var before: Dictionary[Vector2i, bool] = open.duplicate()
	var stops: Array[Vector2i] = [PLAZA + Vector2i(-3, 0), Vector2i(1, 34), Vector2i(0, 46), Vector2i(2, 58),
		Vector2i(0, 70), Vector2i(2, 82), Vector2i(6, 89), CAMP + Vector2i(-3, 0)]
	for i: int in stops.size() - 1:
		_walk(stops[i], stops[i + 1], 1)
	for cell: Vector2i in open:
		if not before.has(cell):
			shortcut[cell] = true
	open = before


## The sealed passage may only touch the plaza and the camp, never another path.
func _shortcut_is_apart() -> bool:
	for cell: Vector2i in shortcut:
		if _near(cell, PLAZA) <= 6 or _near(cell, CAMP) <= 7:
			continue
		for z: int in range(-2, 3):
			for x: int in range(-2, 3):
				if open.has(cell + Vector2i(x, z)):
					return false
	return true


## Some of the rock between the paths falls away instead of rising, and so does the whole east side.
func _pick_chasms() -> void:
	var solid: Dictionary[Vector2i, bool] = {}
	var keep: Dictionary[Vector2i, bool] = {}
	var mouths: Array[Array] = [main_cave, cave_top, north_gate, south_gate]
	mouths.append_array(grottos)
	for mouth: Array in mouths:
		for z: int in range(-4, 5):
			for x: int in range(-4, 5):
				keep[(mouth[0] as Vector2i) + Vector2i(x, z)] = true
	for z: int in range(REGION.position.y, REGION.end.y):
		for x: int in range(REGION.position.x, REGION.end.x):
			var cell := Vector2i(x, z)
			if not open.has(cell) and not shortcut.has(cell):
				solid[cell] = true
	var seen: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in solid:
		if seen.has(cell):
			continue
		var empty: Dictionary[Vector2i, bool] = {}
		var island: Dictionary[Vector2i, int] = CaveGenerator.bfs(solid, cell, empty)
		var usable: bool = island.size() >= 12 and island.size() < 1200
		for other: Vector2i in island:
			seen[other] = true
			if keep.has(other) or other.y >= FOREST_Z - 2:
				usable = false
		if usable and _rng.randf() < 0.6:
			for other: Vector2i in island:
				chasm[other] = true
	for cell: Vector2i in solid:
		var edge: int = 66 + roundi(2.0 * sin(float(cell.y) * 0.23))
		if cell.x >= edge and cell.y < FOREST_Z - 6 and cell.y > 6 and not keep.has(cell):
			chasm[cell] = true


func _carve_maze(origin: Vector2i, cols: int, rows: int, loop_chance: float, nodes: Array[Vector2i], degree: Dictionary[int, int]) -> void:
	for r: int in rows:
		for c: int in cols:
			nodes.append(origin + Vector2i(c, r) * NODE_STEP + Vector2i(_rng.randi_range(-1, 1), _rng.randi_range(-1, 1)))
			degree[r * cols + c] = 0
	# Depth-first spanning tree: long winding corridors with real dead ends.
	var visited: Dictionary[int, bool] = {}
	var linked: Dictionary[Vector2i, bool] = {}
	var start: int = (rows - 1) * cols + floori(cols / 2.0)
	var stack: Array[int] = [start]
	visited[start] = true
	while not stack.is_empty():
		# Mostly carry on from the newest node; now and then branch from an older one.
		var at: int = stack.size() - 1 if _rng.randf() < 0.82 else _rng.randi_range(0, stack.size() - 1)
		var node: int = stack[at]
		var options: Array[int] = []
		for other: int in _neighbours(node, cols, rows):
			if not visited.has(other):
				options.append(other)
		if options.is_empty():
			stack.remove_at(at)
			continue
		var next: int = options[_rng.randi_range(0, options.size() - 1)]
		visited[next] = true
		linked[Vector2i(mini(node, next), maxi(node, next))] = true
		stack.append(next)
	for node: int in rows * cols:
		for other: int in _neighbours(node, cols, rows):
			if other > node and not linked.has(Vector2i(node, other)) and _rng.randf() < loop_chance:
				linked[Vector2i(node, other)] = true
	for link: Vector2i in linked:
		degree[link.x] += 1
		degree[link.y] += 1
		var a: Vector2i = nodes[link.x]
		var b: Vector2i = nodes[link.y]
		var bend: int = _rng.randi_range(-2, 2)
		var mid: Vector2i = (a + b) / 2 + (Vector2i(0, bend) if absi(a.x - b.x) > absi(a.y - b.y) else Vector2i(bend, 0))
		var width: int = 1 if _rng.randf() < 0.35 else 2
		_walk(a, mid, width)
		_walk(mid, b, width)
	for i: int in nodes.size():
		if degree[i] >= 3 or _rng.randf() < 0.4:
			_blob(nodes[i], 1, 1)


static func _neighbours(node: int, cols: int, rows: int) -> Array[int]:
	var out: Array[int] = []
	var c: int = node % cols
	var r: int = floori(float(node) / cols)
	if c > 0: out.append(node - 1)
	if c < cols - 1: out.append(node + 1)
	if r > 0: out.append(node - cols)
	if r < rows - 1: out.append(node + cols)
	return out


## Staircase walk: turns often, never doubles back.
func _walk(from: Vector2i, to: Vector2i, width: int) -> void:
	var p: Vector2i = from
	while true:
		open[p] = true
		if width > 1:
			open[p + Vector2i(1, 0)] = true
			open[p + Vector2i(0, 1)] = true
		if p == to:
			return
		var d: Vector2i = to - p
		if d.x != 0 and (d.y == 0 or _rng.randf() < float(absi(d.x)) / float(absi(d.x) + absi(d.y))):
			p.x += signi(d.x)
		else:
			p.y += signi(d.y)


func _blob(center: Vector2i, rx: int, rz: int) -> void:
	for z: int in range(-rz, rz + 1):
		for x: int in range(-rx, rx + 1):
			var round_off: float = pow(float(x) / (rx + 0.5), 2.0) + pow(float(z) / (rz + 0.5), 2.0)
			if rx <= 1 or round_off <= 1.15:
				open[center + Vector2i(x, z)] = true


static func _near(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## For looking at a plan in the console.
func sketch() -> String:
	var marks: Dictionary[Vector2i, String] = {START: "S", CAMP: "C", PLAZA: "P", BOSS: "B", main_cave[0]: "M", cave_top[0]: "T", south_gate[0]: "F", north_gate[0]: "G"}
	for g: Array in grottos:
		marks[g[0]] = "o"
	var out: String = ""
	for z: int in range(-3, 102):
		for x: int in range(-8, 74):
			var cell := Vector2i(x, z)
			out += str(marks.get(cell, "." if open.has(cell) else ("s" if shortcut.has(cell) else ("~" if chasm.has(cell) else "#"))))
		out += "\n"
	return out
