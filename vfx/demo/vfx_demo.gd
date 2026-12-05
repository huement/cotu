# res://vfx/demo/vfx_demo.gd
extends Node2D
## Interactive VFX test bench (F6 this scene). Uses the VFXManager autoload.
##   1 fire  2 ice  3 arcane  4 lightning  5 slash  6 charge  7 shockwave  8 chromatic pulse
##   Q/W/E/R = SignalBus spell flow for FIRE/WATER/BOLT/LIFE (charge -> burst -> pulse)
##   A = sword hit (slash + hit-stop)   S = staff bash (shockwave + pulse)
##   Z/X/C/V/B/N = templates overdrive_strike / shadow_flurry / blade_storm (3 enemies) /
##                 fire_bolt / static_nova (3 enemies) / purr_heal
##   Left click = play the selected effect at the mouse.

const KEYS: Dictionary = {
	KEY_1: &"fire_burst", KEY_2: &"ice_burst", KEY_3: &"arcane_burst", KEY_4: &"lightning_burst",
	KEY_5: &"slash_arc", KEY_6: &"charge_circle", KEY_7: &"shockwave", KEY_8: &"screen_pulse",
}

const TEMPLATE_KEYS: Dictionary = {
	KEY_Z: ["overdrive_strike", 1], KEY_X: ["shadow_flurry", 1], KEY_C: ["blade_storm", 3],
	KEY_V: ["fire_bolt", 1], KEY_B: ["static_nova", 3], KEY_N: ["purr_heal", 1],
}

var _selected: StringName = &"fire_burst"

@onready var _label: Label = %Info as Label


func _ready() -> void:
	_refresh_label()


func _manager() -> Node:
	return get_node_or_null(^"/root/VFXManager")


func _unhandled_input(event: InputEvent) -> void:
	var mgr: Node = _manager()
	if mgr == null:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if KEYS.has(key.keycode):
			_selected = KEYS[key.keycode] as StringName
			mgr.call(&"play_screen", _selected, Vector2(0.5, 0.45))
		else:
			_debug_combat(mgr, key.keycode)
		_refresh_label()
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		mgr.call(&"play", _selected, mb.position)


func _debug_combat(mgr: Node, keycode: Key) -> void:
	# Drives the manager's own handlers so the bench never starts a real battle.
	mgr.call(&"_on_combat_started", null, [], "NORTH")
	match keycode:
		KEY_Q:
			mgr.call(&"_on_spell_vfx_requested", "FIRE", ItemData.ElementalBase.FIRE)
		KEY_W:
			mgr.call(&"_on_spell_vfx_requested", "ICE", ItemData.ElementalBase.WATER)
		KEY_E:
			mgr.call(&"_on_spell_vfx_requested", "BOLT", ItemData.ElementalBase.BOLT)
		KEY_R:
			mgr.call(&"_on_spell_vfx_requested", "LIFE", ItemData.ElementalBase.LIFE)
		KEY_A:
			mgr.call(&"_on_weapon_swing_requested", "sword_swing")
			mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 10)
		KEY_S:
			mgr.call(&"_on_weapon_swing_requested", "staff_bash")
			mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 10)


		_:
			if TEMPLATE_KEYS.has(keycode):
				_play_template(mgr, str(TEMPLATE_KEYS[keycode][0]), int(TEMPLATE_KEYS[keycode][1]))


## Same signal order as CombatManager: ability announced, swing, wind-up, then each hit lands.
func _play_template(mgr: Node, id: String, enemies: int) -> void:
	var skill := SkillData.new()
	skill.vfx_sequence = VFXSequence.load_by_id(id)
	mgr.call(&"_on_ability_vfx_started", skill, true, enemies)
	mgr.call(&"_on_weapon_swing_requested", "katana_swing")
	await get_tree().create_timer(0.35).timeout
	for i: int in enemies:
		mgr.call(&"_on_enemy_damaged_visual", "enemy_%d" % i, 10)


func _refresh_label() -> void:
	if _label != null:
		_label.text = "1-8 effects | Q/W/E/R spells | A sword | S bash | Z-N templates | click = %s" % _selected
