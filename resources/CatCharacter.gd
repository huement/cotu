# res://resources/CatCharacter.gd
extends Resource
class_name CatCharacter

signal equipment_changed

const CharacterStatsData = preload("res://resources/character_stats.gd")
 
@export_group("Identity")
@export var name: String = "New Recruit"
@export var breed: Resource # CatBreed
@export var profession: Resource # ProfessionData
@export var portrait_path: String = ""
@export var portrait: Texture2D

@export_group("Roster")
## Id of this character's file in the roster (user://character_pool/<roster_id>.tres). Empty = not a
## roster character (e.g. the test party in Data/default_save.tres). See CharacterRoster.
@export var roster_id: String = ""
## Set once the character has been taken into a game: its roster entry can't be edited any more.
@export var roster_locked: bool = false
## Character creation: the bonus dice rolled and how the points were spent ({ "strength": 2, ... }).
@export var use_race_training: bool = false # Legacy characters retain their original stats.
@export var creation_dice: Array[int] = []
@export var creation_allocation: Dictionary = {}

@export_group("Level & Progression")
@export var level: int = 1
@export var current_xp: int = 0
@export var max_xp: int = 1000
@export var unspent_stat_points: int = 0
@export var unspent_skill_points: int = 0
@export var unspent_spell_points: int = 0
## Level-up bonus dice still to roll (one per level gained). Rolled when the Level Up screen opens.
@export var pending_level_rolls: int = 0
## Permanent max-HP bonus from level-up dice (percent, e.g. 3.0 = +3%).
@export var bonus_max_hp_percent: float = 0.0
## skill_id / spell_id -> rank (int). Missing known abilities default to rank 1.
@export var ability_ranks: Dictionary = {}

@export_group("Core Attributes")
@export var strength: int = 8
@export var intelligence: int = 8
@export var piety: int = 8
@export var vitality: int = 8
@export var dexterity: int = 8
@export var speed: int = 8
@export var personality: int = 8

@export_group("Dynamic Vitals Component")
var stats: CharacterStatsData

# 🎯 EXPORTED VITALS FOR PERSISTENCE
@export var current_hp: int = 10:
	get:
		if stats and stats.health != current_hp:
			return stats.health
		return current_hp
	set(value):
		current_hp = value
		if stats:
			stats.health = value

@export var max_hp: int:
	get:
		return stats.max_health if stats else 10
	set(value):
		if stats:
			stats.max_health = value

# ENERGY = MANA
@export var current_energy: int = 10
@export var max_energy: int = 10

@export_group("Equipment & Inventory")
@export var inventory: Resource
@export var equipment: Dictionary = { "HEAD": null, "BODY": null, "ARMS": null, "LEGS": null, "FEET": null, "LEFT_HAND": null, "RIGHT_HAND": null, "ACCESSORY_1": null, "ACCESSORY_2": null }

@export_group("Abilities")
@export var known_spells: Array[Resource] = []
@export var known_skills: Array[Resource] = []
## True once the character got its starting abilities (AbilityRules.initialize_abilities). New spells /
## skills after that only come from Spell Books / Skill Crystals (and the spellbook-opening level-up).
@export var abilities_initialized: bool = false

@export_group("Tactical Positioning")
@export var is_front_row: bool = true
## Status effect IDs that persist outside combat (e.g. eff_poison_1, eff_hp_burn_1, eff_silence_1).
@export var persistent_statuses: Array[String] = []

# =============================================================================
# ⚔️ ATTACK TYPE RESOLUTION
# =============================================================================


