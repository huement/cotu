# res://vfx/demo/vfx_demo.gd
extends Node2D
## Interactive VFX test bench (F6 this scene). Uses the VFXManager autoload.
##   1 fire  2 ice  3 arcane  4 lightning  5 slash  6 charge  7 shockwave  8 chromatic pulse
##   Q/W/E/R = SignalBus spell flow for FIRE/WATER/BOLT/LIFE (charge -> burst -> pulse)
##   A = sword hit (slash + hit-stop)   S = staff bash (shockwave + pulse)
##   Left click = play the selected effect at the mouse.

const KEYS: Dictionary = {
	KEY_1: &"fire_burst", KEY_2: &"ice_burst", KEY_3: &"arcane_burst", KEY_4: &"lightning_burst",
	KEY_5: &"slash_arc", KEY_6: &"charge_circle", KEY_7: &"shockwave", KEY_8: &"screen_pulse",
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
			mgr.call(&"_on_weapon_impact_occurred")
		KEY_S:
			mgr.call(&"_on_weapon_swing_requested", "staff_bash")
			mgr.call(&"_on_weapon_impact_occurred")


func _refresh_label() -> void:
	if _label != null:
		_label.text = "1-8 effects | Q/W/E/R spells | A sword | S bash | click = %s at mouse" % _selected
