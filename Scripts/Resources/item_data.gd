# res://Scripts/Resources/item_data.gd
class_name ItemData
extends Resource

enum ItemType {
	MISC,
	WEAPON,
	ARMOR,
	POTION,
	CONSUMABLE,
	EQUIPMENT,
	QUEST,
}

enum TargetType {
	SINGLE_PARTY_MEMBER,
	ALL_PARTY,
	SINGLE_ENEMY,
	ALL_ENEMIES,
	NONE,
}

enum EquipmentSlot {
	NONE,
	BODY,
	ARMS,
	LEGS,
	FEET,
	LEFT_HAND,
	RIGHT_HAND,
	HEAD,
	BOTH_HANDS,
	ACCESSORY_1,
	ACCESSORY_2
}

enum WeaponType {
	NONE,
	BLADE,
	BASH,
	RANGED,
}

enum EffectElement {
	NONE,
	MAGIC,
	BLADE,
	RANGED,
	LIFE,
	BASH,
}

enum ElementalBase {
	NONE,
	FIRE,
	EARTH,
	WATER,
	AIR,
	LIFE,
	DARK,
	BOLT,
}

@export_group("Item Core Identity")
@export var item_id: String = ""
@export var item_name: String = "New Item"
@export_multiline var description: String = ""
@export var icon_path: String = ""
## Falls back to loading `icon_path` when no texture was baked into the .tres
## (most equipment/consumables only store the path), so UIs reading `item.icon` get the art.
@export var icon: Texture2D:
	get:
		if icon == null and not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			icon = load(icon_path) as Texture2D
		return icon
@export var item_type: ItemType = ItemType.MISC
@export var target_type: TargetType = TargetType.SINGLE_PARTY_MEMBER
@export var quantity: int = 1
@export var can_use_in_battle: bool = true
@export var can_use_in_field: bool = true

@export_group("Equipment & Combat Specifications")
@export var equipment_slot: EquipmentSlot = EquipmentSlot.NONE
@export var weapon_type: WeaponType = WeaponType.NONE
## Weapon reach: S = short melee (front->front), M = extended (lances/staves: back->front & front->back), L = long/ranged (any row).
@export_enum("S", "M", "L") var reach: String = "S"
@export var attack_bonus: int = 0
@export var defense_bonus: int = 0
@export var speed_bonus: int = 0
@export var evasion_bonus: int = 0
@export var credit_value: int = 0
@export var max_durability: int = 100
@export var current_durability: int = 100

@export_group("Consumables & Potions")
@export var is_consumable: bool = false
@export var heal_amount: int = 0
@export var energy_restore: int = 0
@export var stat_effect: Dictionary = { }
@export var mana_restore: int = 0
@export var health_restore: int = 0

@export_group("Magic & Special Effects")
@export var effects: String = ""
@export var effect_amount: float = 0.0
@export var effect_element: EffectElement = EffectElement.NONE
@export var effect_stat: String = ""
@export var attack_vfx: SpriteFrames
## First-person WeaponAnimator clip override (e.g. "katana_swing"). Empty = type default.
@export var swing_anim: String = ""
@export var granted_status_effects: Array[String] = []

@export_group("Throwing")
## Can be thrown at enemies from the battle ITEMS menu (throwing stars, knives, exploding potions...).
## Uses one from the stack. Power = attack_bonus (or effect_amount when attack_bonus is 0).
## DEX decides hit / crit; STR scales damage - see CombatMath.throw_*.
## target_type ALL_ENEMIES = hits every enemy (e.g. an exploding potion); anything else = one enemy.
@export var is_throwable: bool = false
@export var crafted_throwable: bool = false

@export_group("Torch")
## Light and flame colour of a carried torch. Transparent (alpha 0) = this item is not a torch.
@export var torch_color: Color = Color(0.0, 0.0, 0.0, 0.0)


func is_torch() -> bool:
	return torch_color.a > 0.0


## Throw animation for this item. swing_anim wins if it names a ThrowAnimator clip
## ("knife_throw", "star_throw", "big_potion_throw"); otherwise the name decides, and anything
## else (potions, grenades) keeps the WeaponAnimator "potion_throw".
func get_throw_anim() -> String:
	var custom: String = swing_anim.strip_edges()
	if not custom.is_empty():
		return custom
	var key: String = (item_name + " " + item_id).to_upper()
	if "SHURIKEN" in key or "STAR" in key:
		return "star_throw"
	if "KNIFE" in key or "DAGGER" in key or "DART" in key or "KUNAI" in key:
		return "knife_throw"
	return "potion_throw"