func get_attack_type_string() -> String:
	var weapon: ItemData = get_equipped_item("RIGHT_HAND") as ItemData
	if not is_instance_valid(weapon):
		weapon = get_equipped_item("LEFT_HAND") as ItemData

	if is_instance_valid(weapon):
		if "weapon_type" in weapon and weapon.get("weapon_type") != null:
			var wt_val = weapon.get("weapon_type")
			if typeof(wt_val) == TYPE_INT:
				match wt_val:
					1:
						return "BLADE"
					2:
						return "BASH"
					3:
						return "RANGED"
					4:
						return "MAGIC"
			elif typeof(wt_val) == TYPE_STRING and not str(wt_val).is_empty():
				return str(wt_val).to_upper()

		var w_name: String = weapon.item_name.to_upper()
		if "BOW" in w_name or "CROSSBOW" in w_name or "ARROW" in w_name or "BOLT" in w_name:
			return "RANGED"
		if "SWORD" in w_name or "BLADE" in w_name or "KATANA" in w_name or "CLAW" in w_name or "DAGGER" in w_name:
			return "BLADE"
		if "STAFF" in w_name or "WAND" in w_name or "ORB" in w_name or "SPELL" in w_name:
			return "MAGIC"
		if "HAMMER" in w_name or "MACE" in w_name or "CLUB" in w_name or "SHIELD" in w_name:
			return "BASH"
		return "BLADE"

	return "UNARMED"

# =============================================================================
# 🏢 UI & SYSTEM WRAPPER PROPERTIES
# =============================================================================

var current_health: int:
	get:
		return current_hp
	set(value):
		current_hp = value

var max_health: int:
	get:
		return max_hp
	set(value):
		max_hp = value

var current_mana: int:
	get:
		return current_energy
	set(value):
		current_energy = value

var max_mana: int:
	get:
		return max_energy
	set(value):
		max_energy = value

var equipment_bonus_attack: int = 0
var equipment_bonus_defense: int = 0
var equipment_bonus_speed: int = 0
var equipment_bonus_evasion: int = 0
var equipment_bonus_max_hp_percent: float = 0.0
var equipment_bonus_max_mp_percent: float = 0.0
var equipment_stat_bonuses: Dictionary = { }

# =============================================================================
# ⚙️ LIFECYCLE & STAT INITIALIZATION
# =============================================================================


func _init() -> void:
	stats = CharacterStatsData.new()


func initialize_stats() -> void:
	if stats == null:
		stats = CharacterStatsData.new()

	if is_instance_valid(breed):
		strength = breed.get("base_strength") if "base_strength" in breed else strength
		intelligence = breed.get("base_intelligence") if "base_intelligence" in breed else intelligence
		piety = breed.get("base_piety") if "base_piety" in breed else piety
		vitality = breed.get("base_vitality") if "base_vitality" in breed else vitality
		dexterity = breed.get("base_dexterity") if "base_dexterity" in breed else dexterity
		speed = breed.get("base_speed") if "base_speed" in breed else speed
		personality = breed.get("base_personality") if "base_personality" in breed else personality

	if use_race_training and profession is ProfessionData:
		var trained: Dictionary = CharacterCreation.apply_allocation(breed as CatBreed, creation_allocation)
		for stat: String in trained:
			set(stat, trained[stat])

	_recalculate_equipment_stats(false)

	# 🎯 Preserve existing saved HP/Energy instead of resetting to 100%!
	if current_hp <= 0:
		current_hp = max_hp
		stats.health = max_hp
	else:
		current_hp = mini(current_hp, max_hp)
		stats.health = current_hp

	if current_energy <= 0:
		current_energy = max_energy
	else:
		current_energy = mini(current_energy, max_energy)

	populate_starting_skills()
	populate_starting_spells()


## Max HP / MP from the class sheet (Data/Class_Progression.csv) + level + dice/equipment % bonuses.
func _calculate_vitals() -> void:
	if stats == null:
		stats = CharacterStatsData.new()
	var row: Dictionary = get_class_progression()
	var eff_vit: int = get_effective_stat(&"vitality")
	var eff_int: int = get_effective_stat(&"intelligence")
	var eff_pie: int = get_effective_stat(&"piety")
	var base_hp: int = ClassProgression.max_hp(row, eff_vit, level)
	stats.max_health = maxi(ClassProgression.MIN_MAX_HP, roundi(float(base_hp) * (1.0 + (bonus_max_hp_percent + equipment_bonus_max_hp_percent) / 100.0)))
	var base_mp: int = ClassProgression.max_mp(row, eff_int, eff_pie, level)
	max_energy = maxi(0, roundi(float(base_mp) * (1.0 + equipment_bonus_max_mp_percent / 100.0)))


