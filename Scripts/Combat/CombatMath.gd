# res://Scripts/Combat/CombatMath.gd
class_name CombatMath
extends RefCounted
## Pure combat formulas. Static, no randomness of their own (SpellData.calculate_potency may roll), no logging, no SignalBus, no scene tree.
## CombatManager owns state (guards, tuning exports) and passes it in; it also does the logging.
## Tests: res://tests/combat/test_combat_math.gd

## Multiplier for back-row targets, back-row melee attackers and guarding party members.
const ROW_GUARD_MULT: float = 0.5
## Minimum fraction of raw ATK dealt before row/guard/resist so light hits & 2nd strikes stay useful vs high DEF.
const PHYSICAL_MIN_DAMAGE_FLOOR: float = 0.25
## Inherent armor pierce granted by BOTH_HANDS weapons (stacks with explicit Pierce items, clamped to 1.0).
const TWO_HANDED_BASE_PIERCE: float = 0.15
## Power multiplier for a 2H weapon's 2nd Strike follow-up hit.
const TWO_HANDED_SECOND_STRIKE_MULT: float = 0.75
## Physical accuracy vs evasion hit-check tuning.
const PHYSICAL_BASE_ACCURACY: int = 85
const PHYSICAL_MIN_HIT: float = 0.35
const PHYSICAL_MAX_HIT: float = 0.98
## Main-hand & enemy physical crit tuning (matches CharacterStatsPanel CRT% formula).
const PHYSICAL_CRIT_BASE: float = 0.05
const PHYSICAL_CRIT_MAX: float = 0.40
const PHYSICAL_CRIT_MULT: float = 1.5
## Ability rank scaling: +10% potency per rank above 1 (Rank 1 = 1.0x, Rank 2 = 1.1x...).
const ABILITY_RANK_BONUS_PER_RANK: float = 0.10
## Dual-wield off-hand crit tuning (DEX-scaled).
const OFFHAND_CRIT_BASE: float = 0.05
const OFFHAND_CRIT_PER_DEX: float = 0.015
const OFFHAND_MAX_CRIT: float = 0.45
const OFFHAND_CRIT_MULT: float = 1.5
## Attack types that count as melee (halved from the back row).
const MELEE_TYPES: Array[String] = ["BLADE", "BASH", "UNARMED"]
const FLEE_MIN: float = 0.15
const FLEE_MAX: float = 0.95
## Flee chance gained per point of speed over the enemies' average.
const FLEE_PER_SPEED: float = 0.05

## Throwing (ItemData.is_throwable). Tuning lives here; tests: test_combat_math.gd "throw".
## Hit chance = THROW_BASE_HIT + (thrower DEX - target speed) x THROW_HIT_PER_POINT, clamped.
const THROW_BASE_HIT: float = 0.80
const THROW_HIT_PER_POINT: float = 0.025
const THROW_MIN_HIT: float = 0.40
const THROW_MAX_HIT: float = 0.98
## Damage = (power x THROW_POWER_MULT + STR) x (1 + STR x THROW_STR_SCALE) - defence x THROW_DEFENSE_FACTOR
## (thrown items ignore half of the target's armour, and don't care about rows). Hit/crit stay on DEX.
const THROW_POWER_MULT: float = 2.0
const THROW_STR_SCALE: float = 0.05
## Kept as an alias so older call sites / docs that still say DEX_SCALE keep compiling.
const THROW_DEX_SCALE: float = THROW_STR_SCALE
const THROW_DEFENSE_FACTOR: float = 0.5
## Crit chance = DEX x THROW_CRIT_PER_DEX (max THROW_MAX_CRIT); crits do THROW_CRIT_MULT damage.
const THROW_CRIT_PER_DEX: float = 0.01
const THROW_MAX_CRIT: float = 0.35
const THROW_CRIT_MULT: float = 1.5


# ------------------------------------------------------------------------------
# Elements / attack types
# ------------------------------------------------------------------------------
## ItemData.EffectElement -> "BLADE" / "RANGED" / "MAGIC" / "BASH" (everything else is BASH).
static func attack_type_from_element(element: int) -> String:
	match element:
		ItemData.EffectElement.BLADE:
			return "BLADE"
		ItemData.EffectElement.RANGED:
			return "RANGED"
		ItemData.EffectElement.MAGIC:
			return "MAGIC"
		_:
			return "BASH"


