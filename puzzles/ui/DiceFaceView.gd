# res://puzzles/ui/DiceFaceView.gd
class_name DiceFaceView
extends Control
## One die drawn procedurally with _draw() (no image assets).
## front == 0: flat top-down face.  front 1..6: a little 3D cube showing the top face
## (`face`) and the front face (`front`), with a blank shaded side.

enum Look { CLASSIC, ICE, RUNE }

const LOOK_BODY: Array[Color] = [Color(0.93, 0.9, 0.82), Color(0.86, 0.95, 1.0), Color(0.16, 0.18, 0.22)]
const LOOK_PIP: Array[Color] = [Color(0.12, 0.09, 0.1), Color(0.08, 0.22, 0.42), Color(0.38, 0.86, 1.0)]
const LOOK_EDGE: Array[Color] = [Color(0.45, 0.4, 0.33), Color(0.45, 0.62, 0.78), Color(0.38, 0.86, 1.0)]

var face: int = 1:
	set(value):
		face = value
		queue_redraw()
var front: int = 0:
	set(value):
		front = value
		queue_redraw()
var look: Look = Look.CLASSIC:
	set(value):
		look = value
		queue_redraw()
## Border tint (alpha 0 = the look's own edge colour). Used for right / wrong flashes.
var highlight: Color = Color(0, 0, 0, 0):
	set(value):
		highlight = value
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(104.0, 104.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if front == 0:
		_draw_flat()
	else:
		_draw_cube()


func _body() -> Color:
	return LOOK_BODY[look]


func _pip() -> Color:
	return LOOK_PIP[look]


func _edge() -> Color:
	return highlight if highlight.a > 0.0 else LOOK_EDGE[look]


func _draw_flat() -> void:
	var s: float = minf(size.x, size.y) - 8.0
	var rect := Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s))
	var box := StyleBoxFlat.new()
	box.bg_color = _body()
	box.border_color = _edge()
	box.set_border_width_all(3 if highlight.a > 0.0 else 2)
	box.set_corner_radius_all(int(s * 0.16))
	box.shadow_color = Color(_edge(), 0.35) if highlight.a > 0.0 else Color(0, 0, 0, 0.5)
	box.shadow_size = 10 if highlight.a > 0.0 else 4
	draw_style_box(box, rect)
	# Pips on a 3x3 grid inside the die.
	var spacing: float = s * 0.27
	var radius: float = s * 0.085
	for p: Vector2 in DicePuzzleMath.pip_positions(face):
		draw_circle(rect.get_center() + p * spacing, radius, _pip())


func _draw_cube() -> void:
	# Oblique projection: front square, top parallelogram above it, side on the right.
	var depth_ratio: float = 0.42
	var s: float = minf(size.x, size.y) / (1.0 + depth_ratio) - 6.0
	var d: float = s * depth_ratio
	var total := Vector2(s + d, s + d)
	var o: Vector2 = (size - total) * 0.5
	var front_tl := Vector2(o.x, o.y + d)
	var front_poly := PackedVector2Array([front_tl, front_tl + Vector2(s, 0), front_tl + Vector2(s, s), front_tl + Vector2(0, s)])
	var top_poly := PackedVector2Array([front_tl, front_tl + Vector2(d, -d), front_tl + Vector2(s + d, -d), front_tl + Vector2(s, 0)])
	var side_poly := PackedVector2Array([front_tl + Vector2(s, 0), front_tl + Vector2(s + d, -d), front_tl + Vector2(s + d, s - d), front_tl + Vector2(s, s)])
	var body: Color = _body()
	draw_colored_polygon(side_poly, body.darkened(0.42))
	draw_colored_polygon(front_poly, body.darkened(0.12))
	draw_colored_polygon(top_poly, body.lightened(0.05))
	var edge: Color = _edge()
	var width: float = 3.0 if highlight.a > 0.0 else 2.0
	for poly: PackedVector2Array in [side_poly, front_poly, top_poly]:
		var closed: PackedVector2Array = poly.duplicate()
		closed.append(poly[0])
		draw_polyline(closed, edge, width, true)

	# Front face pips: plain square mapping.
	_draw_pips_mapped(front, Transform2D(Vector2(s, 0), Vector2(0, s), front_tl))
	# Top face pips: unit square -> parallelogram (far-left corner as origin).
	_draw_pips_mapped(face, Transform2D(Vector2(s, 0), Vector2(-d, d), front_tl + Vector2(d, -d)))


## Draws [param pip_face]'s pips through [param unit_to_screen] (maps the 0..1 square).
func _draw_pips_mapped(pip_face: int, unit_to_screen: Transform2D) -> void:
	draw_set_transform_matrix(unit_to_screen)
	for p: Vector2 in DicePuzzleMath.pip_positions(pip_face):
		draw_circle(Vector2(0.5, 0.5) + p * 0.27, 0.085, _pip())
	draw_set_transform_matrix(Transform2D.IDENTITY)