## Brings a loaded character up to the current HP rules and worn gear. A living character also
## gains whatever its max HP grew by, so an old save isn't left looking wounded.
func refresh_vitals() -> void:
	var old_max: int = max_hp
	var was_alive: bool = current_hp > 0
	_recalculate_equipment_stats(false)
	if was_alive:
		current_hp = mini(max_hp, current_hp + maxi(0, max_hp - old_max))


## This character's row in Data/Class_Progression.csv (defaults when the class isn't listed).
func get_class_progression() -> Dictionary:
	if not is_instance_valid(profession) or not "profession_name" in profession:
		return ClassProgression.DEFAULTS
	return ClassProgression.for_class(str(profession.get("profession_name")))


func get_max_level() -> int:
	return int(get_class_progression()["max_level"])


func take_damage(amount: int) -> void:
	if stats:
		stats.take_damage(amount)
		current_hp = stats.health
	if amount > 0:
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		if is_instance_valid(tree) and is_instance_valid(tree.root):
			var gs: Node = tree.root.get_node_or_null("GameState")
			if is_instance_valid(gs) and gs.has_method(&"flash_character_portrait"):
				gs.call(&"flash_character_portrait", self)


func heal(amount: int) -> void:
	if stats:
		stats.heal(amount)
		current_hp = stats.health

# =============================================================================
# 📈 LEVEL & XP PROGRESSION MECHANICS
# =============================================================================


## Calculates XP required to reach the target level.
## Current class curve uses Base * Level^1.4.
func get_required_xp_for_level(target_level: int) -> int:
	return ClassProgression.xp_to_next_level(get_class_progression(), target_level)


## Adds XP to character, processes level ups, and carries over leftover XP.
## Returns true if the character leveled up.
func add_xp(amount: int) -> bool:
	current_xp += amount
	print("[CatCharacter] ", name, " gained ", amount, " XP! Current XP: ", current_xp, " / ", max_xp)

	# Always follow the class sheet (so edits to Data/Class_Progression.csv apply to old saves too).
	max_xp = get_required_xp_for_level(level)

	var leveled_up: bool = false
	while current_xp >= max_xp and level < get_max_level():
		current_xp -= max_xp
		level += 1
		leveled_up = true
		max_xp = get_required_xp_for_level(level)
		_on_level_up()

	return leveled_up


func refresh_xp_curve() -> void:
	var updated: int = get_required_xp_for_level(level)
	if updated != max_xp and level < get_max_level():
		# Keep earned points for saves from before the early-level discounts.
		if ClassProgression.is_older_early_requirement(get_class_progression(), level, max_xp):
			max_xp = updated
			if current_xp >= updated:
				var was_dead: bool = current_hp <= 0
				add_xp(0)
				if was_dead:
					current_hp = 0
			return
		if max_xp > 0:
			current_xp = floori(float(current_xp) * updated / max_xp)
		max_xp = updated


func _on_level_up() -> void:
	if level == 11 and use_race_training and CharacterCreation.training_bonus(breed as CatBreed, profession as ProfessionData) == 1:
		var focus: String = CharacterCreation.primary_stat(profession as ProfessionData)
		set(focus, int(get(focus)) + 2)
	var gains: Dictionary = get_class_progression()["auto_stat_gains"]
	for stat: String in gains.keys():
		if stat in self:
			set(stat, int(get(stat)) + int(gains[stat]))
	var opened: Array[SpellData] = AbilityRules.grant_spellbook_opening(self)
	grant_level_points()
	pending_level_rolls += 1
	var signatures: Dictionary = preload("res://Scripts/Progression/Signatures.gd").unlocked(self)
	for signature: String in signatures:
		if signatures[signature][0] == level:
			SignalBus.show_toast.emit("%s learned %s" % [name, signature], false)
	if level > 1 and FlaskBrewing.TIERS.has(level) and has_skill(FlaskBrewing.SKILL_ID):
		SignalBus.show_toast.emit("%s can now brew %s" % [name, FlaskBrewing.flask_for_level(level).item_name], false)
	if not opened.is_empty() and is_instance_valid(SignalBus):
		var names: PackedStringArray = []
		for sp: SpellData in opened:
			names.append(sp.spell_name)
		SignalBus.show_toast.emit("%s opened their spellbook: %s" % [name, ", ".join(names)], false)
	_calculate_vitals()
	stats.health = stats.max_health # Restore HP on level up
	current_energy = max_energy # Restore Energy on level up
	print("[CatCharacter] 🌟 ", name, " LEVELED UP to Level ", level, "! Next level requires ", max_xp, " XP.")