## Returns string key matching CharacterLoadoutPanel slot keys ("BODY", "LEFT_HAND", "RIGHT_HAND", etc.)
func get_slot_string() -> String:
	match equipment_slot:
		EquipmentSlot.BODY:
			return "BODY"
		EquipmentSlot.ARMS:
			return "ARMS"
		EquipmentSlot.LEGS:
			return "LEGS"
		EquipmentSlot.FEET:
			return "FEET"
		EquipmentSlot.LEFT_HAND:
			return "LEFT_HAND"
		EquipmentSlot.RIGHT_HAND, EquipmentSlot.BOTH_HANDS:
			return "RIGHT_HAND"
		EquipmentSlot.HEAD:
			return "HEAD"
		EquipmentSlot.ACCESSORY_1: 
			return "ACCESSORY_1"
		EquipmentSlot.ACCESSORY_2: 
			return "ACCESSORY_2"
		_:
			return ""


func can_be_used(in_combat: bool) -> bool:
	if is_throwable:
		return in_combat # thrown at enemies - battle only
	if is_torch():
		return not in_combat # lit from the pack, never used up
	var is_usable: bool = is_consumable or item_type == ItemType.CONSUMABLE or item_type == ItemType.POTION
	if not is_usable:
		return false
	return can_use_in_battle if in_combat else can_use_in_field


## Who this item targets in battle. Throwables always go at enemies (one, unless ALL_ENEMIES).
func get_battle_target_type() -> TargetType:
	if is_throwable and target_type != TargetType.ALL_ENEMIES:
		return TargetType.SINGLE_ENEMY
	return target_type


## True when this item occupies both hands (stored in RIGHT_HAND, blocks LEFT_HAND).
func is_two_handed() -> bool:
	return equipment_slot == EquipmentSlot.BOTH_HANDS


## True when this item is a weapon (explicit weapon_type or ItemType.WEAPON).
func is_weapon() -> bool:
	return weapon_type != WeaponType.NONE or item_type == ItemType.WEAPON


## True for a shield (an off-hand non-weapon whose id or name says shield / buckler).
## Drives the first-person shield raise on Defend and on blocked hits.
func is_shield() -> bool:
	if is_weapon() or equipment_slot != EquipmentSlot.LEFT_HAND:
		return false
	var key: String = (item_id + " " + item_name).to_lower()
	return key.contains("shield") or key.contains("buckler")


## The WeaponAnimator clip this item swings with ("" = let CombatManager pick by attack type).
## Old hand-made .tres copies (Lute.tres, SonicSynth.tres...) share an item_id with the
## CSV-compiled file but have no swing_anim, so fall back to the compiled copy, then to the name.
func get_swing_anim() -> String:
	var custom: String = swing_anim.strip_edges()
	if not custom.is_empty():
		return custom
	if not item_id.is_empty():
		var compiled_path: String = "res://Data/Items/Equipment/" + item_id.to_pascal_case() + ".tres"
		if compiled_path != resource_path and ResourceLoader.exists(compiled_path):
			var compiled: ItemData = load(compiled_path) as ItemData
			if compiled != null and compiled != self:
				custom = compiled.swing_anim.strip_edges()
				if not custom.is_empty():
					return custom
	var key: String = (item_id + " " + item_name).to_lower()
	if key.contains("lute"):
		return "lute_swing"
	return ""


## True for knives, daggers and short swords: they swing with the "knife_swing" clip by default.
func is_knife() -> bool:
	if weapon_type != WeaponType.BLADE or is_two_handed():
		return false
	var key: String = (item_id + " " + item_name).to_lower()
	for word: String in ["dagger", "knife", "wakizashi", "short sword", "shortsword", "dirk", "stiletto"]:
		if key.contains(word):
			return true
	return false


## Base power of a thrown item (before STR / defence): attack_bonus, else effect_amount, else 1.
func get_throw_power() -> int:
	if attack_bonus > 0:
		return attack_bonus
	return maxi(1, roundi(effect_amount))
