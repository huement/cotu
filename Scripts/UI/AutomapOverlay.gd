# res://Scripts/UI/AutomapOverlay.gd
class_name AutomapOverlay
extends Control
## Renders Fog-of-War and discovered door/entrance markers over the 150x150 top-down minimap,
## and provides a toggleable Full-Floor Automap modal (press M or double-click the minimap).

const MapExplorationLedgerScript := preload("res://Scripts/Progression/MapExplorationLedger.gd")
const MINIMAP_WORLD_SIZE: float = 15.0 ## Matches MinimapCamera orthographic size
const TILE_WORLD_SIZE: float = 2.0
const FOG_COLOR: Color = Color(0.02, 0.04, 0.06, 1.0)
const FOG_GRID_COLOR: Color = Color(0.0, 0.45, 0.38, 0.16)

const Terrain = preload("res://Scripts/UI/AutomapTerrain.gd")
const COLORS: Dictionary = {
	"STAIRS": Color("a7d8ff"), "CAVE": Color("ff9942"), "DUNGEON": Color("c28aff"),
	"GATE": Color("c5cbd0"), "SECRET": Color("ff4558"), "DOOR": Color("bdd3d4"),
	"FIRE": Color("ff7533"), "PIN": Color("ffda48"), "PLAYER": Color("74ff97"),
	"floor": Color("245756"), "tree": Color("20764e"), "water": Color("145f9e"),
	"wall": Color("586778"), "path": Color("998355"),
}
const INK: Color = Color("050d15")
const MINT: Color = Color("57f5d3")
var _terrain: Terrain = Terrain.new()
var _pin: Dictionary = {}
var _origin: Vector2
var _scale: float = 1.0
var _zoom: float = 1.0
var _pan: Vector2
var _press: Vector2
var _dragging: bool = false
var _moved: bool = false
var _status: Label
var _clear: Button
var _blink: float = 0.0
var _bright: bool = true
var _sources: Array[Node3D] = []
var _source_map: Node3D

var _player: Node3D = null
var _map_manager: MapManager = null
var _current_map_id: String = ""
var _last_cell: Vector2i = Vector2i(-9999, -9999)
var _cached_doors: Array[Dictionary] = []

# Full-floor map modal
var _full_map_layer: CanvasLayer = null
var _full_map_canvas: Control = null
var _full_map_title: Label = null
var _is_full_map_open: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	tooltip_text = "Double-click or press M for the area map"
	_build_full_map_modal()
	SignalBus.party_moved.connect(_on_party_moved)
	SignalBus.map_landmark_revealed.connect(_refresh_landmarks)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# The viewport and decorative HUD controls can intercept GUI clicks.
	if event is InputEventMouseButton and not _is_full_map_open:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT and (event.double_click or MobileUI.is_wanted()):
			var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
			if Rect2(Vector2.ZERO, size).has_point(point):
				open_full_map()
				if _is_full_map_open:
					get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if _is_full_map_open:
		match event.keycode:
			KEY_M, KEY_ESCAPE: close_full_map()
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: _change_zoom(1.3)
			KEY_MINUS, KEY_KP_SUBTRACT: _change_zoom(1.0 / 1.3)
			KEY_HOME: _fit()
			KEY_DELETE: _clear_pin()
			KEY_UP: _pan.y += 40
			KEY_DOWN: _pan.y -= 40
			KEY_LEFT: _pan.x += 40
			KEY_RIGHT: _pan.x -= 40
		get_viewport().set_input_as_handled()
		_full_map_canvas.queue_redraw()
	elif event.keycode == KEY_M and not get_tree().paused and not KeyboardModal.is_any_open():
		open_full_map()
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if _is_full_map_open:
		get_tree().paused = false