## Adds one level's worth of allocation pools.
## Points come from Data/Class_Progression.csv (per-level + milestone bonus; spell points only once
## the class's spellbook is unlocked). Skill/spell grants are capped at half the abilities already
## known (so you never bank more points than you can usefully spend on ranks).
func grant_level_points() -> void:
	var pts: Vector3i = ClassProgression.points_for_level(get_class_progression(), level)
	unspent_stat_points += maxi(0, pts.x)
	unspent_skill_points += _capped_ability_grant(pts.y, known_skills.size())
	unspent_spell_points += _capped_ability_grant(pts.z, known_spells.size())


## Applies one level-up dice roll (see LevelUpDice): adds bonus stat / skill / spell points and
## the permanent HP bonus, and uses up one pending roll. Returns the bonus dictionary.
func apply_level_roll(roll: int) -> Dictionary:
	var bonus: Dictionary = LevelUpDice.bonus_for_roll(roll)
	unspent_stat_points += int(bonus["stat"])
	var split: Vector2i = LevelUpDice.split_ability_points(int(bonus["ability"]), known_skills.size(), known_spells.size())
	var skill_gain: int = _capped_ability_grant(split.x, known_skills.size())
	var spell_gain: int = _capped_ability_grant(split.y, known_spells.size())
	unspent_skill_points += skill_gain
	unspent_spell_points += spell_gain
	bonus["skill"] = skill_gain
	bonus["spell"] = spell_gain
	var hp_pct: float = float(bonus["hp_percent"])
	if hp_pct > 0.0:
		var old_max: int = max_hp
		bonus_max_hp_percent += hp_pct
		_calculate_vitals()
		if stats:
			stats.health = mini(stats.max_health, stats.health + (stats.max_health - old_max))
			current_hp = stats.health
	pending_level_rolls = maxi(0, pending_level_rolls - 1)
	return bonus


## At most half the known abilities (integer), so 2 skills → max 1 point this grant.
func _capped_ability_grant(raw: int, known_count: int) -> int:
	return mini(maxi(0, raw), known_count / 2)


func get_ability_rank(ability_id: String) -> int:
	if ability_id.is_empty():
		return 1
	if ability_ranks.has(ability_id):
		return maxi(1, int(ability_ranks[ability_id]))
	return 1


func has_unspent_points() -> bool:
	return unspent_stat_points > 0 or unspent_skill_points > 0 or unspent_spell_points > 0


