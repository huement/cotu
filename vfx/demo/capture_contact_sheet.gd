extends SceneTree
## Renders every screen-space effect mid-play into one PNG (needs a GL context, e.g. xvfb):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 -s res://vfx/demo/capture_contact_sheet.gd
## Writes res://vfx/demo/contact_sheet.png. Append `-- --no-pulse` to leave out the full-screen pulse. Shader compile errors show up as SHADER ERROR lines.

const OUT: String = "res://vfx/demo/contact_sheet.png"
const IDS: Array[StringName] = [&"fire_burst", &"ice_burst", &"arcane_burst", &"lightning_burst",
	&"slash_arc", &"charge_circle", &"shockwave", &"screen_pulse"]
const PROGRESS: float = 0.42


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var bench: Node = (load("res://vfx/demo/VFXDemo.tscn") as PackedScene).instantiate()
	root.add_child(bench)
	# Checker so the shockwave / pulse screen distortion has something to bend.
	var checker := Node2D.new()
	bench.add_child(checker)
	for y: int in 12:
		for x: int in 20:
			if (x + y) % 2 == 0:
				var r := ColorRect.new()
				r.color = Color(1, 1, 1, 0.06)
				r.position = Vector2(x * 64, y * 64)
				r.size = Vector2(64, 64)
				checker.add_child(r)
	var layer := CanvasLayer.new()
	layer.layer = 5
	root.add_child(layer)
	var cell: Vector2 = Vector2(320, 360)
	for i: int in IDS.size():
		var id: StringName = IDS[i]
		if id == &"screen_pulse" and OS.get_cmdline_user_args().has("--no-pulse"):
			continue
		var node: VFXEffect2D = (load(VFXRegistry.scene_path(id, VFXRegistry.SPACE_SCREEN)) as PackedScene).instantiate() as VFXEffect2D
		node.auto_play = false
		node.free_on_finish = false
		var centre: Vector2 = Vector2((i % 4) * cell.x + cell.x * 0.5, (i / 4) * cell.y + cell.y * 0.5)
		node.position = centre
		if id == &"screen_pulse":
			node.position = Vector2(1120, 540)
		else:
			node.size_px = minf(node.size_px, 300.0)
		layer.add_child(node)
		# No play(): its tween would keep moving progress. Push the uniforms and freeze it instead.
		VFXParams.apply_to_material(node.get_material_instance(), node.color, node.secondary_color, node.intensity, 3.0 + i, {})
		node.set_progress(PROGRESS)
		VFXParticles.start(node.get_particles())
		var lbl := Label.new()
		lbl.text = str(id)
		lbl.position = centre + Vector2(-cell.x * 0.45, cell.y * 0.38)
		layer.add_child(lbl)
	for _i: int in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: Error = img.save_png(ProjectSettings.globalize_path(OUT))
	print("contact_sheet: ", OUT, " -> ", error_string(err), " ", img.get_size())
	quit(0)
