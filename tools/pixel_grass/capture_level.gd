extends SceneTree
## Renders a level from the party's eye height, for before/after checks of the grass + ground.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 -s res://tools/pixel_grass/capture_level.gd -- \
##     <level.tscn> <out.png> <old|new> [marker=SpawnPoint] [yaw_deg=0] [pitch_deg=-8] [height=2] [time_of_day=0.5]
## old = legacy tuft mesh, no ground shader. new = pixel sprites + PixelGroundApplier.

const APPLIER_SCENE: String = "res://Shaders/environment/PixelGroundApplier.tscn"
const LEGACY_TUFT: String = "res://resources/meshes/grass_tuft.tres"


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 3:
		push_error("capture_level: need <level> <out> <old|new>")
		quit(1)
		return
	var packed: PackedScene = load(args[0]) as PackedScene
	if packed == null:
		push_error("capture_level: cannot load %s" % args[0])
		quit(1)
		return
	var level: Node = packed.instantiate()
	var mode: String = args[2]
	var marker_name: String = args[3] if args.size() > 3 else "SpawnPoint"
	var yaw: float = float(args[4]) if args.size() > 4 else 0.0
	var pitch: float = float(args[5]) if args.size() > 5 else -8.0
	var height: float = float(args[6]) if args.size() > 6 else 2.0
	var time_of_day: float = float(args[7]) if args.size() > 7 else 0.5
	var cycle: Node = level.get_node_or_null("DayLightCycle")
	var game_state: Node = root.get_node_or_null("GameState")
	if game_state != null and "world_time" in game_state:
		game_state.set("world_time", time_of_day)
	if cycle != null:
		cycle.set("time_of_day", time_of_day)
		cycle.set("day_duration", 1.0e9)

	var scatter: Node = level.get_node_or_null("GrassScatter")
	var applier: Node = level.find_child("PixelGroundApplier", true, false)
	if mode == "old":
		if scatter != null:
			scatter.set("style", 1)
			scatter.set("grass_mesh", load(LEGACY_TUFT))
		if applier != null:
			applier.set("enabled", false)
	elif applier == null:
		var added: Node = (load(APPLIER_SCENE) as PackedScene).instantiate()
		level.add_child(added)
		added.owner = level

	root.add_child(level)
	var marker: Node3D = level.find_child(marker_name, true, false) as Node3D
	var cam := Camera3D.new()
	cam.fov = 75.0
	level.add_child(cam)
	var origin: Vector3 = marker.global_position if marker != null else Vector3.ZERO
	var basis: Basis = marker.global_basis.orthonormalized() if marker != null else Basis.IDENTITY
	cam.global_position = origin + Vector3(0.0, height, 0.0)
	cam.global_basis = basis * Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0.0))
	cam.current = true
	for _i: int in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var err: Error = img.save_png(args[1])
	print("capture_level: ", args[1], " -> ", error_string(err))
	quit(0)
