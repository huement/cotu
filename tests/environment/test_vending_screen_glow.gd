# res://tests/environment/test_vending_screen_glow.gd
extends GutTest

const VENDING_SCENE: PackedScene = preload("res://Scenes/Objects/VendingMachine.tscn")


func _make_glow() -> VendingScreenGlow:
	var vm: Node3D = VENDING_SCENE.instantiate() as Node3D
	var glow: VendingScreenGlow = vm.get_node("ScreenGlow") as VendingScreenGlow
	glow.flicker_seed = 1234
	add_child_autofree(vm)
	return glow


func test_finds_both_keypad_screens() -> void:
	var glow: VendingScreenGlow = _make_glow()
	var screens: Array[MeshInstance3D] = glow.get_screens()
	assert_eq(screens.size(), 2)
	for mesh: MeshInstance3D in screens:
		assert_true(mesh.material_override is ShaderMaterial, "%s gets the screen shader" % mesh.name)
	assert_ne(screens[0].material_override, screens[1].material_override, "each screen flickers on its own material")


func test_flicker_changes_power_over_time() -> void:
	var glow: VendingScreenGlow = _make_glow()
	var mat: ShaderMaterial = glow.get_screens()[0].material_override as ShaderMaterial
	var seen: Dictionary = {}
	for i: int in range(240):
		glow._process(1.0 / 60.0)
		seen[snappedf(float(mat.get_shader_parameter(&"power")), 0.01)] = true
	assert_gt(seen.size(), 5, "screen brightness varies")


func test_unpowered_hides_screens_and_light() -> void:
	var glow: VendingScreenGlow = _make_glow()
	glow.powered = false
	for mesh: MeshInstance3D in glow.get_screens():
		assert_false(mesh.visible)
	assert_false(glow.light.visible)
	glow.powered = true
	assert_true(glow.light.visible)