func _process(delta: float) -> void:
	if _is_full_map_open:
		_blink += delta
		if _blink >= 0.45:
			_blink = 0.0
			_bright = not _bright
			_full_map_canvas.queue_redraw()
		return
	if not is_visible_in_tree():
		return
	_resolve_refs()
	if not is_instance_valid(_player):
		return
	var map_id: String = _get_map_id()
	var cell: Vector2i = _get_player_cell()
	if map_id != _current_map_id or cell != _last_cell or (is_instance_valid(_map_manager) and _source_map != _map_manager.active_map_instance):
		_current_map_id = map_id
		_last_cell = cell
		_update_exploration(map_id, cell)
	queue_redraw()


func _on_party_moved(_grid_pos: Vector3i, _facing: Variant) -> void:
	_resolve_refs()
	if not is_instance_valid(_player):
		return
	var map_id: String = _get_map_id()
	var cell: Vector2i = _get_player_cell()
	_current_map_id = map_id
	_last_cell = cell
	_update_exploration(map_id, cell)
	queue_redraw()


func _resolve_refs() -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
	if not is_instance_valid(_map_manager):
		_map_manager = get_tree().root.find_child("MapManager", true, false) as MapManager


func _get_map_id() -> String:
	if is_instance_valid(_map_manager) and is_instance_valid(_map_manager.active_map_instance):
		return str(_map_manager.active_map_instance.name)
	return ""


func _get_player_cell() -> Vector2i:
	if is_instance_valid(_player) and "current_grid_pos" in _player:
		return _player.get("current_grid_pos") as Vector2i
	if is_instance_valid(_map_manager) and _map_manager.has_method(&"world_to_grid") and is_instance_valid(_player):
		var c3: Vector3i = _map_manager.call(&"world_to_grid", _player.global_position) as Vector3i
		return Vector2i(c3.x, c3.z)
	return Vector2i.ZERO


func _sight_radius() -> int:
	if is_instance_valid(_map_manager):
		var mt: String = _map_manager.get_current_map_type().to_lower()
		if mt in ["dungeon", "cave"] or "cave" in _current_map_id.to_lower():
			return 2
	return 3


func _update_exploration(map_id: String, cell: Vector2i) -> void:
	if not is_instance_valid(GameState) or map_id.is_empty():
		return
	var radius: int = _sight_radius()
	MapExplorationLedgerScript.reveal_around(GameState.environment_states, map_id, cell, radius)
	_refresh_landmarks()


func _collect_sources(node: Node) -> void:
	if node is Node3D and (node is SecretWall or not _classify_door_node(node).is_empty()):
		_sources.append(node as Node3D)
	for child: Node in node.get_children():
		_collect_sources(child)


func _refresh_landmarks() -> void:
	if _current_map_id.is_empty() or _get_map_id() != _current_map_id:
		return
	if _source_map != _map_manager.active_map_instance:
		_sources.clear()
		_source_map = _map_manager.active_map_instance
		_collect_sources(_source_map)
	var state: Dictionary = GameState.environment_states
	var hidden: Dictionary = {}
	for source: Node3D in _sources:
		if not is_instance_valid(source):
			continue
		var grid: Vector3i = _map_manager.world_to_grid(source.global_position)
		var cell: Vector2i = Vector2i(grid.x, grid.z)
		var info: Dictionary = _classify_door_node(source)
		if info.is_empty() or not source.is_visible_in_tree():
			hidden[cell] = true
			continue
		# Explicit discoveries can be at the far edge of the search radius.
		if source is SecretWall or (source is CryptHole and source.object_id == "root_hollow" and GameState.get_object_state(_current_map_id, "CaveTrail").get("found", false)):
			MapExplorationLedgerScript.reveal_around(state, _current_map_id, cell, 0)
		if MapExplorationLedgerScript.is_visited(state, _current_map_id, cell):
			MapExplorationLedgerScript.record_door(state, _current_map_id, cell, info.kind, info.label)
	_cached_doors.clear()
	for door: Dictionary in MapExplorationLedgerScript.get_doors(state, _current_map_id):
		var cell: Vector2i = _coord(door)
		if not hidden.has(cell) and MapExplorationLedgerScript.is_visited(state, _current_map_id, cell):
			_cached_doors.append(door)
	_pin = MapExplorationLedgerScript.waypoint(state, _current_map_id)
	queue_redraw()


