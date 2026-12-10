@tool
extends Node3D
## Ruined stone prop (Scenes/Objects/RuinedObjects.tscn) with a swappable model
## (BLOCK, COLUMN, OBELISK, RING) and optional searchable inspection text.

enum RuinType {
	BLOCK,
	COLUMN,
	OBELISK,
	RING,
}

@export var ruin_type: RuinType = RuinType.RING:
	set(value):
		ruin_type = value
		if is_inside_tree():
			_update_visibility()

@export_group("Inspection (Optional)")
## Optional popup title shown when the player faces this ruin and presses SEARCH.
@export var inspect_title: String = "ANCIENT RUIN"
## Optional text shown when inspected via SEARCH. Leave blank if this ruin is purely decorative.
@export_multiline var inspect_text: String = ""
## Button label to dismiss the inspection popup.
@export var inspect_button_text: String = "OK"
## Optional unique identifier passed with LORE_POPUP (auto-derived from node name & position if blank).
@export var object_id: String = ""


func _ready() -> void:
	_update_visibility()
	_enforce_pixel_filter(self)
	if Engine.is_editor_hint():
		return
	if object_id.strip_edges().is_empty():
		var gp: Vector3 = global_position
		object_id = "%s_%d_%d" % [name, roundi(gp.x * 0.5), roundi(gp.z * 0.5)]
	if has_inspect_text():
		call_deferred("_register_with_map_manager")


func _update_visibility() -> void:
	if not is_inside_tree():
		return

	var model_nodes: Dictionary = {
		RuinType.BLOCK: get_node_or_null("statue_block_model"),
		RuinType.COLUMN: get_node_or_null("statue_column_model"),
		RuinType.OBELISK: get_node_or_null("statue_obelisk_model"),
		RuinType.RING: get_node_or_null("statue_ring_model"),
	}

	for key: RuinType in model_nodes:
		var node: Node3D = model_nodes[key] as Node3D
		if is_instance_valid(node):
			node.visible = (key == ruin_type)


func has_inspect_text() -> bool:
	return not inspect_text.strip_edges().is_empty()


func interact(player: Node3D = null) -> bool:
	return inspect(player)


func inspect(_player: Node = null) -> bool:
	var body: String = inspect_text.strip_edges()
	if body.is_empty():
		return false
	if not is_instance_valid(SignalBus):
		return false
	var header: String = inspect_title.strip_edges()
	if header.is_empty():
		header = "ANCIENT RUIN"
	var btn_label: String = inspect_button_text.strip_edges()
	if btn_label.is_empty():
		btn_label = "OK"
	SignalBus.popup_requested.emit(&"LORE_POPUP", {
		"title": header,
		"body": body,
		"button_text": btn_label,
		"aura_type": "none",
		"object_id": object_id,
	})
	return true


func _register_with_map_manager() -> void:
	if not is_inside_tree():
		return
	var map_mgr: Node = get_tree().current_scene.find_child("MapManager", true, false) if is_instance_valid(get_tree().current_scene) else null
	if not is_instance_valid(map_mgr):
		map_mgr = get_tree().root.find_child("MapManager", true, false)
	if is_instance_valid(map_mgr) and map_mgr.has_method("register_interactable"):
		var cell := Vector3i(roundi(global_position.x / 2.0), 0, roundi(global_position.z / 2.0))
		map_mgr.call("register_interactable", cell, self)


func _enforce_pixel_filter(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override is BaseMaterial3D:
			(mi.material_override as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		if is_instance_valid(mi.mesh):
			for i: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(i)
				if mat is BaseMaterial3D:
					(mat as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for child: Node in node.get_children():
		_enforce_pixel_filter(child)