## "BLADE" / "RANGED" / "MAGIC" -> that element; "BASH" and "UNARMED" -> BASH.
static func element_for_attack_type(attack_type: String) -> int:
	match attack_type:
		"BLADE":
			return ItemData.EffectElement.BLADE
		"RANGED":
			return ItemData.EffectElement.RANGED
		"MAGIC":
			return ItemData.EffectElement.MAGIC
		_:
			return ItemData.EffectElement.BASH


## Element a main-hand weapon hit lands with: the weapon's own element (elemental flasks), else the attack type.
static func weapon_hit_element(attacker: Combatant, attack_type: String) -> int:
	if attacker != null and attack_type != "UNARMED" and attacker.weapon_element != ItemData.EffectElement.NONE:
		return attacker.weapon_element
	return element_for_attack_type(attack_type)


## Status an item can put on whatever it hits (`effects` Burn / Freeze / Stun, chance = effect_amount):
## { "id": status_id, "chance": 0..1 }, or {} when it has none.
static func on_hit_proc(item: Resource) -> Dictionary:
	if not is_instance_valid(item) or not ("effects" in item):
		return {}
	var status_id: String = ""
	match str(item.get("effects")).strip_edges().to_upper():
		"BURN":
			status_id = "eff_hp_burn_1"
		"FREEZE":
			status_id = "eff_freeze_1"
		"STUN":
			status_id = "eff_stun_1"
		_:
			return {}
	return { "id": status_id, "chance": as_fraction(float(item.get("effect_amount"))) }


## True when an equipped item is consumable ammo (arrows, bolts, alchemy flasks, etc.).
## Flasks are their own launcher: each throw uses one, and the last one leaves the hand empty.
## Do not key off quantity — weapons must never look like ammo just because they were mis-stacked.
static func is_ammo_item(item: ItemData) -> bool:
	if not is_instance_valid(item):
		return false
	var name_upper: String = item.item_name.to_upper()
	var id_upper: String = item.item_id.to_upper()
	for word: String in ["ARROW", "BOLT", "AMMO", "QUIVER", "FLASK"]:
		if word in name_upper or word in id_upper:
			return true
	return false


## True when a throwable is a knife / kunai / shuriken / star (Deadly Throw ammo). Not flasks.
static func is_throw_blade_or_star(item: ItemData) -> bool:
	if not is_instance_valid(item) or not item.is_throwable:
		return false
	var key: String = (item.item_name + " " + item.item_id).to_upper()
	for word: String in ["KNIFE", "KUNAI", "DAGGER", "SHURIKEN", "STAR"]:
		if word in key:
			return true
	return false


## True when the character has usable ammo equipped in either hand.
static func character_has_ranged_ammo(character: Resource) -> bool:
	if not is_instance_valid(character) or not character.has_method("get_equipped_item"):
		return false
	var right_item: ItemData = character.call("get_equipped_item", "RIGHT_HAND") as ItemData
	var left_item: ItemData = character.call("get_equipped_item", "LEFT_HAND") as ItemData
	var ammo: ItemData = null
	if is_ammo_item(left_item):
		ammo = left_item
	elif is_ammo_item(right_item):
		ammo = right_item
	return is_instance_valid(ammo) and ammo.quantity > 0


## Attack type the character will actually use this turn (RANGED with no ammo → BASH fists).
static func effective_attack_type_for_character(character: Resource) -> String:
	var attack_type: String = "UNARMED"
	if is_instance_valid(character) and character.has_method("get_attack_type_string"):
		attack_type = str(character.call("get_attack_type_string")).to_upper()
	if attack_type == "RANGED" and not character_has_ranged_ammo(character):
		return "BASH"
	if attack_type == "UNARMED" or attack_type.is_empty():
		return "BASH"
	return attack_type


## True when `element` is the defender's weakness (NONE never counts).
static func is_weak_to(defender: Combatant, element: int) -> bool:
	return defender.weakness != ItemData.EffectElement.NONE and defender.weakness == element