## Applies a Level Up screen draft. Does not bump level or reset XP.
## stat_deltas: { "strength": 1, ... }
## skill_rank_ups / spell_rank_ups: ability ids to bump by +1 each.
func apply_level_up_allocation(
	stat_deltas: Dictionary,
	skill_rank_ups: Array[String],
	spell_rank_ups: Array[String]
) -> bool:
	var stats_spent: int = 0
	for key: Variant in stat_deltas.keys():
		var stat_name: String = str(key)
		var amount: int = int(stat_deltas[key])
		if amount <= 0:
			continue
		if not stat_name in self:
			continue
		set(stat_name, int(get(stat_name)) + amount)
		stats_spent += amount

	if stats_spent > unspent_stat_points:
		push_warning("[CatCharacter] apply_level_up_allocation overspent stats; clamping.")
		stats_spent = unspent_stat_points
	unspent_stat_points = maxi(0, unspent_stat_points - stats_spent)

	var skills_spent: int = 0
	for ability_id: String in skill_rank_ups:
		if ability_id.is_empty() or ability_id.begins_with("sig_"):
			continue
		ability_ranks[ability_id] = get_ability_rank(ability_id) + 1
		skills_spent += 1
	if skills_spent > unspent_skill_points:
		push_warning("[CatCharacter] apply_level_up_allocation overspent skill points; clamping.")
		skills_spent = unspent_skill_points
	unspent_skill_points = maxi(0, unspent_skill_points - skills_spent)

	var spells_spent: int = 0
	for ability_id: String in spell_rank_ups:
		if ability_id.is_empty() or ability_id.begins_with("sig_"):
			continue
		ability_ranks[ability_id] = get_ability_rank(ability_id) + 1
		spells_spent += 1
	if spells_spent > unspent_spell_points:
		push_warning("[CatCharacter] apply_level_up_allocation overspent spell points; clamping.")
		spells_spent = unspent_spell_points
	unspent_spell_points = maxi(0, unspent_spell_points - spells_spent)

	_calculate_vitals()
	if stats:
		stats.health = stats.max_health
	current_energy = max_energy
	print("[CatCharacter] Applied level-up allocation for %s (stats -%d, skills -%d, spells -%d)." % [
		name, stats_spent, skills_spent, spells_spent
	])
	return true

# =============================================================================
# ⚔️ ABILITY & EQUIPMENT MANAGERS
# =============================================================================


## True when this character's profession may equip `item` (weapon-type allowlist).
func can_equip_item(item: Resource) -> bool:
	if not is_instance_valid(item):
		return false
	var item_data: ItemData = item as ItemData
	if not is_instance_valid(item_data):
		return true
	var prof: ProfessionData = profession as ProfessionData
	if not is_instance_valid(prof):
		return true
	return prof.allows_weapon_type(item_data.weapon_type)


## True when this character knows the skill with the given `skill_id` (case-insensitive).
func has_skill(skill_id: String) -> bool:
	var target: String = skill_id.strip_edges().to_lower()
	if target.is_empty():
		return false
	for sk: Resource in known_skills:
		if not is_instance_valid(sk):
			continue
		if "skill_id" in sk and str(sk.get("skill_id")).strip_edges().to_lower() == target:
			return true
	return false


## True when RIGHT_HAND holds a BOTH_HANDS weapon (which occupies LEFT_HAND as well).
func is_wielding_two_handed() -> bool:
	var rh: ItemData = get_equipped_item("RIGHT_HAND") as ItemData
	return is_instance_valid(rh) and rh.equipment_slot == ItemData.EquipmentSlot.BOTH_HANDS


const HAND_SLOTS: Array[String] = ["RIGHT_HAND", "LEFT_HAND"]
const ACCESSORY_SLOTS: Array[String] = ["ACCESSORY_1", "ACCESSORY_2"]


## True for a one-handed weapon that may go in either hand (a katana, a dagger, a mace).
## Two-handed weapons, shields, ammo and throwables keep their own slot.
static func fits_either_hand(item: Resource) -> bool:
	var item_data: ItemData = item as ItemData
	if not is_instance_valid(item_data) or not item_data.is_weapon():
		return false
	if item_data.is_two_handed() or item_data.is_shield() or item_data.is_throwable:
		return false
	if CombatMath.is_ammo_item(item_data):
		return false
	return item_data.equipment_slot == ItemData.EquipmentSlot.RIGHT_HAND or item_data.equipment_slot == ItemData.EquipmentSlot.LEFT_HAND


## Every slot `item` could be worn in, its own slot first: both hands for a one-handed
## weapon, both accessory slots for a relic / ring, otherwise just its one slot.
func get_candidate_slots(item: Resource) -> Array[String]:
	var item_data: ItemData = item as ItemData
	if not is_instance_valid(item_data):
		return []
	var own: String = item_data.get_slot_string()
	if own in ACCESSORY_SLOTS:
		return ACCESSORY_SLOTS.duplicate()
	if fits_either_hand(item_data):
		var other: String = "LEFT_HAND" if own == "RIGHT_HAND" else "RIGHT_HAND"
		return [own, other] as Array[String]
	if own.is_empty():
		return []
	return [own] as Array[String]