static func _coord(data: Dictionary) -> Vector2i:
	return Vector2i(int(data.x), int(data.z))


## Classifies door/entrance/gate/stairs/revealed-secret nodes (explicitly excludes chests).
func _classify_door_node(node: Node) -> Dictionary:
	if node.is_in_group(&"campfires") and not ("is_player_placed" in node and node.get("is_player_placed")):
		return {"kind": "FIRE", "label": "Campfire"}
	if node is DungeonChest:
		return {}
	if node is SecretWall:
		if bool(node.get("is_revealed")):
			return { "kind": "SECRET", "label": "West Thicket" if node.get("object_id") == "grove_west_thicket" else "Secret Passage" }
		return {}
	if node is DungeonStairs:
		return { "kind": "STAIRS", "label": "Stairs" }
	if node is CryptHole:
		if node.get("object_id") == "root_hollow":
			return {"kind": "CAVE", "label": "Root Hollow"}
		if "cave" in str(node.get("target_dungeon_scene")).to_lower():
			return {"kind": "CAVE", "label": "Cave Entrance"}
		return { "kind": "DUNGEON", "label": "Dungeon Entrance" }
	if node is StoneGate:
		var target: String = node.target_dungeon_scene.get_file().get_basename().capitalize()
		return {"kind": "GATE", "label": target + " Gate" if not target.is_empty() else "Gate"}
	if node is BossExitGate:
		return {"kind": "GATE", "label": "Exit Gate"}
	if "target_map_scene" in node or "target_scene" in node:
		var target_path: String = str(node.get("target_map_scene") if "target_map_scene" in node else node.get("target_scene")).to_lower()
		if "cave" in target_path:
			return {"kind": "CAVE", "label": "Cave Entrance"}
		if "dungeon" in target_path:
			return {"kind": "DUNGEON", "label": "Dungeon Entrance"}
		if not target_path.is_empty():
			return {"kind": "DOOR", "label": "Passage"}
	return {}


func _draw() -> void:
	if not is_instance_valid(_player) or not is_instance_valid(GameState) or _current_map_id.is_empty():
		return

	var px_per_meter: float = size.x / MINIMAP_WORLD_SIZE
	var tile_px: float = TILE_WORLD_SIZE * px_per_meter
	var center_px: Vector2 = size * 0.5
	var p_pos: Vector3 = _player.global_position
	var p_cell: Vector2i = _get_player_cell()

	# 1. Fog-of-war over unvisited cells in the visible minimap window
	var half_tiles: int = ceili((MINIMAP_WORLD_SIZE * 0.5) / TILE_WORLD_SIZE) + 1
	for gx: int in range(p_cell.x - half_tiles, p_cell.x + half_tiles + 1):
		for gz: int in range(p_cell.y - half_tiles, p_cell.y + half_tiles + 1):
			var cell := Vector2i(gx, gz)
			if MapExplorationLedgerScript.is_visited(GameState.environment_states, _current_map_id, cell):
				continue
			var world_center: Vector3 = _cell_world_center(cell)
			var screen_center: Vector2 = center_px + Vector2((world_center.x - p_pos.x) * px_per_meter, (world_center.z - p_pos.z) * px_per_meter)
			var rect := Rect2(screen_center - Vector2(tile_px * 0.5, tile_px * 0.5), Vector2(tile_px + 0.5, tile_px + 0.5))
			draw_rect(rect, FOG_COLOR, true)
			draw_rect(rect, FOG_GRID_COLOR, false, 1.0)

	var occupied: Array[Vector2] = []
	var markers: Array[Dictionary] = _cached_doors.duplicate()
	if not _pin.is_empty():
		markers.push_front(_pin)
	for marker: Dictionary in markers:
		var world: Vector3 = _cell_world_center(_coord(marker))
		var offset: Vector2 = Vector2(world.x - p_pos.x, world.z - p_pos.z) * px_per_meter
		var extent: Vector2 = center_px - Vector2.ONE * 13.0
		var pos: Vector2 = center_px + edge_offset(offset, extent)
		if absf(offset.x) >= extent.x or absf(offset.y) >= extent.y:
			pos = _space_pin(pos, occupied, extent)
		occupied.append(pos)
		_symbol(self, pos, str(marker.get("kind", "PIN")), 6.0)
	if not _pin.is_empty():
		var text: String = _distance_text()
		var label_pos: Vector2 = Vector2(center_px.x - 23, size.y - 34)
		draw_rect(Rect2(label_pos, Vector2(47, 15)), INK)
		draw_string(get_theme_default_font(), label_pos + Vector2(0, 12), text, HORIZONTAL_ALIGNMENT_CENTER, 47, 11, COLORS.PIN)