## effect_amount values <= 1 are fractions (0.2 = 20%), larger values are percents (50 = 50%). Clamped 0..1.
static func as_fraction(amount: float) -> float:
	if amount > 1.0:
		return clampf(amount / 100.0, 0.0, 1.0)
	return clampf(amount, 0.0, 1.0)


# ------------------------------------------------------------------------------
# Enemy level: the one difficulty dial
# ------------------------------------------------------------------------------
## The numbers in Data/Enemies.csv (and the compiled .tres) are an enemy's LEVEL-1 stats.
## Every level above 1 adds this fraction of the level-1 value (0.20 = +20% per level).
## Used for every enemy: regular ones in CombatManager, blob bosses in BlobBossController.
const ENEMY_HP_GROWTH: float = 0.20
const ENEMY_ATTACK_GROWTH: float = 0.15 ## attack_damage and magic_power
const ENEMY_DEFENSE_GROWTH: float = 0.10
const ENEMY_SPEED_GROWTH: float = 0.04 ## speed and initiative_speed
const ENEMY_MANA_GROWTH: float = 0.10
const ENEMY_REWARD_GROWTH: float = 0.30 ## xp_value and gold_value


## 1 + growth x (level - 1). Level 1 (or less) = 1.0.
static func enemy_level_factor(level: int, growth: float) -> float:
	return 1.0 + growth * float(maxi(1, level) - 1)


## Resolves an optional per-map enemy level override from the active scene root or SpawnPoint metadata.
## Checks (in order): "enemy_level_<enemy_type>", "minotaur_base_level" (for minotaur), "enemy_base_level".
## Returns 0 when no map override is configured.
static func resolve_map_enemy_level(tree: SceneTree, enemy_type: String = "") -> int:
	if tree == null:
		return 0
	var scene_root: Node = tree.current_scene
	if not is_instance_valid(scene_root):
		return 0
	var candidates: Array[Node] = [scene_root]
	var spawn_pt: Node = scene_root.find_child("SpawnPoint", true, false)
	if is_instance_valid(spawn_pt) and spawn_pt != scene_root:
		candidates.append(spawn_pt)

	var e_type: String = enemy_type.strip_edges().to_lower()
	var keys: Array[StringName] = []
	if not e_type.is_empty():
		keys.append(StringName("enemy_level_" + e_type))
		if e_type == "minotaur":
			keys.append(&"minotaur_base_level")
	keys.append(&"enemy_base_level")

	for node: Node in candidates:
		for key: StringName in keys:
			if node.has_meta(key):
				var val: int = int(node.get_meta(key))
				if val > 0:
					return val
	return 0


## Applies a level override (> 0) to every EnemyData in `group` on duplicated copies.
static func apply_level_override_to_group(group: Array[Resource], level_override: int) -> void:
	if level_override <= 0:
		return
	for i: int in range(group.size()):
		var src: Resource = group[i]
		if src == null or not ("base_level" in src):
			continue
		var dup: Resource = src.duplicate(false)
		dup.set("base_level", level_override)
		group[i] = dup


## Scales an enemy data copy from its level-1 sheet stats to its base_level, in place.
## Skips data already scaled (level_scaling_applied - blob bosses scale their own copies).
## Damaged enemies (current_health below max) keep the same fraction of their health.
static func apply_enemy_level(d: Resource) -> void:
	if d == null or not ("base_level" in d):
		return
	if "level_scaling_applied" in d and bool(d.get("level_scaling_applied")):
		return
	var lvl: int = maxi(1, int(d.get("base_level")))
	if "level_scaling_applied" in d:
		d.set("level_scaling_applied", true)
	if lvl <= 1:
		return
	var hp_f: float = enemy_level_factor(lvl, ENEMY_HP_GROWTH)
	var atk_f: float = enemy_level_factor(lvl, ENEMY_ATTACK_GROWTH)
	var def_f: float = enemy_level_factor(lvl, ENEMY_DEFENSE_GROWTH)
	var spd_f: float = enemy_level_factor(lvl, ENEMY_SPEED_GROWTH)
	var mana_f: float = enemy_level_factor(lvl, ENEMY_MANA_GROWTH)
	var rew_f: float = enemy_level_factor(lvl, ENEMY_REWARD_GROWTH)
	if "max_health" in d:
		var old_max: int = maxi(1, int(d.get("max_health")))
		var new_max: int = maxi(1, roundi(float(old_max) * hp_f))
		d.set("max_health", new_max)
		if "current_health" in d:
			var cur: int = int(d.get("current_health"))
			if cur > 0 and cur < old_max:
				d.set("current_health", maxi(1, roundi(float(new_max) * float(cur) / float(old_max))))
			else:
				d.set("current_health", new_max)
	_scale_int(d, "attack_damage", atk_f, 1)
	_scale_int(d, "magic_power", atk_f, 0)
	_scale_int(d, "defense", def_f, 0)
	_scale_int(d, "initiative_speed", spd_f, 0)
	_scale_int(d, "max_mana", mana_f, 0)
	_scale_int(d, "xp_value", rew_f, 0)
	_scale_int(d, "gold_value", rew_f, 0)
	if "speed" in d:
		d.set("speed", float(d.get("speed")) * spd_f)


