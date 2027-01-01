# res://vfx/VFXRegistry.gd
class_name VFXRegistry
extends RefCounted
## Pure data + mapping for the shader VFX: effect id -> scenes, and combat signal payloads
## (spell animation names, ItemData.ElementalBase, weapon swing clips) -> effect id + params.
## No scene tree, no autoloads: unit-tested in tests/vfx/test_vfx_registry.gd.

const FIRE_BURST: StringName = &"fire_burst"
const ICE_BURST: StringName = &"ice_burst"
const ARCANE_BURST: StringName = &"arcane_burst"
const SLASH_ARC: StringName = &"slash_arc"
const CHARGE_CIRCLE: StringName = &"charge_circle"
const SHOCKWAVE: StringName = &"shockwave"
const LIGHTNING_BURST: StringName = &"lightning_burst"
## Full-screen chromatic aberration + punch pulse (screen space only).
const SCREEN_PULSE: StringName = &"screen_pulse"

## Screen space = canvas_item scene on VFXManager's CanvasLayer; world space = spatial billboard.
const SPACE_SCREEN: StringName = &"screen"
const SPACE_WORLD: StringName = &"world"

## effect id -> { "screen": scene path, "world": scene path, "duration": seconds }
const EFFECTS: Dictionary = {
	&"enemy_cast": {"screen": "res://vfx/effects/enemy_cast.tscn", "world": "", "duration": 0.35},
	&"witch_hex": {"screen": "res://vfx/effects/witch_hex.tscn", "world": "", "duration": 0.85},
	&"fire_burst": {"screen": "res://vfx/effects/fire_burst.tscn", "world": "res://vfx/effects/fire_burst_3d.tscn", "duration": 0.75},
	&"ice_burst": {"screen": "res://vfx/effects/ice_burst.tscn", "world": "res://vfx/effects/ice_burst_3d.tscn", "duration": 0.8},
	&"arcane_burst": {"screen": "res://vfx/effects/arcane_burst.tscn", "world": "res://vfx/effects/arcane_burst_3d.tscn", "duration": 0.9},
	&"slash_arc": {"screen": "res://vfx/effects/slash_arc.tscn", "world": "res://vfx/effects/slash_arc_3d.tscn", "duration": 0.4},
	&"charge_circle": {"screen": "res://vfx/effects/charge_circle.tscn", "world": "res://vfx/effects/charge_circle_3d.tscn", "duration": 0.9},
	&"shockwave": {"screen": "res://vfx/effects/shockwave.tscn", "world": "res://vfx/effects/shockwave_3d.tscn", "duration": 0.55},
	&"lightning_burst": {"screen": "res://vfx/effects/lightning_burst.tscn", "world": "res://vfx/effects/lightning_burst_3d.tscn", "duration": 0.6},
	&"screen_pulse": {"screen": "res://vfx/effects/screen_pulse.tscn", "world": "", "duration": 0.35},
}

## Spell `animation` column (Data/Spells.csv) -> effect. Checked before the element.
const SPELL_ANIM_EFFECTS: Dictionary = {
	"FIRE": &"fire_burst",
	"FLAME": &"fire_burst",
	"BURN": &"fire_burst",
	"WATER": &"ice_burst",
	"ICE": &"ice_burst",
	"FROST": &"ice_burst",
	"FREEZE": &"ice_burst",
	"BLIZZARD": &"ice_burst",
	"EARTH": &"shockwave",
	"QUAKE": &"shockwave",
	"AIR": &"arcane_burst",
	"BOLT": &"lightning_burst",
	"LIGHTNING": &"lightning_burst",
	"THUNDER": &"lightning_burst",
	"SHOCK": &"lightning_burst",
	"DARK": &"arcane_burst",
	"LIFE": &"arcane_burst",
	"SMOKE": &"arcane_burst",
	"ARCANE": &"arcane_burst",
	"OVERDRIVE": &"slash_arc",
	"KINETIC_SLAM": &"shockwave",
	"SHADOW_STEP": &"arcane_burst",
	"BLADE_STORM": &"slash_arc",
	"SEISMIC_PALM": &"lightning_burst",
	"TARGET_LOCK": &"lightning_burst",
	"ACID_SPIT": &"fire_burst",
	"FERAL_POUNCE": &"slash_arc",
	"PURR_HEAL": &"arcane_burst",
}

