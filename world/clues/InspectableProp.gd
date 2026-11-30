# res://world/clues/InspectableProp.gd
class_name InspectableProp
extends ClueBase
## A searchable object that carries a clue: scratched crate, dice on a table, a statue.
## Inspecting shows `description` followed by the clue text. Placeholder visuals are built from
## primitive meshes according to `style`; add your own children and set style = NONE to replace them.

enum Style { NONE, CRATE, DICE_TABLE, STATUE }

@export var style: Style = Style.CRATE
## Flavour text shown above the clue.
@export_multiline var description: String = "Something has been scratched into it."


func _ready() -> void:
	clue_title = clue_title if clue_title != "Clue" else "Closer Look"
	super._ready()
	_build_placeholder()


func get_popup_body() -> String:
	var desc: String = description.strip_edges()
	if desc.is_empty():
		return get_clue_text()
	return "%s\n\n%s" % [desc, get_clue_text()]


func _build_placeholder() -> void:
	if style == Style.NONE or get_node_or_null("PlaceholderVisual") != null:
		return
	var root := Node3D.new()
	root.name = "PlaceholderVisual"
	add_child(root)
	match style:
		Style.CRATE:
			_add_box(root, Vector3(0.9, 0.8, 0.9), Vector3(0.0, 0.4, 0.0), Color(0.45, 0.30, 0.16))
			_add_box(root, Vector3(0.95, 0.08, 0.95), Vector3(0.0, 0.82, 0.0), Color(0.36, 0.24, 0.12))
		Style.DICE_TABLE:
			_add_box(root, Vector3(1.3, 0.1, 0.9), Vector3(0.0, 0.7, 0.0), Color(0.40, 0.27, 0.15))
			for leg: Vector3 in [Vector3(-0.55, 0.35, -0.35), Vector3(0.55, 0.35, -0.35), Vector3(-0.55, 0.35, 0.35), Vector3(0.55, 0.35, 0.35)]:
				_add_box(root, Vector3(0.1, 0.7, 0.1), leg, Color(0.32, 0.21, 0.11))
			_add_box(root, Vector3(0.16, 0.16, 0.16), Vector3(-0.2, 0.83, 0.05), Color(0.92, 0.9, 0.82))
			_add_box(root, Vector3(0.16, 0.16, 0.16), Vector3(0.12, 0.83, -0.1), Color(0.92, 0.9, 0.82))
			_add_box(root, Vector3(0.16, 0.16, 0.16), Vector3(0.3, 0.83, 0.15), Color(0.92, 0.9, 0.82))
		Style.STATUE:
			_add_box(root, Vector3(0.8, 0.3, 0.8), Vector3(0.0, 0.15, 0.0), Color(0.5, 0.5, 0.52))
			_add_box(root, Vector3(0.4, 1.0, 0.3), Vector3(0.0, 0.8, 0.0), Color(0.58, 0.58, 0.6))
			var head := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.22
			sphere.height = 0.44
			head.mesh = sphere
			head.material_override = _mat(Color(0.6, 0.6, 0.62))
			head.position = Vector3(0.0, 1.55, 0.0)
			root.add_child(head)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = _mat(color)
	mi.position = pos
	parent.add_child(mi)


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	return m