## Max HP an enemy will fight with (its sheet HP grown to its level), without changing the data.
static func enemy_max_health_at_level(d: Resource) -> int:
	if d == null or not ("max_health" in d):
		return 0
	var hp: int = int(d.get("max_health"))
	if ("level_scaling_applied" in d and bool(d.get("level_scaling_applied"))) or not ("base_level" in d):
		return hp
	return maxi(1, roundi(float(hp) * enemy_level_factor(int(d.get("base_level")), ENEMY_HP_GROWTH)))


static func _scale_int(d: Resource, prop: String, factor: float, min_value: int) -> void:
	if prop in d:
		d.set(prop, maxi(min_value, roundi(float(d.get(prop)) * factor)))


# ------------------------------------------------------------------------------
# Accuracy / Evasion & Physical damage
# ------------------------------------------------------------------------------
## Player base accuracy before combat buffs: 85 + floor((DEX + PER) / 2).
static func base_player_accuracy(dexterity: int, personality: int) -> int:
	return PHYSICAL_BASE_ACCURACY + floori(float(dexterity + personality) / 2.0)


## Player base evasion before combat buffs: floor((DEX + SPD) / 4) + equipment evasion_bonus.
static func base_player_evasion(dexterity: int, speed: int, equipment_evasion: int) -> int:
	return maxi(0, floori(float(dexterity + speed) / 4.0) + equipment_evasion)


## Enemy base accuracy derived from speed.
static func base_enemy_accuracy(enemy_speed: float) -> int:
	return PHYSICAL_BASE_ACCURACY + floori(enemy_speed / 2.0)


## Enemy base evasion derived from speed.
static func base_enemy_evasion(enemy_speed: float) -> int:
	return maxi(0, floori(enemy_speed / 2.0))


## Chance (0..1) that a physical attack from `attacker` hits `defender`, clamped [PHYSICAL_MIN_HIT..PHYSICAL_MAX_HIT].
static func physical_hit_chance(attacker: Combatant, defender: Combatant) -> float:
	if attacker == null or defender == null:
		return PHYSICAL_MAX_HIT
	var acc: float = float(attacker.get_effective_accuracy())
	var eva: float = float(defender.get_effective_evasion())
	return clampf((acc - eva) / 100.0, PHYSICAL_MIN_HIT, PHYSICAL_MAX_HIT)


## Chance (0..1) that a dual-wield off-hand strike crits, scaled by DEX.
static func offhand_crit_chance(dexterity: int) -> float:
	return clampf(OFFHAND_CRIT_BASE + float(maxi(0, dexterity)) * OFFHAND_CRIT_PER_DEX, 0.0, OFFHAND_MAX_CRIT)


## Chance (0..1) that a standard main-hand or enemy physical attack crits.
## Players match CharacterStatsPanel: (5 + floor((DEX + SPD) / 8))%, clamped [5%..40%].
static func physical_crit_chance(attacker: Combatant) -> float:
	if attacker == null:
		return PHYSICAL_CRIT_BASE
	if attacker.is_player:
		var dex: float = float(attacker.get_effective_dexterity())
		var spd: float = attacker.get_effective_speed()
		var pct: float = 5.0 + float(floori(((dex + spd) / 2.0) / 4.0))
		return clampf(pct / 100.0, PHYSICAL_CRIT_BASE, PHYSICAL_CRIT_MAX)
	return clampf(0.03 + attacker.get_effective_speed() * 0.002, 0.03, 0.12)