## Spell/skill anim names with their own palette (or overriding element colour).
const SPELL_ANIM_COLORS: Dictionary = {
	"SMOKE": Color(0.62, 0.6, 0.66),
	"OVERDRIVE": Color(1.0, 0.78, 0.2),
	"KINETIC_SLAM": Color(1.0, 0.58, 0.18),
	"SHADOW_STEP": Color(0.62, 0.16, 0.92),
	"BLADE_STORM": Color(0.35, 0.92, 1.0),
	"SEISMIC_PALM": Color(0.45, 0.9, 1.0),
	"TARGET_LOCK": Color(1.0, 0.28, 0.22),
	"ACID_SPIT": Color(0.45, 1.0, 0.18),
	"FERAL_POUNCE": Color(1.0, 0.24, 0.18),
	"PURR_HEAL": Color(0.32, 0.98, 0.55),
}

## Weapon swing clip keywords (CombatManager._emit_weapon_swing / ItemData.swing_anim).
## Order matters: blunt / ranged / thrown are checked before the blade words, because
## e.g. "unarmed_swing" contains "swing".
const THROW_WORDS: PackedStringArray = ["throw", "potion", "flask", "bomb"]
const BLUNT_WORDS: PackedStringArray = ["unarmed", "punch", "fist", "kick", "bash", "staff", "hammer", "mace", "club", "maul", "lute"]
const RANGED_WORDS: PackedStringArray = ["bow", "shot", "arrow", "gun", "sling"]
const BLADE_WORDS: PackedStringArray = ["sword", "slash", "katana", "blade", "dagger", "knife", "axe", "claw", "scythe", "spear", "swing", "cut"]


static func effect_ids(table: Dictionary = EFFECTS) -> Array[StringName]:
	var ids: Array[StringName] = []
	for k: Variant in table.keys():
		ids.append(StringName(str(k)))
	ids.sort()
	return ids


static func has_effect(effect_id: StringName, table: Dictionary = EFFECTS) -> bool:
	return table.has(effect_id)


## Scene path for an effect in a space; "" when unknown. Falls back to the other space's scene
## when an entry only defines one.
static func scene_path(effect_id: StringName, space: StringName, table: Dictionary = EFFECTS) -> String:
	if not table.has(effect_id):
		return ""
	var entry: Dictionary = table[effect_id] as Dictionary
	var key: String = str(space)
	if entry.has(key) and not str(entry[key]).is_empty():
		return str(entry[key])
	var other: String = str(SPACE_WORLD) if space == SPACE_SCREEN else str(SPACE_SCREEN)
	return str(entry.get(other, ""))


static func default_duration(effect_id: StringName, table: Dictionary = EFFECTS) -> float:
	if not table.has(effect_id):
		return 0.6
	var entry: Dictionary = table[effect_id] as Dictionary
	return float(entry.get("duration", 0.6))


## Which space `at` lives in. params["space"] (&"screen" / &"world") overrides.
## Vector2 / CanvasItem / null -> screen. Vector3 / Node3D -> world. String (enemy id) -> world.
static func resolve_space(at: Variant, params: Dictionary = {}) -> StringName:
	if params.has("space"):
		var forced: StringName = StringName(str(params["space"]))
		if forced == SPACE_SCREEN or forced == SPACE_WORLD:
			return forced
	if at is Vector3 or at is Node3D:
		return SPACE_WORLD
	if at is String or at is StringName:
		return SPACE_WORLD
	return SPACE_SCREEN


# ------------------------------------------------------------------------------
# Elements / spells
# ------------------------------------------------------------------------------

static func effect_for_element(element: int) -> StringName:
	match element:
		ItemData.ElementalBase.FIRE:
			return FIRE_BURST
		ItemData.ElementalBase.WATER:
			return ICE_BURST
		ItemData.ElementalBase.EARTH:
			return SHOCKWAVE
		ItemData.ElementalBase.BOLT:
			return LIGHTNING_BURST
		_:
			return ARCANE_BURST


## Default palette for elemental shader effects.
## Returns VFXParams.KEEP_COLOR for NONE (use the shader's own palette).
static func color_for_element(element: int) -> Color:
	match element:
		ItemData.ElementalBase.FIRE:
			return Color(1.0, 0.45, 0.1)
		ItemData.ElementalBase.WATER:
			return Color(0.45, 0.8, 1.0)
		ItemData.ElementalBase.EARTH:
			return Color(0.55, 0.75, 0.3)
		ItemData.ElementalBase.AIR:
			return Color(0.6, 0.9, 1.0)
		ItemData.ElementalBase.BOLT:
			return Color(1.0, 0.9, 0.2)
		ItemData.ElementalBase.DARK:
			return Color(0.6, 0.15, 0.85)
		ItemData.ElementalBase.LIFE:
			return Color(0.3, 0.95, 0.5)
		_:
			return VFXParams.KEEP_COLOR


