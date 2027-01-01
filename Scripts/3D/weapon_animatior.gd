# res://Scripts/3D/weapon_animatior.gd
extends Node3D
class_name WeaponAnimator
## First-person weapon swings in battle (child of the player Camera3D).
##
## CombatManager emits SignalBus.weapon_swing_requested(anim_name) once per strike; this node shows
## the model for that clip and plays it on %AnimationPlayer. A strike that repeats the clip that is
## still playing (2nd Strike with a 2H weapon, Dual Flask) restarts it, so every hit is visible.
##
## Models: each clip shows the first Pivot child listed for it in SWING_MODELS. A model node missing
## from the scene is built at runtime from MODEL_FILES (when the .glb exists), so a new weapon model
## only needs its file in resources/Weapons/. A clip missing from the AnimationPlayer falls back
## through CLIP_FALLBACKS (knife_swing -> dagger_swing -> sword_swing).
##
## Shield: SignalBus.shield_raise_requested (Defend / blocking with a shield equipped) raises
## ShieldModel. Plays the "shield_raise" clip when the AnimationPlayer has one, else a code tween.

signal animation_completed
signal weapon_impact

## Clip -> model node names under Pivot, in order of preference.
const SWING_MODELS: Dictionary = {
	"sword_swing": ["SwordModel"],
	"katana_swing": ["KatanaModel", "SwordModel"],
	"knife_swing": ["KnifeModel", "DaggerModel", "KatanaModel", "SwordModel"],
	"dagger_swing": ["DaggerModel", "KnifeModel", "KatanaModel", "SwordModel"],
	"ax_swing": ["AxModel", "SwordModel"],
	"claw_swing": ["ClawModel"],
	"lance_swing": ["LanceModel"],
	"lute_swing": ["LuteModel"],
	"staff_bash": ["StaffModel"],
	"crescent_staff_bash": ["CrescentStaffModel", "StaffModel"],
	"bow_shot": ["BowModel"],
	"potion_throw": ["PotionModel"],
	"unarmed_swing": ["UnarmedModel"],
}

## Model node -> .glb built under Pivot at runtime when the scene has no such node.
## [path, uniform scale]
const MODEL_FILES: Dictionary = {
	"AxModel": ["res://resources/Weapons/bloody_ax.glb", 0.45],
	"KnifeModel": ["res://resources/Weapons/throwing_knife.glb", 0.6],
}
const SHIELD_MODEL_FILE: String = "res://resources/Weapons/shield.glb"
const SHIELD_MODEL_SCALE: float = 0.5

## Clip -> clip to try when the AnimationPlayer doesn't have it (sword_swing is the last resort).
const CLIP_FALLBACKS: Dictionary = {
	"knife_swing": "dagger_swing",
	"dagger_swing": "katana_swing",
	"ax_swing": "sword_swing",
	"crescent_staff_bash": "staff_bash",
}

const SHIELD_CLIP: String = "shield_raise"
## Code-driven shield raise (used when the AnimationPlayer has no SHIELD_CLIP).
const SHIELD_HIDDEN_POS: Vector3 = Vector3(-0.35, -0.9, -0.7)
const SHIELD_RAISED_POS: Vector3 = Vector3(-0.18, -0.28, -0.75)
const SHIELD_HIDDEN_ROT: Vector3 = Vector3(-0.6, 0.5, 0.2)
const SHIELD_RAISED_ROT: Vector3 = Vector3(0.05, 0.25, 0.0)
const SHIELD_RAISE_TIME: float = 0.14
const SHIELD_HOLD_TIME: float = 0.45
const SHIELD_LOWER_TIME: float = 0.2

@onready var animation_player: AnimationPlayer = %AnimationPlayer
@onready var pivot: Node3D = $Pivot
@onready var explosion_sprite: Sprite3D = $ExplosionSprite if has_node("ExplosionSprite") else null

var _models: Dictionary = {} # node name -> Node3D (or null when the model doesn't exist)
var _shield_pivot: Node3D = null
var _shield_tween: Tween = null
var _shield_up: bool = false


func _ready() -> void:
	visible = false
	_hide_all_weapons()

	if animation_player:
		animation_player.animation_finished.connect(_on_animation_player_animation_finished)

	if is_instance_valid(SignalBus):
		if SignalBus.has_signal(&"weapon_swing_requested"):
			SignalBus.weapon_swing_requested.connect(play_swing)
		if SignalBus.has_signal(&"shield_raise_requested"):
			SignalBus.shield_raise_requested.connect(play_shield_raise)


## The model node for `node_name` under Pivot; built from MODEL_FILES on first use. null if none.
func _get_model(node_name: String) -> Node3D:
	if _models.has(node_name):
		return _models[node_name] as Node3D
	var model: Node3D = null
	if is_instance_valid(pivot):
		model = pivot.get_node_or_null(node_name) as Node3D
		if model == null and MODEL_FILES.has(node_name):
			var entry: Array = MODEL_FILES[node_name] as Array
			model = _instance_model(str(entry[0]), float(entry[1]), node_name)
			if model != null:
				pivot.add_child(model)
	_models[node_name] = model
	return model