## Potency multiplier from ability rank (Rank 1 = 1.0x, +10% per rank above 1).
static func ability_rank_multiplier(rank: int) -> float:
	return 1.0 + float(maxi(1, rank) - 1) * ABILITY_RANK_BONUS_PER_RANK


## Returns the caster's rank for `ability` (1 if unknown or enemy).
static func caster_ability_rank(caster: Combatant, ability: Resource) -> int:
	if caster == null or not caster.is_player or not is_instance_valid(caster.ref) or not is_instance_valid(ability):
		return 1
	if caster.ref.has_method("get_ability_rank"):
		return maxi(1, int(caster.ref.call("get_ability_rank", AbilityInfo.id(ability))))
	return 1


## Row multiplier based on weapon reach ("S" | "M" | "L"):
## - "L" (or non-melee RANGED/MAGIC): 1.0 from any row to any row.
## - "M" (lances/staves/polearms): 1.0 for Front->Front, Back->Front, Front->Back; 0.5 only for Back->Back.
## - "S" (short melee): 0.5 if attacker is back row, 0.5 if defender is back row (0.25 Back->Back).
static func reach_row_multiplier(attacker_front: bool, defender_front: bool, reach: String, is_melee: bool) -> float:
	var r: String = reach.strip_edges().to_upper()
	if not is_melee or r == "L":
		return 1.0
	if r == "M":
		return ROW_GUARD_MULT if (not attacker_front and not defender_front) else 1.0
	var mult: float = 1.0
	if not attacker_front:
		mult *= ROW_GUARD_MULT
	if not defender_front:
		mult *= ROW_GUARD_MULT
	return mult


## Core physical damage formula with minimum damage floor (PHYSICAL_MIN_DAMAGE_FLOOR x ATK):
## max(1, max(ATK * 0.25, ATK - DEF*(1-pierce))) * power_multiplier
## x reach/row multiplier x guarding 0.5 x weakness x (1 - resist).
static func physical_damage_from_attack(
	atk: float,
	pierce: float,
	attacker: Combatant,
	defender: Combatant,
	attack_type: String,
	defender_guarding: bool,
	weakness_multiplier: float,
	power_multiplier: float = 1.0,
	reach_override: String = "",
	element_override: int = ItemData.EffectElement.NONE,
) -> int:
	if attacker == null or defender == null:
		return 1

	var def: float = float(defender.get_effective_defense()) * (1.0 - clampf(pierce, 0.0, 1.0))
	var floored: float = maxf(atk * PHYSICAL_MIN_DAMAGE_FLOOR, atk - def)
	var dmg: float = maxf(1.0, floored) * maxf(0.0, power_multiplier)

	var is_melee: bool = attack_type in MELEE_TYPES
	var effective_reach: String = reach_override if not reach_override.is_empty() else ("S" if attack_type == "UNARMED" else attacker.reach)
	dmg *= reach_row_multiplier(attacker.is_front_row, defender.is_front_row, effective_reach, is_melee)
	if defender_guarding:
		dmg *= ROW_GUARD_MULT

	var element: int = element_override if element_override != ItemData.EffectElement.NONE else element_for_attack_type(attack_type)
	if is_weak_to(defender, element):
		dmg *= weakness_multiplier
	dmg *= 1.0 - defender.get_resist(element)

	return maxi(1, roundi(dmg))


## Main-hand / enemy physical attack damage. UNARMED drops weapon attack and pierce.
static func physical_damage(
	attacker: Combatant,
	defender: Combatant,
	attack_type: String,
	defender_guarding: bool,
	weakness_multiplier: float,
	power_multiplier: float = 1.0,
) -> int:
	if attacker == null or defender == null:
		return 1
	var is_unarmed: bool = attack_type == "UNARMED"
	var atk: float = float(attacker.get_effective_attack(is_unarmed))
	var pierce: float = 0.0 if is_unarmed else attacker.pierce
	return physical_damage_from_attack(atk, pierce, attacker, defender, attack_type, defender_guarding, weakness_multiplier, power_multiplier,
			"", weapon_hit_element(attacker, attack_type))