## "" when the spell anim name is not a known burst keyword.
static func effect_for_spell_anim(anim_name: String) -> StringName:
	var key: String = anim_name.strip_edges().to_upper()
	if SPELL_ANIM_EFFECTS.has(key):
		return SPELL_ANIM_EFFECTS[key] as StringName
	return &""


## Effect for SignalBus.spell_vfx_requested: anim keyword first, then element.
static func spell_effect(anim_name: String, element: int) -> StringName:
	var by_anim: StringName = effect_for_spell_anim(anim_name)
	if by_anim != &"":
		return by_anim
	return effect_for_element(element)


## Params for the spell burst (and its charge circle): element colour, or the anim's own palette.
static func spell_params(anim_name: String, element: int) -> Dictionary:
	var params: Dictionary = {}
	var key: String = anim_name.strip_edges().to_upper()
	var c: Color = color_for_element(element)
	if SPELL_ANIM_COLORS.has(key):
		c = SPELL_ANIM_COLORS[key] as Color
	if c.a > 0.0:
		params["color"] = c
	if effect_for_spell_anim(key) == SLASH_ARC:
		params["scale"] = 1.65
		params["duration"] = 0.5
	elif key in ["KINETIC_SLAM", "SEISMIC_PALM"]:
		params["scale"] = 1.45
	return params


## Spells and skills that land on the party (heals / buffs): the burst plays over the party, not the enemies.
static func spell_lands_on_party(anim_name: String, element: int) -> bool:
	var key: String = anim_name.strip_edges().to_upper()
	return key in ["LIFE", "PURR_HEAL"] or (key.is_empty() and element == ItemData.ElementalBase.LIFE)


## Strength (0 = none) of the full-screen chromatic pulse that accompanies a spell burst.
## Heavy elements punch the screen; heals and smoke do not.
static func spell_pulse_strength(anim_name: String, element: int) -> float:
	if spell_lands_on_party(anim_name, element):
		return 0.0
	var key: String = anim_name.strip_edges().to_upper()
	if key in ["OVERDRIVE", "KINETIC_SLAM", "SEISMIC_PALM", "BLADE_STORM"]:
		return 0.85
	match spell_effect(anim_name, element):
		LIGHTNING_BURST:
			return 1.0
		SHOCKWAVE, FIRE_BURST:
			return 0.7
		ICE_BURST:
			return 0.5
		_:
			return 0.0 if key == "SMOKE" else 0.45


# ------------------------------------------------------------------------------
# Weapons
# ------------------------------------------------------------------------------

## "blade" | "blunt" | "ranged" | "throw" | "" for a weapon swing clip name.
static func swing_kind(anim_name: String) -> String:
	var n: String = anim_name.strip_edges().to_lower()
	if n.is_empty() or n == "none":
		return ""
	if _contains_any(n, THROW_WORDS):
		return "throw"
	if _contains_any(n, BLUNT_WORDS):
		return "blunt"
	if _contains_any(n, RANGED_WORDS):
		return "ranged"
	if _contains_any(n, BLADE_WORDS):
		return "blade"
	# Unknown custom clips (ItemData.swing_anim) are usually blades.
	return "blade"


## Effect to play when SignalBus.weapon_impact_occurred follows a swing; "" = none
## (thrown items have their own ThrowAnimator / potion visuals).
static func impact_effect_for_swing(anim_name: String) -> StringName:
	match swing_kind(anim_name):
		"blade":
			return SLASH_ARC
		"blunt", "ranged":
			return SHOCKWAVE
		_:
			return &""


static func impact_params_for_swing(anim_name: String) -> Dictionary:
	match swing_kind(anim_name):
		"blunt":
			return {"scale": 0.9, "color": Color(1.0, 0.9, 0.75)}
		"ranged":
			return {"scale": 0.55, "duration": 0.4}
		"blade":
			return {"scale": 1.0}
		_:
			return {}


static func _contains_any(haystack: String, words: PackedStringArray) -> bool:
	for w: String in words:
		if haystack.contains(w):
			return true
	return false