## True when `slot_name` holds nothing (LEFT_HAND counts as full under a two-handed weapon).
func is_slot_free(slot_name: String) -> bool:
	if slot_name == "LEFT_HAND" and is_wielding_two_handed():
		return false
	return not is_instance_valid(equipment.get(slot_name))


## Slots to offer when equipping `item`. One entry means "just equip it there":
## the first free slot it fits (so a dagger fills the empty off hand, a second ring
## the empty accessory slot). Several entries mean every slot it fits is taken and
## the player picks which piece to replace. Under a two-handed weapon a one-handed
## weapon only offers its own slot, since either choice frees both hands.
func get_equip_slot_options(item: Resource) -> Array[String]:
	var candidates: Array[String] = get_candidate_slots(item)
	if candidates.size() <= 1:
		return candidates
	if candidates[0] in HAND_SLOTS and is_wielding_two_handed():
		return [candidates[0]] as Array[String]
	for slot_name: String in candidates:
		if is_slot_free(slot_name):
			return [slot_name] as Array[String]
	return candidates


## Player-facing name of an equipment slot, for equip choices.
static func slot_display_name(slot_name: String) -> String:
	match slot_name:
		"RIGHT_HAND":
			return "RIGHT HAND"
		"LEFT_HAND":
			return "LEFT HAND"
		"ACCESSORY_1":
			return "ACCESSORY 1"
		"ACCESSORY_2":
			return "ACCESSORY 2"
		_:
			return slot_name.replace("_", " ")


## Slots whose existing items must be unequipped before placing `item` in `slot_name`.
func get_conflicting_slots(slot_name: String, item: Resource) -> Array[String]:
	var normalized: String = "RIGHT_HAND" if slot_name == "BOTH_HANDS" else slot_name
	if normalized == "ACCESSORY":
		if equipment.get("ACCESSORY_1") == null:
			normalized = "ACCESSORY_1"
		elif equipment.get("ACCESSORY_2") == null:
			normalized = "ACCESSORY_2"
		else:
			normalized = "ACCESSORY_1"

	var slots: Array[String] = []
	if equipment.has(normalized) and is_instance_valid(equipment.get(normalized)):
		slots.append(normalized)

	var item_data: ItemData = item as ItemData
	if is_instance_valid(item_data) and item_data.equipment_slot == ItemData.EquipmentSlot.BOTH_HANDS:
		if is_instance_valid(equipment.get("LEFT_HAND")) and not slots.has("LEFT_HAND"):
			slots.append("LEFT_HAND")
	elif normalized == "LEFT_HAND" and is_wielding_two_handed():
		if is_instance_valid(equipment.get("RIGHT_HAND")) and not slots.has("RIGHT_HAND"):
			slots.append("RIGHT_HAND")

	return slots


func equip_item(slot_name: String, item: Resource) -> bool:
	if not can_equip_item(item):
		return false

	if slot_name == "BOTH_HANDS":
		slot_name = "RIGHT_HAND"
	elif slot_name == "ACCESSORY":
		if equipment.get("ACCESSORY_1") == null:
			slot_name = "ACCESSORY_1"
		elif equipment.get("ACCESSORY_2") == null:
			slot_name = "ACCESSORY_2"
		else:
			slot_name = "ACCESSORY_1"

	if equipment.has(slot_name):
		var item_data: ItemData = item as ItemData
		if is_instance_valid(item_data) and item_data.equipment_slot == ItemData.EquipmentSlot.BOTH_HANDS:
			slot_name = "RIGHT_HAND"
			equipment["LEFT_HAND"] = null
		elif slot_name == "LEFT_HAND" and is_wielding_two_handed():
			equipment["RIGHT_HAND"] = null

		equipment[slot_name] = item
		_recalculate_equipment_stats()
		return true
	return false


func unequip_item(slot_name: String) -> Resource:
	if slot_name == "ACCESSORY" and not equipment.has("ACCESSORY"):
		slot_name = "ACCESSORY_1"

	if equipment.has(slot_name):
		var item: Resource = equipment[slot_name]
		equipment[slot_name] = null
		_recalculate_equipment_stats()
		return item
	return null