## Holds an enemy's hit on a party member to its `hit_cap` (`party_hit_cap` for attacks on everyone at once),
## a fraction of the target's max HP. Guarding halves the cap too, so DEFEND always helps. No cap = unchanged.
static func cap_enemy_hit(attacker: Combatant, target: Combatant, damage: int, hits_party: bool, guarding: bool) -> int:
	if attacker == null or target == null or attacker.is_player or not target.is_player or not (attacker.ref is EnemyData):
		return damage
	var data: EnemyData = attacker.ref as EnemyData
	var cap: float = data.party_hit_cap if hits_party else data.hit_cap
	if cap <= 0.0:
		return damage
	if guarding:
		cap *= ROW_GUARD_MULT
	return mini(damage, maxi(1, roundi(float(target.max_hp) * cap)))


## Dual-wield off-hand strike damage: scales with DEX + off-hand weapon attack_bonus and off-hand pierce.
static func offhand_physical_damage(
	attacker: Combatant,
	defender: Combatant,
	attack_type: String,
	defender_guarding: bool,
	weakness_multiplier: float,
) -> int:
	if attacker == null or defender == null:
		return 1
	var atk: float = float(attacker.get_effective_offhand_attack())
	return physical_damage_from_attack(atk, attacker.offhand_pierce, attacker, defender, attack_type, defender_guarding, weakness_multiplier, 1.0, attacker.offhand_reach)


# ------------------------------------------------------------------------------
# Abilities (spells / skills)
# ------------------------------------------------------------------------------
## Potency before the target's defenses.
## Resources with calculate_potency(stat): players scale off their `stat_scaling` attribute (default INT),
## enemies off magic_power; spells are then x magic buffs x spell_amplify.
## Otherwise effect_amount, then base_amount, then 10.
static func ability_power(caster: Combatant, ability: Resource, kind: StringName) -> float:
	var rank_mult: float = ability_rank_multiplier(caster_ability_rank(caster, ability))
	if ability.has_method("calculate_potency"):
		var caster_stat: int = caster.magic_power
		if caster.is_player and is_instance_valid(caster.ref):
			var stat_key: String = str(ability.get("stat_scaling")).to_lower() if "stat_scaling" in ability else "int"
			caster_stat = cat_attribute(caster.ref, StringName(stat_key), 10)
		var potency: float = float(ability.call("calculate_potency", caster_stat)) * rank_mult
		if kind == &"SPELL":
			potency *= caster.get_stat_multiplier(&"magic") * caster.spell_amplify
		return potency
	if "effect_amount" in ability:
		var base_amt: float = float(ability.get("effect_amount"))
		if kind == &"SKILL" and caster != null and ability is SkillData:
			var sk: SkillData = ability as SkillData
			if sk.effect_type == SkillData.EffectType.DAMAGE and sk.element != ItemData.EffectElement.MAGIC:
				var stat_bonus: float = 0.0
				if sk.element == ItemData.EffectElement.RANGED:
					stat_bonus = float(caster.get_effective_dexterity()) * 0.5 + float(caster.weapon_attack) * 0.5
				else:
					stat_bonus = float(caster.get_effective_attack(false)) * 0.5
				return (base_amt + stat_bonus) * rank_mult
		return base_amt * rank_mult
	if "base_amount" in ability:
		return float(ability.get("base_amount")) * rank_mult
	return 10.0 * rank_mult


## True when a spell hits the target's weakness: MAGIC, or LIFE for life-element spells.
static func spell_hits_weakness(target: Combatant, ability: Resource) -> bool:
	var is_life: bool = ability is SpellData and (ability as SpellData).element == ItemData.ElementalBase.LIFE
	return target.weakness == ItemData.EffectElement.MAGIC or (is_life and target.weakness == ItemData.EffectElement.LIFE)


## Element a physical skill hits with: its own `element`, or the caster's attack type when NONE.
## Dual Flask throws the flasks in hand, so an elemental flask keeps its element.
static func skill_element(caster: Combatant, ability: Resource) -> int:
	if caster != null and caster.weapon_element != ItemData.EffectElement.NONE and AbilityInfo.id(ability) == "sk_dual_flask":
		return caster.weapon_element
	var element: int = int(ability.get("element")) if "element" in ability else 0
	if element == ItemData.EffectElement.NONE:
		element = element_for_attack_type(caster.attack_type)
	return element


