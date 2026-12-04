extends SceneTree
## Renders one VFX template mid-play to a PNG (needs a GL context, e.g. xvfb):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 -s res://vfx/tools/capture_template.gd -- overdrive_strike 0.3 3
## Args: template id, seconds after the hit lands, enemies hit. Writes user://template_<id>.png.


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "overdrive_strike"
	var at: float = float(args[1]) if args.size() > 1 else 0.3
	var enemies: int = int(args[2]) if args.size() > 2 else 1
	root.add_child((load("res://vfx/demo/VFXDemo.tscn") as PackedScene).instantiate())
	var mgr: Node = root.get_node(^"VFXManager")
	mgr.call(&"_on_combat_started", null, [], "NORTH")
	for _i: int in 4:
		await process_frame
	var skill := SkillData.new()
	skill.vfx_sequence = VFXSequence.load_by_id(id)
	mgr.call(&"_on_ability_vfx_started", skill, true, enemies)
	mgr.call(&"_on_weapon_swing_requested", "katana_swing")
	for i: int in enemies:
		mgr.call(&"_on_enemy_damaged_visual", "enemy_%d" % i, 10)
	mgr.set(&"hit_stop_time_scale", 1.0)
	await create_timer(at, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var out: String = "user://template_%s.png" % id
	var err: Error = root.get_texture().get_image().save_png(out)
	print("capture_template: ", ProjectSettings.globalize_path(out), " -> ", error_string(err))
	quit(0)
