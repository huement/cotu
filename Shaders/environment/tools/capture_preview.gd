extends SceneTree
## Renders the preview scene to PNGs (needs a real GL context, e.g. under xvfb):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 -s res://Shaders/environment/tools/capture_preview.gd
## Writes preview.png (overview, original left / pixel right) and preview_fp.png (eye height).

const PREVIEW_SCENE: String = "res://Shaders/environment/preview/PixelGroundPreview.tscn"
const OUT_OVERVIEW: String = "res://Shaders/environment/preview.png"
const OUT_FIRST_PERSON: String = "res://Shaders/environment/preview_fp.png"


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: Node = (load(PREVIEW_SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(8)
	_save(OUT_OVERVIEW)
	var fp_cam: Camera3D = scene.get_node("FirstPersonCamera") as Camera3D
	fp_cam.current = true
	await _frames(8)
	_save(OUT_FIRST_PERSON)
	quit(0)


func _frames(count: int) -> void:
	for _i: int in count:
		await process_frame
	await RenderingServer.frame_post_draw


func _save(path: String) -> void:
	var img: Image = root.get_texture().get_image()
	var err: Error = img.save_png(ProjectSettings.globalize_path(path))
	print("capture_preview: ", path, " -> ", error_string(err), " ", img.get_size())