## Damage an ability deals to one target from `power` (see ability_power).
## SPELL: x weakness (spell_hits_weakness) x (1 - MAGIC resist). Defense and rows do NOT apply.
## Skills: x back-row 0.5 x guarding 0.5 x weakness x (1 - element resist). Defense does NOT apply.
## Result min 1.
static func ability_damage(caster: Combatant, target: Combatant, ability: Resource, kind: StringName, power: float, target_guarding: bool, weakness_multiplier: float) -> int:
	var dmg: float = power
	if kind == &"SPELL":
		if spell_hits_weakness(target, ability):
			dmg *= weakness_multiplier
		dmg *= 1.0 - target.get_resist(ItemData.EffectElement.MAGIC)
	else:
		var element: int = skill_element(caster, ability)
		var sk_is_melee: bool = element != ItemData.EffectElement.RANGED and element != ItemData.EffectElement.MAGIC
		var sk_reach: String = "L" if not sk_is_melee else (caster.reach if caster != null else "S")
		var attacker_front: bool = caster.is_front_row if caster != null else true
		dmg *= reach_row_multiplier(attacker_front, target.is_front_row, sk_reach, sk_is_melee)
		if target_guarding:
			dmg *= ROW_GUARD_MULT
		if is_weak_to(target, element):
			dmg *= weakness_multiplier
		dmg *= 1.0 - target.get_resist(element)
	return maxi(1, roundi(dmg))


## Generic buff/HoT duration: ability `duration` (default 1) x spell `tier` for spells. Min 1.
## (Status effects use their own StatusEffectData duration.)
static func ability_duration(ability: Resource, kind: StringName) -> int:
	var base_duration: int = int(ability.get("duration")) if "duration" in ability else 1
	if kind == &"SPELL" and "tier" in ability:
		base_duration *= maxi(1, int(ability.get("tier")))
	return maxi(1, base_duration)


# ------------------------------------------------------------------------------
# Turn meters / fleeing
# ------------------------------------------------------------------------------
## Opening charge is speed x this, capped at the meter max. An ambush skips it and starts full.
const OPENING_METER_PER_SPEED: float = 5.0
## Set on the enemy resources of a fight that opened with a successful ambush (ghost haunt).
const AMBUSH_META: StringName = &"combat_ambush"


## Meter a combatant starts the fight with. Ambushers start full so they are already due a turn.
static func opening_meter(speed: float, seized_initiative: bool, max_meter: float) -> float:
	if seized_initiative:
		return max_meter
	return minf(max_meter, maxf(0.0, speed) * OPENING_METER_PER_SPEED)


## True when `to_enemy` (their cell minus the party's cell) sits behind the party's facing.
## A flank (dot == 0) is still a seen meeting. Same cell has no direction, so it is not an ambush.
static func back_is_turned(facing_dir: Vector2i, to_enemy: Vector2i) -> bool:
	if facing_dir == Vector2i.ZERO or to_enemy == Vector2i.ZERO:
		return false
	return facing_dir.x * to_enemy.x + facing_dir.y * to_enemy.y < 0


## Copies the pack. Members with `can_surprise_player` are flagged only when this meeting is an ambush.
## The flag is cleared on any other meeting, and the shared .tres is never tagged.
static func apply_meeting_ambush(group: Array[Resource], ambush: bool) -> void:
	for i: int in range(group.size()):
		var entry: Resource = group[i]
		if not is_instance_valid(entry):
			continue
		var marked: Resource = entry.duplicate(false)
		if "model_scene" in entry and entry.get("model_scene") != null:
			marked.set("model_scene", entry.get("model_scene"))
		if "custom_material" in entry and entry.get("custom_material") != null:
			marked.set("custom_material", entry.get("custom_material"))
		var can_surprise: bool = "can_surprise_player" in marked and bool(marked.get("can_surprise_player"))
		if ambush and can_surprise:
			marked.set_meta(AMBUSH_META, true)
		elif marked.has_meta(AMBUSH_META):
			marked.remove_meta(AMBUSH_META)
		group[i] = marked


