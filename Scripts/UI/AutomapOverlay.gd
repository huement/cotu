# res://Scripts/UI/AutomapOverlay.gd
class_name AutomapOverlay
extends Control
## Renders Fog-of-War and discovered door/entrance markers over the 150x150 top-down minimap,
## and provides a toggleable Full-Floor Automap modal (press M or click the minimap).

const MapExplorationLedgerScript := preload("res://Scripts/Progression/MapExplorationLedger.gd")
const SecretWallScript := preload("res://Scripts/Environment/SecretWall.gd")
const MINIMAP_WORLD_SIZE: float = 15.0 ## Matches MinimapCamera orthographic size
const TILE_WORLD_SIZE: float = 2.0
const FOG_COLOR: Color = Color(0.02, 0.04, 0.06, 0.94)
const FOG_GRID_COLOR: Color = Color(0.0, 0.45, 0.38, 0.16)

const DOOR_COLORS: Dictionary = {
	"STAIRS": Color(1.0, 0.78, 0.20, 1.0),
	"CAVE": Color(1.0, 0.55, 0.25, 1.0),
	"DUNGEON": Color(0.95, 0.30, 0.45, 1.0),
	"GATE": Color(0.20, 0.95, 1.0, 1.0),
	"SECRET": Color(0.78, 0.45, 1.0, 1.0),
	"DOOR": Color(0.25, 1.0, 0.65, 1.0),
}