static func edge_offset(offset: Vector2, extent: Vector2) -> Vector2:
	return offset / maxf(1.0, maxf(absf(offset.x) / extent.x, absf(offset.y) / extent.y))


func _space_pin(pos: Vector2, used: Array[Vector2], extent: Vector2) -> Vector2:
	var center: Vector2 = size * 0.5
	var axis: Vector2 = Vector2.DOWN if is_equal_approx(absf(pos.x - center.x), extent.x) else Vector2.RIGHT
	for step: int in 20:
		var shift: float = ceilf(step * 0.5) * (14.0 if step % 2 else -14.0)
		var candidate: Vector2 = pos + axis * shift
		if not Rect2(center - extent - Vector2.ONE, extent * 2.0 + 2.0 * Vector2.ONE).has_point(candidate):
			continue
		var clear: bool = true
		for other: Vector2 in used:
			if other.distance_to(candidate) < 13.0:
				clear = false
				break
		if clear:
			return candidate
	return pos


func _cell_world_center(cell: Vector2i) -> Vector3:
	if is_instance_valid(_map_manager) and _map_manager.has_method(&"nav_cell_to_world"):
		return _map_manager.call(&"nav_cell_to_world", Vector3i(cell.x, 0, cell.y)) as Vector3
	return Vector3(cell.x * TILE_WORLD_SIZE + TILE_WORLD_SIZE * 0.5, 0.0, cell.y * TILE_WORLD_SIZE + TILE_WORLD_SIZE * 0.5)


static func _symbol(canvas: Control, pos: Vector2, kind: String, r: float) -> void:
	var tint: Color = COLORS.get(kind, Color.WHITE)
	canvas.draw_circle(pos, r + 2, INK)
	match kind:
		"GATE", "DOOR":
			canvas.draw_circle(pos, r - 1, tint)
		"STAIRS":
			for i: int in 3:
				canvas.draw_rect(Rect2(pos + Vector2(-r + i * 3, 3 - i * 3), Vector2(r, 2)), tint)
		"FIRE":
			canvas.draw_colored_polygon(PackedVector2Array([pos + Vector2(-r, 2), pos + Vector2(0, -r - 2), pos + Vector2(r, 2), pos + Vector2(0, r)]), tint)
			canvas.draw_circle(pos + Vector2(0, 2), r * 0.45, Color.YELLOW)
		_:
			var points: PackedVector2Array = []
			var sides: int = 10 if kind == "PIN" else (3 if kind == "CAVE" else 4)
			for i: int in sides:
				var radius: float = r * 0.48 if sides == 10 and i % 2 else r
				points.append(pos + Vector2.UP.rotated(TAU * i / sides) * radius)
			canvas.draw_colored_polygon(points, tint)


func _distance() -> int:
	var delta: Vector2i = (_coord(_pin) - _last_cell).abs()
	return delta.x + delta.y


func _distance_text() -> String:
	var tiles: int = _distance()
	return "1 tile" if tiles == 1 else "%d tiles" % tiles