## True when this enemy caught the party (ambush meta) and is allowed to open (`can_surprise_player`).
static func seizes_opening_initiative(enemy: Resource) -> bool:
	if not is_instance_valid(enemy):
		return false
	if not enemy.has_meta(AMBUSH_META) or not bool(enemy.get_meta(AMBUSH_META)):
		return false
	if "can_surprise_player" in enemy and not bool(enemy.get("can_surprise_player")):
		return false
	return true


## Meter after one tick: + effective speed x tick_rate x delta, capped at max_meter.
static func next_meter(meter: float, effective_speed: float, tick_rate: float, delta: float, max_meter: float) -> float:
	return minf(meter + effective_speed * tick_rate * delta, max_meter)


## base + (party speed - enemy average speed) x 0.05, clamped 0.15..0.95.
static func flee_chance(base_chance: float, caster_speed: int, enemy_avg_speed: int) -> float:
	return clampf(base_chance + float(caster_speed - enemy_avg_speed) * FLEE_PER_SPEED, FLEE_MIN, FLEE_MAX)


## Average effective speed of the living members of one side (int, 0 when nobody is alive).
static func average_speed(combatants: Array[Combatant], of_players: bool) -> int:
	var total: float = 0.0
	var count: int = 0
	for c: Combatant in combatants:
		if c.is_player == of_players and c.current_hp > 0:
			total += c.get_effective_speed()
			count += 1
	return int(total / maxf(1.0, float(count)))


# ------------------------------------------------------------------------------
# Character sheet reads
# ------------------------------------------------------------------------------
## Reads a core attribute the way the character sheet does (includes "+stat" equipment).
static func cat_attribute(cat: Resource, stat: StringName, fallback: int) -> int:
	if cat.has_method("get_effective_stat"):
		return int(cat.call("get_effective_stat", stat))
	if str(stat) in cat:
		return int(cat.get(str(stat)))
	return fallback


## StatusEffectData.ModifierStat -> Combatant stat key (&"" when unknown).
static func modifier_stat_name(stat: int) -> StringName:
	match stat:
		StatusEffectData.ModifierStat.DEF:
			return &"defense"
		StatusEffectData.ModifierStat.ATK:
			return &"strength"
		StatusEffectData.ModifierStat.ACC:
			return &"accuracy"
		StatusEffectData.ModifierStat.DEX:
			return &"dexterity"
		StatusEffectData.ModifierStat.MAG:
			return &"magic"
		StatusEffectData.ModifierStat.SPD:
			return &"speed"
		StatusEffectData.ModifierStat.EVA:
			return &"evasion"
		_:
			return &""


# ------------------------------------------------------------------------------
# Throwing (ItemData.is_throwable)
# ------------------------------------------------------------------------------
## Chance (0..1) that a throw from someone with `dexterity` hits a target with `target_speed`.
static func throw_hit_chance(dexterity: int, target_speed: float) -> float:
	var chance: float = THROW_BASE_HIT + (float(dexterity) - target_speed) * THROW_HIT_PER_POINT
	return clampf(chance, THROW_MIN_HIT, THROW_MAX_HIT)


static func throw_crit_chance(dexterity: int) -> float:
	return clampf(float(dexterity) * THROW_CRIT_PER_DEX, 0.0, THROW_MAX_CRIT)


## Damage of a throw that hit (before the crit roll). Scales with STR. Min 1.
static func throw_damage(power: int, strength: int, defender: Combatant, weakness_multiplier: float, element: int = -1) -> int:
	var raw: float = (float(power) * THROW_POWER_MULT + float(strength)) * (1.0 + float(strength) * THROW_STR_SCALE)
	var def: float = float(defender.get_effective_defense()) * THROW_DEFENSE_FACTOR if defender != null else 0.0
	var dmg: float = maxf(1.0, raw - def)
	if defender != null and element >= 0:
		if is_weak_to(defender, element):
			dmg *= weakness_multiplier
		dmg *= 1.0 - defender.get_resist(element)
	return maxi(1, roundi(dmg))


static func party_mean_level(party: Array) -> int:
	var total: int = 0
	var count: int = 0
	for member: Variant in party:
		var cat: CatCharacter = member as CatCharacter
		if cat != null:
			total += cat.level
			count += 1
	return maxi(1, roundi(float(total) / maxi(1, count)))