func get_equipped_item(slot_name: String) -> Resource:
	if slot_name == "ACCESSORY" and not equipment.has("ACCESSORY"):
		return equipment.get("ACCESSORY_1", null)
	return equipment.get(slot_name, null)


func _recalculate_equipment_stats(emit_signal: bool = true) -> void:
	equipment_bonus_attack = 0
	equipment_bonus_defense = 0
	equipment_bonus_speed = 0
	equipment_bonus_evasion = 0
	equipment_bonus_max_hp_percent = 0.0
	equipment_bonus_max_mp_percent = 0.0
	equipment_stat_bonuses.clear()

	for slot_key_var: Variant in equipment.keys():
		var slot_key: String = str(slot_key_var)
		var item: ItemData = equipment[slot_key_var] as ItemData
		if not is_instance_valid(item):
			continue

		var is_offhand_weapon: bool = slot_key == "LEFT_HAND" and item.is_weapon() and not CombatMath.is_ammo_item(item)
		if not is_offhand_weapon:
			equipment_bonus_attack += item.attack_bonus
		equipment_bonus_defense += item.defense_bonus
		equipment_bonus_speed += item.speed_bonus
		equipment_bonus_evasion += item.evasion_bonus

		var eff_stat: String = str(item.effect_stat).to_lower().strip_edges()
		var eff_amt_f: float = float(item.effect_amount)
		var eff_amt: int = int(eff_amt_f)

		match eff_stat:
			"max_hp_pct":
				equipment_bonus_max_hp_percent += eff_amt_f
			"max_mp_pct", "max_energy_pct":
				equipment_bonus_max_mp_percent += eff_amt_f
			"max_vitals_pct", "hp_mp_pct":
				equipment_bonus_max_hp_percent += eff_amt_f
				equipment_bonus_max_mp_percent += eff_amt_f
			_:
				if not eff_stat.is_empty() and eff_amt != 0:
					var current: int = equipment_stat_bonuses.get(eff_stat, 0)
					equipment_stat_bonuses[eff_stat] = current + eff_amt

	_calculate_vitals()
	if current_hp > max_hp:
		current_hp = max_hp
		if stats:
			stats.health = max_hp
	if current_energy > max_energy:
		current_energy = max_energy

	if emit_signal:
		equipment_changed.emit()


## Starting abilities for a new character (no-op once initialized). See AbilityRules.
func populate_starting_skills() -> void:
	AbilityRules.initialize_abilities(self)


## Kept for older callers: abilities are set up together in populate_starting_skills().
func populate_starting_spells() -> void:
	AbilityRules.initialize_abilities(self)


func assemble_character(final_stats: Dictionary) -> void:
	strength = final_stats.get("strength", strength)
	intelligence = final_stats.get("intelligence", intelligence)
	piety = final_stats.get("piety", piety)
	vitality = final_stats.get("vitality", vitality)
	dexterity = final_stats.get("dexterity", dexterity)
	speed = final_stats.get("speed", speed)
	personality = final_stats.get("personality", personality)

	_calculate_vitals()
	stats.health = stats.max_health
	current_energy = max_energy


## Restores HP and Energy based on hours rested.
## Returns a Dictionary detailing actual HP and Energy gained.
func rest(hours: int) -> Dictionary:
	if hours <= 0 or current_hp <= 0:
		return { "hp_restored": 0, "energy_restored": 0 }

	# Base hourly recovery scaled by Vitality (HP) and Piety/Intelligence (Energy)
	var hp_per_hour: int = max(1, int(float(max_hp) * 0.10) + int(vitality * 0.25))
	var energy_per_hour: int = max(1, int(float(max_energy) * 0.15) + int(piety * 0.25))

	var total_hp_heal: int = hp_per_hour * hours
	var total_energy_heal: int = energy_per_hour * hours

	var old_hp: int = current_hp
	var old_energy: int = current_energy

	heal(total_hp_heal)
	current_energy = clampi(current_energy + total_energy_heal, 0, max_energy)

	var actual_hp_gained: int = current_hp - old_hp
	var actual_energy_gained: int = current_energy - old_energy

	return { "hp_restored": actual_hp_gained, "energy_restored": actual_energy_gained }