func open_full_map() -> void:
	if get_tree().paused or GameState.is_battle_in_progress() or KeyboardModal.is_any_open():
		return
	_resolve_refs()
	if not is_instance_valid(_player) or not is_instance_valid(_map_manager) or not is_instance_valid(_map_manager.active_map_instance):
		return
	_current_map_id = _get_map_id()
	_last_cell = _get_player_cell()
	_sources.clear()
	_source_map = null
	_update_exploration(_current_map_id, _last_cell)
	_terrain.survey(_map_manager, _last_cell, MapExplorationLedgerScript.get_visited_cells(GameState.environment_states, _current_map_id))
	_full_map_title.text = "%s   /   %d%% EXPLORED" % [_current_map_id.capitalize().to_upper(), _terrain.percent]
	_is_full_map_open = true
	_full_map_layer.visible = true
	get_tree().paused = true
	_fit()
	_update_status()
	AudioManager.play_ui_sound("button-press")


func close_full_map() -> void:
	if not _is_full_map_open:
		return
	_is_full_map_open = false
	_dragging = false
	_full_map_layer.visible = false
	get_tree().paused = false
	AudioManager.play_ui_sound("button-close")


func _button(row: HBoxContainer, caption: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(64, 54) if MobileUI.is_wanted() else Vector2(48, 40)
	button.add_theme_color_override("font_color", MINT)
	button.add_theme_font_size_override("font_size", 15)
	button.pressed.connect(callback)
	row.add_child(button)
	return button


func _build_full_map_modal() -> void:
	_full_map_layer = CanvasLayer.new()
	_full_map_layer.name = "FullAutomapLayer"
	_full_map_layer.layer = 105
	_full_map_layer.visible = false
	add_child(_full_map_layer)
	var panel: PanelContainer = PanelContainer.new()
	_full_map_layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color("0b1d26")
	style.border_color = Color("247d77")
	style.set_border_width_all(2)
	var safe: Dictionary = MobileUI.safe_insets(panel)
	style.content_margin_left = 12.0 + float(safe.left)
	style.content_margin_right = 12.0 + float(safe.right)
	style.content_margin_top = 12.0 + float(safe.top)
	style.content_margin_bottom = 12.0 + float(safe.bottom)
	panel.add_theme_stylebox_override("panel", style)
	var stack: VBoxContainer = VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	panel.add_child(stack)
	var header: HBoxContainer = HBoxContainer.new()
	stack.add_child(header)
	_full_map_title = Label.new()
	_full_map_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_map_title.clip_text = true
	_full_map_title.add_theme_color_override("font_color", MINT)
	_full_map_title.add_theme_font_size_override("font_size", 19)
	header.add_child(_full_map_title)
	_button(header, "−", _change_zoom.bind(1.0 / 1.3))
	_button(header, "+", _change_zoom.bind(1.3))
	_button(header, " FIT ", _fit)
	_button(header, " CLOSE ", close_full_map)
	_full_map_canvas = Control.new()
	_full_map_canvas.name = "FloorCanvas"
	_full_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_full_map_canvas.clip_contents = true
	stack.add_child(_full_map_canvas)
	_full_map_canvas.draw.connect(_draw_full_map)
	_full_map_canvas.gui_input.connect(_map_input)
	_full_map_canvas.resized.connect(_full_map_canvas.queue_redraw)
	var footer: HBoxContainer = HBoxContainer.new()
	stack.add_child(footer)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.add_theme_font_size_override("font_size", 15)
	footer.add_child(_status)
	_clear = _button(footer, " CLEAR PIN ", _clear_pin)
	if MobileUI.is_wanted():
		MobileUI.scale_fonts(stack, 1.2)


func _update_status() -> void:
	_clear.disabled = _pin.is_empty()
	_status.modulate = Color.WHITE if _pin.is_empty() else COLORS.PIN
	if _pin.is_empty():
		_status.text = "Tap explored ground to pin  •  Drag to pan" if MobileUI.is_wanted() else "Click explored ground to pin   •   Drag to pan   •   Scroll to zoom   •   M / Esc to close"
	else:
		_status.text = "★  Waypoint   /   %s   •   Select another tile to move the pin" % _distance_text()
	_full_map_canvas.queue_redraw()
	queue_redraw()


func _clear_pin() -> void:
	MapExplorationLedgerScript.clear_waypoint(GameState.environment_states, _current_map_id)
	_pin = {}
	_update_status()


func _fit() -> void:
	_pan = Vector2.ZERO
	_zoom = 1.0
	_full_map_canvas.queue_redraw()


func _change_zoom(factor: float, anchor: Vector2 = Vector2.INF) -> void:
	var next: float = clampf(_zoom * factor, 0.5, 8.0)
	var focus: Vector2 = Vector2.ZERO if anchor == Vector2.INF else anchor - _full_map_canvas.size * 0.5
	_pan = focus + (_pan - focus) * (next / _zoom)
	_zoom = next
	_full_map_canvas.queue_redraw()


func _map_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _dragging:
		if event.position.distance_to(_press) > 5.0:
			_moved = true
		if _moved:
			_pan += event.relative
			_full_map_canvas.queue_redraw()
	elif event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_change_zoom(1.3 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.3, event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_clear_pin()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press = event.position
				_moved = false
			elif _dragging and not _moved:
				_select_tile(Vector2i(((event.position - _origin) / _scale).round()))
			_dragging = event.pressed
	_full_map_canvas.accept_event()


func _select_tile(cell: Vector2i) -> void:
	if not _pin.is_empty() and _coord(_pin) == cell:
		_clear_pin()
		return
	var valid: bool = _terrain.revealed.get(cell, "") in Terrain.WALK
	for marker: Dictionary in _cached_doors:
		if cell == _coord(marker):
			valid = true
			break
	if not valid or not MapExplorationLedgerScript.set_waypoint(GameState.environment_states, _current_map_id, cell):
		_status.text = "Choose explored ground or a discovered landmark."
		return
	_pin = MapExplorationLedgerScript.waypoint(GameState.environment_states, _current_map_id)
	_update_status()


func _draw_full_map() -> void:
	var canvas: Control = _full_map_canvas
	var area: Vector2 = canvas.size
	if not _is_full_map_open or area.x <= 0 or area.y <= 0:
		return
	canvas.draw_rect(Rect2(Vector2.ZERO, area), INK)
	var span: Vector2 = Vector2(_terrain.bounds.size) + Vector2(4, 5)
	_scale = maxf(1.0, minf(38.0, minf(area.x / span.x, (area.y - 36) / span.y)) * _zoom)
	var mid: Vector2 = Vector2(_terrain.bounds.position) + (Vector2(_terrain.bounds.size) - Vector2.ONE) * 0.5
	_origin = area * 0.5 + _pan - mid * _scale
	var visible_area: Rect2 = Rect2(Vector2.ZERO, area).grow(_scale)
	for cell: Vector2i in _terrain.revealed:
		var point: Vector2 = _origin + Vector2(cell) * _scale
		if not visible_area.has_point(point):
			continue
		var surface: String = _terrain.revealed[cell]
		var extent: float = _scale * 0.5
		var rect: Rect2 = Rect2((point - Vector2.ONE * extent).round(), Vector2.ONE * (ceilf(_scale) - (1 if _scale >= 8 else 0)))
		canvas.draw_rect(rect, COLORS[surface])
		if _scale >= 9:
			var r: float = _scale * 0.31
			if surface == "tree":
				canvas.draw_colored_polygon(PackedVector2Array([point + Vector2(0, -r), point + Vector2(r, r), point + Vector2(-r, r)]), Color("79ce85"))
			elif surface == "wall":
				canvas.draw_line(rect.position, rect.position + Vector2(rect.size.x, 0), Color("96a7b6"), 2)
			elif surface == "water":
				canvas.draw_line(point - Vector2(r, 0), point + Vector2(r, 0), Color("67c6ed"), 1.5)
	for y: int in range(0, int(area.y), 4):
		canvas.draw_line(Vector2(0, y), Vector2(area.x, y), Color(0, 0, 0, 0.10))
	var player_pos: Vector2 = _origin + Vector2(_last_cell) * _scale
	var labels: Array[Rect2] = [Rect2(player_pos - Vector2.ONE * 13, Vector2.ONE * 26), Rect2(0, area.y - 30, area.x, 30)]
	if not _pin.is_empty():
		labels.append(Rect2(_origin + Vector2(_coord(_pin)) * _scale - Vector2.ONE * 13, Vector2.ONE * 26))
	for marker: Dictionary in _cached_doors:
		labels.append(Rect2(_origin + Vector2(_coord(marker)) * _scale - Vector2.ONE * 10, Vector2.ONE * 20))
	for door: Dictionary in _cached_doors:
		var pos: Vector2 = _origin + Vector2(_coord(door)) * _scale
		if not visible_area.has_point(pos):
			continue
		_symbol(canvas, pos, door.kind, 8)
		_draw_name(pos, str(door.label), COLORS.get(door.kind, Color.WHITE), labels)
	if not _pin.is_empty():
		_symbol(canvas, _origin + Vector2(_coord(_pin)) * _scale, "PIN", 11)
	var angle: float = 0.0
	if _player.has_method(&"get_facing_name"):
		match str(_player.call(&"get_facing_name")).to_upper():
			"WEST": angle = -PI * 0.5
			"SOUTH": angle = PI
			"EAST": angle = PI * 0.5
	var arrow: PackedVector2Array = []
	for point: Vector2 in [Vector2(0, -12), Vector2(9, 9), Vector2(0, 5), Vector2(-9, 9)]:
		arrow.append(player_pos + point.rotated(angle))
	canvas.draw_circle(player_pos, 13, INK)
	canvas.draw_colored_polygon(arrow, COLORS.PLAYER if _bright else Color.WHITE)
	_draw_key(area)


func _draw_name(pos: Vector2, text: String, tint: Color, used: Array[Rect2]) -> void:
	var font: Font = get_theme_default_font()
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 12
	for offset: Vector2 in [Vector2(12, -11), Vector2(-width - 12, -11), Vector2(-width / 2, 14), Vector2(-width / 2, -36)]:
		var box: Rect2 = Rect2(pos + offset, Vector2(width, 22))
		if not Rect2(Vector2.ZERO, _full_map_canvas.size).encloses(box):
			continue
		var blocked: bool = false
		for other: Rect2 in used:
			if other.intersects(box):
				blocked = true
				break
		if not blocked:
			used.append(box)
			_full_map_canvas.draw_rect(box, INK)
			_full_map_canvas.draw_string(font, box.position + Vector2(6, 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
			return


func _draw_key(area: Vector2) -> void:
	var canvas: Control = _full_map_canvas
	var font: Font = get_theme_default_font()
	canvas.draw_string(font, Vector2(15, 23), "↑ N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MINT)
	var entries: Dictionary = {"GATE": "Gate", "SECRET": "Secret", "CAVE": "Cave", "DUNGEON": "Dungeon", "FIRE": "Camp", "STAIRS": "Stairs", "PIN": "Waypoint"}
	if area.x >= 930:
		entries.merge({"tree": "Trees", "wall": "Walls", "water": "Water", "path": "Trail"})
	var x: float = 18
	canvas.draw_rect(Rect2(0, area.y - 30, area.x, 30), Color("091921"))
	for key: String in entries:
		var label: String = entries[key]
		if key in ["tree", "wall", "water", "path"]:
			canvas.draw_rect(Rect2(x - 6, area.y - 21, 12, 12), COLORS[key])
		else:
			_symbol(canvas, Vector2(x, area.y - 15), key, 7)
		canvas.draw_string(font, Vector2(x + 12, area.y - 10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		x += font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 42