var _player: Node3D = null
var _map_manager: Node = null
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
	tooltip_text = "Click or press [M] for Full Automap"
	_build_full_map_modal()
	if is_instance_valid(SignalBus):
		if SignalBus.has_signal(&"party_moved") and not SignalBus.party_moved.is_connected(_on_party_moved):
			SignalBus.party_moved.connect(_on_party_moved)
	set_process(true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		toggle_full_map()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.keycode == KEY_M:
			if is_instance_valid(GameState) and GameState.current_mode == GameState.Mode.BATTLE:
				return
			toggle_full_map()
			get_viewport().set_input_as_handled()
		elif key_ev.keycode == KEY_ESCAPE and _is_full_map_open:
			close_full_map()
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	_resolve_refs()
	if not is_instance_valid(_player):
		return
	var map_id: String = _get_map_id()
	var cell: Vector2i = _get_player_cell()
	if map_id != _current_map_id or cell != _last_cell:
		_current_map_id = map_id
		_last_cell = cell
		_update_exploration(map_id, cell)
	queue_redraw()
	if _is_full_map_open and is_instance_valid(_full_map_canvas):
		_full_map_canvas.queue_redraw()


func _on_party_moved(_grid_pos: Vector3i, _facing: String) -> void:
	_resolve_refs()
	if not is_instance_valid(_player):
		return
	var map_id: String = _get_map_id()
	var cell: Vector2i = _get_player_cell()
	_current_map_id = map_id
	_last_cell = cell
	_update_exploration(map_id, cell)
	queue_redraw()
	if _is_full_map_open and is_instance_valid(_full_map_canvas):
		_full_map_canvas.queue_redraw()


func _resolve_refs() -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
	if not is_instance_valid(_map_manager):
		_map_manager = get_tree().root.find_child("MapManager", true, false)


func _get_map_id() -> String:
	if is_instance_valid(GameState) and GameState.has_method(&"get_current_map_id"):
		return str(GameState.call(&"get_current_map_id"))
	return "default_map"


func _get_player_cell() -> Vector2i:
	if is_instance_valid(_player) and "current_grid_pos" in _player:
		return _player.get("current_grid_pos") as Vector2i
	if is_instance_valid(_map_manager) and _map_manager.has_method(&"world_to_grid") and is_instance_valid(_player):
		var c3: Vector3i = _map_manager.call(&"world_to_grid", _player.global_position) as Vector3i
		return Vector2i(c3.x, c3.z)
	return Vector2i.ZERO


func _sight_radius() -> int:
	if is_instance_valid(_map_manager) and _map_manager.has_method(&"get_current_map_type"):
		var mt: String = str(_map_manager.call(&"get_current_map_type")).to_lower()
		if mt in ["dungeon", "cave"]:
			return 2
	return 3


func _update_exploration(map_id: String, cell: Vector2i) -> void:
	if not is_instance_valid(GameState) or map_id.is_empty():
		return
	var radius: int = _sight_radius()
	MapExplorationLedgerScript.reveal_around(GameState.environment_states, map_id, cell, radius)
	_scan_for_doors(map_id, cell, radius + 1)
	_cached_doors = MapExplorationLedgerScript.get_doors(GameState.environment_states, map_id)


func _scan_for_doors(map_id: String, player_cell: Vector2i, detect_radius: int) -> void:
	if not is_instance_valid(_map_manager):
		return
	var active_map: Node = _map_manager.get("active_map_instance") as Node
	if not is_instance_valid(active_map):
		return
	_scan_node_for_doors(active_map, map_id, player_cell, detect_radius)


func _scan_node_for_doors(node: Node, map_id: String, player_cell: Vector2i, detect_radius: int) -> void:
	var door_info: Dictionary = _classify_door_node(node)
	if not door_info.is_empty() and node is Node3D:
		var pos: Vector3 = (node as Node3D).global_position
		var door_cell: Vector2i = Vector2i(floori(pos.x / TILE_WORLD_SIZE), floori(pos.z / TILE_WORLD_SIZE))
		if _map_manager.has_method(&"world_to_grid"):
			var c3: Vector3i = _map_manager.call(&"world_to_grid", pos) as Vector3i
			door_cell = Vector2i(c3.x, c3.z)
		var dist: int = maxi(absi(door_cell.x - player_cell.x), absi(door_cell.y - player_cell.y))
		if dist <= detect_radius:
			MapExplorationLedgerScript.record_door(
				GameState.environment_states,
				map_id,
				door_cell,
				str(door_info["kind"]),
				str(door_info["label"])
			)
	for child: Node in node.get_children():
		_scan_node_for_doors(child, map_id, player_cell, detect_radius)


## Classifies door/entrance/gate/stairs/revealed-secret nodes (explicitly excludes chests).
func _classify_door_node(node: Node) -> Dictionary:
	if node is DungeonChest:
		return {}
	if is_instance_of(node, SecretWallScript):
		if bool(node.get("is_revealed")):
			return { "kind": "SECRET", "label": "Secret Passage" }
		return {}
	var scr: Script = node.get_script() as Script
	var scr_file: String = scr.resource_path.get_file().to_lower() if scr != null else ""
	if scr_file == "stairs.gd" or scr_file == "dungeonstairs.gd":
		return { "kind": "STAIRS", "label": "Stairs" }
	if scr_file == "crypthole.gd":
		return { "kind": "DUNGEON", "label": "Dungeon Entrance" }
	if scr_file == "stonegate.gd" or scr_file == "bossexitgate.gd" or scr_file == "dungeondoor.gd" or "gate" in scr_file or "door" in scr_file:
		return { "kind": "GATE", "label": "Gate" }
	if "target_map_scene" in node or "target_scene" in node or "cave" in scr_file or "portal" in scr_file or "transition" in scr_file:
		var target_path: String = ""
		if "target_map_scene" in node:
			target_path = str(node.get("target_map_scene")).to_lower()
		elif "target_scene" in node:
			target_path = str(node.get("target_scene")).to_lower()
		if "cave" in target_path or "cave" in scr_file:
			return { "kind": "CAVE", "label": "Cave Entrance" }
		if "dungeon" in target_path or "dungeon" in scr_file:
			return { "kind": "DUNGEON", "label": "Dungeon Entrance" }
		if not target_path.is_empty() or "portal" in scr_file or "transition" in scr_file:
			return { "kind": "DOOR", "label": "Passage" }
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

	# 2. Discovered door / entrance markers locked onto the map
	for door: Dictionary in _cached_doors:
		var cell := Vector2i(int(door.get("x", 0)), int(door.get("z", 0)))
		var world_center: Vector3 = _cell_world_center(cell)
		var screen_pos: Vector2 = center_px + Vector2((world_center.x - p_pos.x) * px_per_meter, (world_center.z - p_pos.z) * px_per_meter)
		if screen_pos.x < -8.0 or screen_pos.y < -8.0 or screen_pos.x > size.x + 8.0 or screen_pos.y > size.y + 8.0:
			continue
		var kind: String = str(door.get("kind", "DOOR"))
		var col: Color = DOOR_COLORS.get(kind, DOOR_COLORS["DOOR"]) as Color
		_draw_door_marker(self, screen_pos, 5.5, col)


func _cell_world_center(cell: Vector2i) -> Vector3:
	if is_instance_valid(_map_manager) and _map_manager.has_method(&"nav_cell_to_world"):
		return _map_manager.call(&"nav_cell_to_world", Vector3i(cell.x, 0, cell.y)) as Vector3
	return Vector3(cell.x * TILE_WORLD_SIZE + TILE_WORLD_SIZE * 0.5, 0.0, cell.y * TILE_WORLD_SIZE + TILE_WORLD_SIZE * 0.5)


static func _draw_door_marker(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	# Crisp retro diamond + doorway center
	var pts := PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
	])
	canvas.draw_colored_polygon(pts, color)
	canvas.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.02, 0.05, 0.08, 1.0), 1.2)


# ==============================================================================
# FULL-FLOOR AUTOMAP MODAL
# ==============================================================================
func toggle_full_map() -> void:
	if _is_full_map_open:
		close_full_map()
	else:
		open_full_map()


func open_full_map() -> void:
	if not is_instance_valid(_full_map_layer):
		return
	_is_full_map_open = true
	_full_map_layer.visible = true
	if is_instance_valid(_full_map_title):
		_full_map_title.text = "AUTOMAP — %s" % _current_map_id.to_upper()
	if is_instance_valid(_full_map_canvas):
		_full_map_canvas.queue_redraw()
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-press")


func close_full_map() -> void:
	_is_full_map_open = false
	if is_instance_valid(_full_map_layer):
		_full_map_layer.visible = false
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-close")