func _instance_model(path: String, model_scale: float, node_name: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		return null
	var holder := Node3D.new()
	holder.name = node_name
	holder.visible = false
	var inst: Node3D = scene.instantiate() as Node3D
	if inst != null:
		inst.scale = Vector3.ONE * model_scale
		holder.add_child(inst)
	return holder


func _hide_all_weapons() -> void:
	if is_instance_valid(pivot):
		for child: Node in pivot.get_children():
			if child is Node3D:
				(child as Node3D).visible = false
	if is_instance_valid(explosion_sprite):
		explosion_sprite.visible = false


func trigger_impact() -> void:
	weapon_impact.emit()
	if is_instance_valid(SignalBus):
		if SignalBus.has_signal(&"camera_shake_requested"):
			SignalBus.camera_shake_requested.emit(0.5)
		if SignalBus.has_signal(&"weapon_impact_occurred"):
			SignalBus.weapon_impact_occurred.emit()


## The clip the AnimationPlayer will actually play for `anim_name` ("" if it has none at all).
func resolve_clip(anim_name: String) -> String:
	if not is_instance_valid(animation_player):
		return ""
	var clip: String = anim_name
	var guard: int = 0
	while not clip.is_empty() and not animation_player.has_animation(clip) and guard < 8:
		clip = str(CLIP_FALLBACKS.get(clip, ""))
		guard += 1
	if clip.is_empty() or not animation_player.has_animation(clip):
		clip = "sword_swing"
	return clip if animation_player.has_animation(clip) else ""


func play_swing(anim_name: String = "sword_swing") -> void:
	var target_anim: String = resolve_clip(anim_name)
	if target_anim.is_empty():
		return

	_hide_all_weapons()
	# Pick the model from the clip that was asked for (an ax_swing that falls back to sword_swing
	# still shows the ax), then from the clip that plays.
	var model: Node3D = _first_model(anim_name)
	if model == null:
		model = _first_model(target_anim)
	if model != null:
		model.visible = true

	visible = true
	# Same clip still playing (multi-hit attack): restart it so each hit gets its own swing.
	if animation_player.is_playing():
		animation_player.stop()
	animation_player.play(target_anim)


func _first_model(anim_name: String) -> Node3D:
	var names: Array = SWING_MODELS.get(anim_name, ["SwordModel"]) as Array
	for n: Variant in names:
		var model: Node3D = _get_model(str(n))
		if model != null:
			return model
	return null


# ------------------------------------------------------------------------------
# Shield
# ------------------------------------------------------------------------------
func _get_shield_pivot() -> Node3D:
	if is_instance_valid(_shield_pivot):
		return _shield_pivot
	_shield_pivot = get_node_or_null("ShieldPivot") as Node3D
	if _shield_pivot == null:
		var model: Node3D = _instance_model(SHIELD_MODEL_FILE, SHIELD_MODEL_SCALE, "ShieldModel")
		if model == null:
			return null
		model.visible = true
		_shield_pivot = Node3D.new()
		_shield_pivot.name = "ShieldPivot"
		_shield_pivot.add_child(model)
		add_child(_shield_pivot)
	_shield_pivot.visible = false
	return _shield_pivot


## Raises the equipped shield in front of the camera, holds it, then lowers it.
func play_shield_raise() -> void:
	var shield: Node3D = _get_shield_pivot()
	if shield == null:
		return
	visible = true
	_shield_up = true
	shield.visible = true

	if is_instance_valid(animation_player) and animation_player.has_animation(SHIELD_CLIP) and not animation_player.is_playing():
		animation_player.play(SHIELD_CLIP)
		return

	if _shield_tween != null and _shield_tween.is_valid():
		_shield_tween.kill()
	shield.position = SHIELD_HIDDEN_POS
	shield.rotation = SHIELD_HIDDEN_ROT
	_shield_tween = create_tween()
	_shield_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_shield_tween.tween_property(shield, "position", SHIELD_RAISED_POS, SHIELD_RAISE_TIME)
	_shield_tween.parallel().tween_property(shield, "rotation", SHIELD_RAISED_ROT, SHIELD_RAISE_TIME)
	_shield_tween.tween_interval(SHIELD_HOLD_TIME)
	_shield_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_shield_tween.tween_property(shield, "position", SHIELD_HIDDEN_POS, SHIELD_LOWER_TIME)
	_shield_tween.parallel().tween_property(shield, "rotation", SHIELD_HIDDEN_ROT, SHIELD_LOWER_TIME)
	_shield_tween.tween_callback(_on_shield_lowered)


func _on_shield_lowered() -> void:
	_shield_up = false
	if is_instance_valid(_shield_pivot):
		_shield_pivot.visible = false
	if not (is_instance_valid(animation_player) and animation_player.is_playing()):
		visible = false


func _on_animation_player_animation_finished(anim_name: StringName) -> void:
	if str(anim_name) == SHIELD_CLIP:
		_on_shield_lowered()
		return
	_hide_all_weapons()
	if not _shield_up:
		visible = false
	animation_completed.emit()
	if is_instance_valid(SignalBus):
		if SignalBus.has_signal(&"weapon_animation_finished"):
			SignalBus.weapon_animation_finished.emit()