# =============================================================================
# STAT GETTER HELPERS FOR UI & COMBAT
# =============================================================================


func get_effective_stat(stat_name: StringName) -> int:
	var base_val: int = 10
	match stat_name:
		&"strength", &"str":
			base_val = strength
		&"intelligence", &"int":
			base_val = intelligence
		&"piety", &"pie":
			base_val = piety
		&"vitality", &"vit":
			base_val = vitality
		&"dexterity", &"dex":
			base_val = dexterity
		&"speed", &"spd":
			base_val = speed + get_class_speed_bonus()
		&"personality", &"per":
			base_val = personality

	var key: String = str(stat_name).to_lower()
	return base_val + equipment_stat_bonuses.get(key, 0)


func get_equipment_stat_bonus(stat_name: StringName) -> int:
	var key: String = str(stat_name).to_lower()
	return equipment_stat_bonuses.get(key, 0)


func get_total_equipment_attack() -> int:
	return equipment_bonus_attack


func get_total_equipment_defense() -> int:
	return equipment_bonus_defense


func get_total_equipment_evasion() -> int:
	return equipment_bonus_evasion


func get_effective_strength() -> int:
	return get_effective_stat(&"strength")


## Flat SPD from the class sheet (Spartan: +3). Derived, so old saves have it too.
func get_class_speed_bonus() -> int:
	return int(get_class_progression()["speed_bonus"])


func get_effective_speed() -> int:
	return get_effective_stat(&"speed")


# =============================================================================
# PERSISTENT STATUS AILMENTS (survive post-battle into exploration)
# =============================================================================
func add_persistent_status(status_id: String) -> bool:
	var clean: String = status_id.strip_edges()
	if clean.is_empty():
		return false
	if not persistent_statuses.has(clean):
		persistent_statuses.append(clean)
		_notify_status_changed()
		return true
	return false


func has_persistent_status(prefix_or_id: String) -> bool:
	var key: String = prefix_or_id.strip_edges().to_lower()
	for eff_id: String in persistent_statuses:
		var low: String = eff_id.to_lower()
		if low == key or low.begins_with(key):
			return true
	return false


## Removes persistent ailments matching `cure_tag` ("CLEANSE"/"PANACEA" = all cleansable;
## specific tags like "ANTIDOTE", "BURN_SALVE", "VOCAL_SALVE" match StatusEffectData.cured_by).
func cure_persistent_statuses(cure_tag: String = "CLEANSE") -> Array[String]:
	var tag: String = cure_tag.strip_edges().to_upper()
	var is_universal: bool = tag.is_empty() or tag == "CLEANSE" or tag == "PANACEA"
	var removed: Array[String] = []
	var kept: Array[String] = []

	for eff_id: String in persistent_statuses:
		var matches: bool = false
		var label: String = eff_id
		var data: StatusEffectData = StatusEffectDatabase.get_effect(eff_id)
		if is_instance_valid(data):
			label = data.name
			if is_universal:
				matches = data.is_cleansable
			else:
				for part: String in data.cured_by.to_upper().split("|"):
					if part.strip_edges() == tag:
						matches = true
						break
		elif is_universal:
			matches = true

		if matches:
			removed.append(label)
		else:
			kept.append(eff_id)

	persistent_statuses = kept
	if not removed.is_empty():
		_notify_status_changed()
	return removed


func clear_persistent_statuses() -> Array[String]:
	var removed: Array[String] = []
	for eff_id: String in persistent_statuses:
		var data: StatusEffectData = StatusEffectDatabase.get_effect(eff_id)
		removed.append(data.name if is_instance_valid(data) else eff_id)
	var had_any: bool = not persistent_statuses.is_empty()
	persistent_statuses.clear()
	if had_any:
		_notify_status_changed()
	return removed


func _notify_status_changed() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var sb: Node = tree.root.get_node_or_null("SignalBus")
	if is_instance_valid(sb) and sb.has_signal(&"character_status_changed"):
		sb.emit_signal(&"character_status_changed", self)