func _build_full_map_modal() -> void:
	_full_map_layer = CanvasLayer.new()
	_full_map_layer.name = "FullAutomapLayer"
	_full_map_layer.layer = 40
	_full_map_layer.visible = false
	add_child(_full_map_layer)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.0, 0.02, 0.04, 0.80)
	_full_map_layer.add_child(dimmer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(560, 440)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.07, 0.10, 0.96)
	style.border_color = Color(0.0, 0.9, 0.78, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	_full_map_layer.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	_full_map_title = Label.new()
	_full_map_title.text = "AUTOMAP"
	_full_map_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_map_title.add_theme_color_override("font_color", Color(0.0, 1.0, 0.82, 1.0))
	header.add_child(_full_map_title)

	var close_btn := Button.new()
	close_btn.text = "[ CLOSE (M) ]"
	close_btn.pressed.connect(close_full_map)
	header.add_child(close_btn)

	_full_map_canvas = Control.new()
	_full_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_full_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_map_canvas.custom_minimum_size = Vector2(520, 340)
	_full_map_canvas.draw.connect(_draw_full_map)
	vbox.add_child(_full_map_canvas)

	var legend := Label.new()
	legend.text = "◆ STAIRS (Gold)   ◆ CAVE (Orange)   ◆ DUNGEON (Red)   ◆ GATE (Cyan)   ◆ SECRET (Purple)   ◆ DOOR (Green)"
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_theme_font_size_override("font_size", 11)
	legend.add_theme_color_override("font_color", Color(0.65, 0.85, 0.82, 0.9))
	vbox.add_child(legend)


func _draw_full_map() -> void:
	if not is_instance_valid(_full_map_canvas) or not is_instance_valid(GameState) or _current_map_id.is_empty():
		return
	var canvas_size: Vector2 = _full_map_canvas.size
	_full_map_canvas.draw_rect(Rect2(Vector2.ZERO, canvas_size), Color(0.015, 0.03, 0.05, 1.0), true)

	var visited: Array[Vector2i] = MapExplorationLedgerScript.get_visited_cells(GameState.environment_states, _current_map_id)
	var doors: Array[Dictionary] = MapExplorationLedgerScript.get_doors(GameState.environment_states, _current_map_id)
	var p_cell: Vector2i = _get_player_cell()

	if visited.is_empty():
		visited.append(p_cell)

	var min_x: int = p_cell.x
	var max_x: int = p_cell.x
	var min_z: int = p_cell.y
	var max_z: int = p_cell.y
	for c: Vector2i in visited:
		min_x = mini(min_x, c.x)
		max_x = maxi(max_x, c.x)
		min_z = mini(min_z, c.y)
		max_z = maxi(max_z, c.y)

	var span_x: float = float(maxi(5, max_x - min_x + 3))
	var span_z: float = float(maxi(5, max_z - min_z + 3))
	var cell_px: float = clampf(minf(canvas_size.x / span_x, canvas_size.y / span_z), 8.0, 26.0)
	var mid_x: float = float(min_x + max_x) * 0.5
	var mid_z: float = float(min_z + max_z) * 0.5
	var origin: Vector2 = canvas_size * 0.5

	for c: Vector2i in visited:
		var pos := origin + Vector2((float(c.x) - mid_x) * cell_px, (float(c.y) - mid_z) * cell_px)
		var rect := Rect2(pos - Vector2(cell_px * 0.5, cell_px * 0.5), Vector2(cell_px - 1.0, cell_px - 1.0))
		_full_map_canvas.draw_rect(rect, Color(0.06, 0.24, 0.24, 0.90), true)
		_full_map_canvas.draw_rect(rect, Color(0.0, 0.65, 0.58, 0.35), false, 1.0)

	for door: Dictionary in doors:
		var cx: float = float(int(door.get("x", 0)))
		var cz: float = float(int(door.get("z", 0)))
		var pos := origin + Vector2((cx - mid_x) * cell_px, (cz - mid_z) * cell_px)
		var kind: String = str(door.get("kind", "DOOR"))
		var col: Color = DOOR_COLORS.get(kind, DOOR_COLORS["DOOR"]) as Color
		_draw_door_marker(_full_map_canvas, pos, maxf(4.5, cell_px * 0.35), col)

	# Player position & facing arrow
	var p_screen := origin + Vector2((float(p_cell.x) - mid_x) * cell_px, (float(p_cell.y) - mid_z) * cell_px)
	var angle: float = 0.0
	if is_instance_valid(_player) and _player.has_method(&"get_facing_name"):
		match str(_player.call(&"get_facing_name")).to_upper():
			"WEST": angle = -PI * 0.5
			"SOUTH": angle = PI
			"EAST": angle = PI * 0.5
	var r: float = maxf(5.0, cell_px * 0.42)
	var arrow := PackedVector2Array([
		p_screen + Vector2(0.0, -r).rotated(angle),
		p_screen + Vector2(r * 0.75, r * 0.75).rotated(angle),
		p_screen + Vector2(0.0, r * 0.25).rotated(angle),
		p_screen + Vector2(-r * 0.75, r * 0.75).rotated(angle),
	])
	_full_map_canvas.draw_colored_polygon(arrow, Color(1.0, 1.0, 0.35, 1.0))
