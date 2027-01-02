# res://Scripts/Managers/CombatManager.gd
extends Node

## Turn-meter (ATB style) combat. See res://_documentation/COMBAT_README.md for the full flow.
## State + orchestration only. Pure pieces live in res://Scripts/Combat/ (read those instead of this file
## when you only need a formula):
##   Combatant / ActiveEffect - battle snapshot + stat/buff math
##   CombatMath      - damage, potency, durations, flee, meters, elements
##   CombatTargeting - who an action hits
##   AbilityInfo     - name / id / category / status of a spell or skill


# ==============================================================================
# CONFIGURATION
# ==============================================================================
const MAX_TURN_METER: float = 100.0

@export var is_combat_active: bool = false
@export var is_paused_for_input: bool = false
@export var base_flee_chance: float = 0.60

@export_group("Pacing")
## Meter fill per second = effective speed * base_tick_rate. At 25, speed 10 fills in 0.4 s.
@export var base_tick_rate: float = 25.0
## Seconds between the weapon swing starting and the hit landing.
@export var player_attack_windup: float = 0.25
## Seconds between an enemy's attack animation starting and the hit landing.
@export var enemy_attack_windup: float = 0.45
## Seconds between a spell/skill VFX starting and the effect landing.
@export var spell_windup: float = 0.35
## Meters stay frozen this long after every action so animations can finish.
@export var action_recovery: float = 0.55
## Seconds to hold the battle scene after the last enemy dies (death animations).
@export var victory_linger: float = 1.0

@export_group("Damage Tuning")
## Defense every party member has before armor.
@export var player_base_defense: int = 2
## Damage multiplier when an attack matches the target's weakness_element.
@export var weakness_multiplier: float = 1.5
## Chance (0-1) that an enemy with can_cast_spells uses a spell instead of a physical attack.
@export_range(0.0, 1.0, 0.05) var enemy_spell_chance: float = 0.5

var is_transitioning_out: bool = false
const SignatureBattle = preload("res://Scripts/Combat/SignatureBattle.gd")
var signatures: SignatureBattle = SignatureBattle.new()
var combatants: Array[Combatant] = []
var turn_queue: Array[Combatant] = []
var active_combatant: Combatant = null
var guarding_characters: Array[int] = [] # Party slot indices currently guarding

## True while an action (attack/spell/item...) is playing out. Meters are frozen.
var _is_resolving_action: bool = false
## Incremented every battle so coroutines from an old battle never touch a new one.
var _battle_serial: int = 0
var _is_water_battle: bool = false
## Seconds left before anyone may act (a jump scare is still playing).
var _opening_hold: float = 0.0
## Set when every party member is down, so _finish_battle can tell a wipe from fleeing.
var _party_wiped: bool = false
const BOSS_SPELL_BOOK_PATH: String = "res://Data/Items/Loot/LrnSpellBook.tres"
## Special 2H boss trophy (+STR, Attack Up II). Drops from a boss until the party owns one.
const BOSS_TROPHY_WEAPON_PATH: String = "res://Data/Items/Equipment/WeapBloodyAx.tres"
const BOSS_SKILL_CRYSTAL_PATH: String = "res://Data/Items/Loot/LrnSkillCrystal.tres"


func _ready() -> void:
	var sb: Node = SignalBus
	if is_instance_valid(sb):
		if not sb.combat_started.is_connected(_on_combat_started):
			sb.combat_started.connect(_on_combat_started)
		if not sb.combat_ended.is_connected(_on_combat_ended):
			sb.combat_ended.connect(_on_combat_ended)
		if not sb.player_action_selected.is_connected(_on_player_action_selected):
			sb.player_action_selected.connect(_on_player_action_selected)


func _process(delta: float) -> void:
	_opening_hold = maxf(0.0, _opening_hold - delta)
	_run_hud_watchdog(delta)
	if not _can_advance():
		return
	_tick_turn_meters(delta)


# ==============================================================================
# HUD WATCHDOG - a running battle must always have its HUD on screen
# ==============================================================================
## How often (seconds) the watchdog checks, and how long the HUD may be missing before it acts.
const HUD_WATCHDOG_INTERVAL: float = 0.5
const HUD_WATCHDOG_GRACE: float = 1.0

var _watchdog_timer: float = 0.0
var _hud_missing_time: float = 0.0
var _battle_payload: Variant = null
var _battle_party: Array = []
## Decided when the battle starts (AutoBattle.is_hard_battle). Read by the Auto Battler.
var is_hard_battle: bool = false
## Party slots that fell during this battle: slot -> true. Two of them switch Auto off.
var _fallen_slots: Dictionary = {}
var _battle_hud_node: Control = null


func _run_hud_watchdog(delta: float) -> void:
	if not is_combat_active or is_transitioning_out:
		_hud_missing_time = 0.0
		return
	_watchdog_timer += delta
	if _watchdog_timer < HUD_WATCHDOG_INTERVAL:
		return
	_watchdog_timer = 0.0

	if not is_instance_valid(_battle_hud_node):
		_battle_hud_node = get_tree().root.find_child("BattleHUD", true, false) as Control
	if not is_instance_valid(_battle_hud_node):
		return
	if _battle_hud_node.is_visible_in_tree():
		_hud_missing_time = 0.0
		return

	_hud_missing_time += HUD_WATCHDOG_INTERVAL
	if _hud_missing_time < HUD_WATCHDOG_GRACE:
		return
	_hud_missing_time = 0.0
	push_warning("CombatManager: battle is running but the battle HUD is hidden - restoring it.")
	GameLogger.combat("⚠️ Watchdog: battle HUD was hidden during combat - restoring it.")
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if is_instance_valid(gs) and "current_mode" in gs:
		gs.set("current_mode", 1) # Mode.BATTLE
	SignalBus.battle_hud_recovery_requested.emit(_battle_payload, _battle_party)
	# Re-announce a player turn that was waiting, so the action bar comes back.
	if is_paused_for_input and active_combatant != null and active_combatant.is_player:
		SignalBus.combatant_turn_ready.emit(active_combatant.id, active_combatant.slot_index)


func _can_advance() -> bool:
	return is_combat_active and not is_transitioning_out and not is_paused_for_input and not _is_resolving_action \
			and _opening_hold <= 0.0


## Freezes every turn meter for the first [param seconds] of a battle (EnemyJumpScare).
func hold_opening(seconds: float) -> void:
	_opening_hold = maxf(_opening_hold, seconds)


func _is_same_battle(serial: int) -> bool:
	return serial == _battle_serial and is_combat_active and not is_transitioning_out


func _wait(seconds: float) -> void:
	if seconds > 0.0:
		# process_always = false: battle timing freezes while the game menu (or anything else) pauses the tree.
		await get_tree().create_timer(seconds, false).timeout


# ==============================================================================
# BATTLE START
# ==============================================================================
func _on_combat_started(enemy_data_or_group: Variant, player_party: Array, _enemy_facing: String) -> void:
	if is_combat_active:
		return

	_battle_serial += 1
	_reset_battle_state()
	_battle_payload = enemy_data_or_group
	_battle_party = player_party
	_hud_missing_time = 0.0

	for i in range(player_party.size()):
		var cat: Resource = player_party[i] as Resource
		if is_instance_valid(cat):
			combatants.append(_build_player_combatant(cat, i))
	_advance_party_back_row_if_needed(true)

	var enemy_resources: Array[Resource] = _resolve_enemy_resources(enemy_data_or_group)
	var formation_slots: PackedInt32Array = CombatFormation.get_best_slots(enemy_resources)
	for e_idx in range(enemy_resources.size()):
		var raw_e_data: Resource = enemy_resources[e_idx]
		if is_instance_valid(raw_e_data):
			var ec: Combatant = _build_enemy_combatant(raw_e_data, e_idx, enemy_resources.size())
			if e_idx < formation_slots.size():
				ec.is_front_row = formation_slots[e_idx] <= 3
			combatants.append(ec)

	is_hard_battle = AutoBattle.is_hard_battle(combatants)
	_is_water_battle = _detect_water_battle()
	is_combat_active = true

	if _check_battle_state():
		return

	var ambushers: Array[Combatant] = []
	var already_full: Array[Combatant] = []
	for c: Combatant in combatants:
		var seized: bool = (not c.is_player) and CombatMath.seizes_opening_initiative(c.ref)
		c.meter = CombatMath.opening_meter(c.get_effective_speed(), seized, MAX_TURN_METER)
		SignalBus.turn_meter_updated.emit(c.id, c.meter / MAX_TURN_METER)
		GameLogger.combat("%s ready: ATK %d  DEF %d  SPD %.0f  EVA %d  HP %d/%d  MRES %.0f%%" % [
			c.name, c.get_effective_attack(), c.get_effective_defense(), c.get_effective_speed(),
			c.get_effective_evasion(), c.current_hp, c.max_hp, c.get_resist(ItemData.EffectElement.MAGIC) * 100.0])
		if c.meter < MAX_TURN_METER or c.current_hp <= 0:
			continue
		# A full opening meter never ticks (the tick skips anyone already at the cap), so queue it now.
		if seized:
			ambushers.append(c)
		else:
			already_full.append(c)
	for c: Combatant in ambushers:
		turn_queue.append(c)
		GameLogger.combat("%s seizes the initiative!" % c.name)
	for c: Combatant in already_full:
		turn_queue.append(c)
	signatures.open_battle()


func _reset_battle_state() -> void:
	signatures = SignatureBattle.new()
	if is_combat_active:
		_battle_serial += 1
	combatants.clear()
	turn_queue.clear()
	active_combatant = null
	guarding_characters.clear()
	is_hard_battle = false
	_fallen_slots.clear()
	is_combat_active = false
	is_paused_for_input = false
	is_transitioning_out = false
	_is_resolving_action = false
	_is_water_battle = false


func _build_player_combatant(cat: Resource, slot: int) -> Combatant:
	var c_name: String = str(cat.get("name")) if cat.get("name") != null else "Space Cat %d" % (slot + 1)
	var c_hp: int = int(cat.get("current_hp")) if "current_hp" in cat else 20
	var c_max_hp: int = int(cat.get("max_hp")) if "max_hp" in cat else 20

	var c_mp: int = 10
	if "current_energy" in cat:
		c_mp = int(cat.get("current_energy"))
	elif "current_mp" in cat:
		c_mp = int(cat.get("current_mp"))
	elif "current_mana" in cat:
		c_mp = int(cat.get("current_mana"))

	var c_max_mp: int = maxi(c_mp, 10)
	if "max_energy" in cat:
		c_max_mp = int(cat.get("max_energy"))
	elif "max_mp" in cat:
		c_max_mp = int(cat.get("max_mp"))
	elif "max_mana" in cat:
		c_max_mp = int(cat.get("max_mana"))

	# Core attributes INCLUDING "+stat" equipment (same numbers the character sheet shows)
	var base_str: int = CombatMath.cat_attribute(cat, &"strength", 10)
	var base_dex: int = CombatMath.cat_attribute(cat, &"dexterity", 10)
	var base_spd: int = CombatMath.cat_attribute(cat, &"speed", 8)
	var base_per: int = CombatMath.cat_attribute(cat, &"personality", 10)

	var equip_atk: int = 0
	var equip_def: int = 0
	var equip_spd: int = 0
	var equip_eva: int = 0
	var weapon_atk: int = 0
	var resists: Dictionary = {}
	var amplify: float = 1.0
	var pierce: float = 0.0
	var on_hit: Array[Dictionary] = []

	var is_two_handed: bool = false
	var has_offhand_weapon: bool = false
	var offhand_weapon_atk: int = 0
	var offhand_attack_type: String = "UNARMED"
	var offhand_pierce: float = 0.0
	var offhand_on_hit: Array[Dictionary] = []
	var offhand_swing_anim: String = ""
	var has_shield: bool = false

	var equipped: Array[Dictionary] = _get_equipped_items(cat)
	for entry: Dictionary in equipped:
		var item: Resource = entry["item"]
		var slot_name: String = entry["slot"]
		var item_data: ItemData = item as ItemData
		var atk_b: int = int(item.get("attack_bonus")) if "attack_bonus" in item else 0
		var is_ammo: bool = is_instance_valid(item_data) and CombatMath.is_ammo_item(item_data)
		var is_offhand_weapon: bool = slot_name == "LEFT_HAND" and _is_hand_weapon(item, slot_name) and not is_ammo

		if slot_name in ["RIGHT_HAND", "BOTH_HANDS"] and is_instance_valid(item_data) and item_data.is_two_handed():
			is_two_handed = true
		if slot_name == "LEFT_HAND" and is_instance_valid(item_data) and item_data.is_shield():
			has_shield = true

		# Passive bonuses always apply from every equipped piece (including off-hand weapons without 2nd Strike).
		equip_def += int(item.get("defense_bonus")) if "defense_bonus" in item else 0
		equip_spd += int(item.get("speed_bonus")) if "speed_bonus" in item else 0
		equip_eva += int(item.get("evasion_bonus")) if "evasion_bonus" in item else 0

		if is_offhand_weapon:
			has_offhand_weapon = true
			offhand_weapon_atk = atk_b
			offhand_attack_type = _weapon_attack_type(item_data)
			offhand_swing_anim = item_data.get_swing_anim() if is_instance_valid(item_data) else ""
		else:
			equip_atk += atk_b
			if _is_hand_weapon(item, slot_name):
				weapon_atk += atk_b

		# Special equipment effects (ItemData.effects / effect_amount / effect_element)
		var fx: String = str(item.get("effects")).strip_edges().to_upper() if "effects" in item else ""
		if fx.is_empty():
			continue
		var amount: float = float(item.get("effect_amount")) if "effect_amount" in item else 0.0
		var element: int = int(item.get("effect_element")) if "effect_element" in item else 0
		match fx:
			"RESIST":
				resists[element] = float(resists.get(element, 0.0)) + CombatMath.as_fraction(amount)
			"AMPLIFY":
				if amount > 0.0:
					amplify *= amount
			"PIERCE":
				if is_offhand_weapon:
					offhand_pierce += CombatMath.as_fraction(amount)
				else:
					pierce += CombatMath.as_fraction(amount)
			"BURN", "FREEZE", "STUN":
				if is_offhand_weapon:
					offhand_on_hit.append(CombatMath.on_hit_proc(item))
				else:
					on_hit.append(CombatMath.on_hit_proc(item))

	if is_two_handed:
		pierce += CombatMath.TWO_HANDED_BASE_PIERCE

	var c_is_front: bool = bool(cat.get("is_front_row")) if "is_front_row" in cat else (slot <= 2)

	var c: Combatant = Combatant.new(
		"party_slot_%d" % slot, c_name, float(base_spd + equip_spd), true, slot,
		c_hp, c_max_hp, c_mp, c_max_mp,
		base_str + equip_atk, player_base_defense + equip_def, cat, c_is_front)
	c.dexterity = base_dex
	c.accuracy = CombatMath.base_player_accuracy(base_dex, base_per)
	c.evasion = CombatMath.base_player_evasion(base_dex, base_spd + equip_spd, equip_eva)
	c.weapon_attack = weapon_atk
	c.element_resists = resists
	c.spell_amplify = amplify
	c.pierce = clampf(pierce, 0.0, 1.0)
	c.on_hit_statuses = on_hit
	c.weapon_element = _flask_element(cat)
	c.is_two_handed = is_two_handed
	c.has_second_strike = _cat_has_second_strike(cat)
	c.has_offhand_weapon = has_offhand_weapon and not is_two_handed
	c.offhand_weapon_attack = offhand_weapon_atk if c.has_offhand_weapon else 0
	c.offhand_attack_type = offhand_attack_type if c.has_offhand_weapon else "UNARMED"
	c.offhand_pierce = clampf(offhand_pierce, 0.0, 1.0) if c.has_offhand_weapon else 0.0
	c.offhand_on_hit_statuses = offhand_on_hit if c.has_offhand_weapon else ([] as Array[Dictionary])
	c.offhand_swing_anim = offhand_swing_anim if c.has_offhand_weapon else ""
	c.has_shield = has_shield and not is_two_handed
	c.attack_type = str(cat.call("get_attack_type_string")) if cat.has_method("get_attack_type_string") else "UNARMED"
	c.reach = _resolve_hand_reach(cat, "RIGHT_HAND", c.attack_type)
	c.offhand_reach = _resolve_hand_reach(cat, "LEFT_HAND", c.offhand_attack_type) if c.has_offhand_weapon else "S"
	_apply_equipped_granted_statuses(c, equipped)
	if "persistent_statuses" in cat and cat.get("persistent_statuses") is Array:
		for status_id_var: Variant in (cat.get("persistent_statuses") as Array):
			var sid: String = str(status_id_var).strip_edges()
			if not sid.is_empty():
				_apply_status(c, sid, null, 3)
	return c


## Permanent stacking STAT_PCT from ItemData.granted_status_effects (unique id per slot so pieces stack).
func _apply_equipped_granted_statuses(c: Combatant, equipped: Array[Dictionary]) -> void:
	for entry: Dictionary in equipped:
		var item: Resource = entry["item"] as Resource
		var slot_name: String = str(entry["slot"])
		if not is_instance_valid(item) or not ("granted_status_effects" in item):
			continue
		var granted: Variant = item.get("granted_status_effects")
		if not (granted is Array):
			continue
		for raw_id: Variant in granted as Array:
			var effect_id: String = str(raw_id).strip_edges()
			if effect_id.is_empty():
				continue
			var data: StatusEffectData = StatusEffectDatabase.get_effect(effect_id)
			if not is_instance_valid(data):
				continue
			if data.modifier_type != StatusEffectData.ModifierType.MULTIPLIER:
				continue
			var unique_id: String = "%s@%s" % [effect_id, slot_name]
			c.add_effect(ActiveEffect.new(
				unique_id,
				data.name,
				-1,
				&"STAT_PCT",
				CombatMath.modifier_stat_name(data.modifier_stat),
				data.modifier_value,
				c.id
			))


func _build_enemy_combatant(raw_e_data: Resource, e_idx: int, pack_size: int) -> Combatant:
	# Duplicate so combat mutations never touch the source .tres.
	# Resource.duplicate does not copy metadata, so an ambush flag has to be put back on the copy.
	var seized_initiative: bool = CombatMath.seizes_opening_initiative(raw_e_data)
	var e_data: Resource = raw_e_data.duplicate(true)
	if seized_initiative:
		e_data.set_meta(CombatMath.AMBUSH_META, true)
	# Sheet stats are level-1 stats; grow them to this enemy's level (HP, attack, defense, speed,
	# magic, mana, XP / gold). Blob bosses arrive already scaled and are skipped.
	# Resolve at encounter time, including stalkers spawned after the map loads.
	if e_data is EnemyData and get_tree().get_first_node_in_group(&"evershaw_maps") != null:
		var foe: EnemyData = e_data as EnemyData
		foe.base_level = CombatMath.party_mean_level(_battle_party) + (2 if foe.enemy_id == "bayou_witch" else 0)
	CombatMath.apply_enemy_level(e_data)

	var e_speed: float = float(e_data.get("speed")) if "speed" in e_data else 10.0
	var e_max_hp: int = int(e_data.get("max_health")) if "max_health" in e_data else (int(e_data.get("max_hp")) if "max_hp" in e_data else 90)
	var e_hp: int = e_max_hp
	if "current_health" in e_data and int(e_data.get("current_health")) > 0:
		e_hp = mini(int(e_data.get("current_health")), e_max_hp)
	if "current_health" in e_data:
		e_data.set("current_health", e_hp)

	# EnemyData's attack stat is attack_damage (there is no "strength" on enemies)
	var e_atk: int = 16
	if "attack_damage" in e_data:
		e_atk = int(e_data.get("attack_damage"))
	elif "strength" in e_data:
		e_atk = int(e_data.get("strength"))
	var e_def: int = int(e_data.get("defense")) if "defense" in e_data else 8
	e_atk = maxi(1, e_atk)

	var e_name: String = str(e_data.get("enemy_name")) if e_data.get("enemy_name") != null else "Enemy"
	if pack_size > 1:
		e_name = "%s %c" % [e_name, 65 + e_idx]
	var e_is_front: bool = bool(e_data.get("is_front_row")) if "is_front_row" in e_data else true

	var e_max_mp: int = maxi(0, int(e_data.get("max_mana"))) if "max_mana" in e_data else 0
	var e_mp: int = e_max_mp
	var c: Combatant = Combatant.new("enemy_%d" % e_idx, e_name, e_speed, false, e_idx, e_hp, e_max_hp, e_mp, e_max_mp, e_atk, e_def, e_data, e_is_front)
	c.dexterity = maxi(1, roundi(e_speed))
	c.accuracy = CombatMath.base_enemy_accuracy(e_speed)
	c.evasion = CombatMath.base_enemy_evasion(e_speed)
	c.weakness = int(e_data.get("weakness_element")) if "weakness_element" in e_data else 0
	if "magic_resist" in e_data:
		c.element_resists[ItemData.EffectElement.MAGIC] = float(e_data.get("magic_resist"))
	if "resist_elements" in e_data and e_data.get("resist_elements") is Dictionary:
		var res_map: Dictionary = e_data.get("resist_elements") as Dictionary
		for elem_key: Variant in res_map.keys():
			var elem_int: int = int(elem_key)
			var cur_res: float = float(c.element_resists.get(elem_int, 0.0))
			c.element_resists[elem_int] = maxf(cur_res, float(res_map[elem_key]))
	if "immune_statuses" in e_data and e_data.get("immune_statuses") is Array:
		for raw_imm: Variant in e_data.get("immune_statuses") as Array:
			var imm_tag: String = str(raw_imm).strip_edges().to_upper()
			if not imm_tag.is_empty() and not c.immune_statuses.has(imm_tag):
				c.immune_statuses.append(imm_tag)
	if CombatFormation.is_boss(raw_e_data):
		for boss_imm: String in ["STUN", "FREEZE"]:
			if not c.immune_statuses.has(boss_imm):
				c.immune_statuses.append(boss_imm)
	var e_magic: int = int(e_data.get("magic_power")) if "magic_power" in e_data else 0
	c.magic_power = maxi(0, e_magic)
	c.can_cast_spells = bool(e_data.get("can_cast_spells")) if "can_cast_spells" in e_data else false
	if c.can_cast_spells:
		c.spells = _resolve_enemy_spells(e_data)
	c.attack_type = CombatMath.attack_type_from_element(int(e_data.get("attack_element")) if "attack_element" in e_data else ItemData.EffectElement.BASH)
	c.reach = "L" if (c.attack_type == "RANGED" or c.attack_type == "MAGIC") else "S"
	if "on_hit_status_id" in e_data and "on_hit_status_chance" in e_data:
		var e_status: String = str(e_data.get("on_hit_status_id")).strip_edges()
		var e_chance: float = float(e_data.get("on_hit_status_chance"))
		if not e_status.is_empty() and e_chance > 0.0:
			c.on_hit_statuses.append({ "id": e_status, "chance": e_chance })
	return c


## Every equipped item, including ARMS / FEET / BOTH_HANDS, de-duplicated.
func _get_equipped_items(cat: Resource) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen: Dictionary = {}
	var slot_map: Dictionary = {}

	if "equipment" in cat and cat.get("equipment") is Dictionary:
		slot_map = cat.get("equipment") as Dictionary
	elif cat.has_method("get_equipped_item"):
		for slot_name: String in ["HEAD", "BODY", "ARMS", "LEGS", "FEET", "LEFT_HAND", "RIGHT_HAND", "BOTH_HANDS", "ACCESSORY_1", "ACCESSORY_2"]:
			slot_map[slot_name] = cat.call("get_equipped_item", slot_name)

	for slot_name in slot_map.keys():
		var item: Resource = slot_map[slot_name] as Resource
		if not is_instance_valid(item):
			continue
		var key: int = item.get_instance_id()
		if seen.has(key):
			continue
		seen[key] = true
		result.append({ "slot": str(slot_name), "item": item })
	return result


func _is_hand_weapon(item: Resource, slot_name: String) -> bool:
	if not slot_name in ["LEFT_HAND", "RIGHT_HAND", "BOTH_HANDS"]:
		return false
	if "weapon_type" in item and int(item.get("weapon_type")) != ItemData.WeaponType.NONE:
		return true
	return "item_type" in item and int(item.get("item_type")) == ItemData.ItemType.WEAPON


# ==============================================================================
# TURN METERS & TURN QUEUE
# ==============================================================================
func _tick_turn_meters(delta: float) -> void:
	for c: Combatant in combatants:
		if c.current_hp <= 0 or c.meter >= MAX_TURN_METER or c.sig.has("frozen"):
			continue
		var fill: float = CombatMath.next_meter(0, c.get_effective_speed(), base_tick_rate, delta, MAX_TURN_METER) * float(c.sig.get("slow", 1.0))
		var debt: float = minf(fill, float(c.sig.get("debt", 0.0)))
		if debt > 0:
			c.sig["debt"] -= debt
		c.meter = minf(MAX_TURN_METER, c.meter + fill - debt)
		SignalBus.turn_meter_updated.emit(c.id, c.meter / MAX_TURN_METER)
		if c.meter >= MAX_TURN_METER and not turn_queue.has(c) and active_combatant != c:
			turn_queue.append(c)

	if not turn_queue.is_empty():
		_process_turn_queue()


## Starts the next ready combatant's turn. Players pause for input; enemies act on their own.
func _process_turn_queue() -> void:
	while _can_advance() and not turn_queue.is_empty():
		var c: Combatant = turn_queue.pop_front()
		if c == null or c.current_hp <= 0:
			continue

		if c.is_player:
			guarding_characters.erase(c.slot_index) # Guard lasts until this character's next turn

		signatures.start_turn(c)
		var skip_turn: bool = _tick_effects_at_turn_start(c)
		if _check_battle_state():
			return
		if c.current_hp <= 0:
			_reset_combatant_meter(c)
			continue
		if skip_turn:
			signatures.end_turn(c)
			GameLogger.combat("%s is unable to act!" % c.name)
			_toast("%s is unable to act!" % c.name, not c.is_player)
			_reset_combatant_meter(c)
			continue

		active_combatant = c
		if c.is_player:
			is_paused_for_input = true
			SignalBus.combatant_turn_ready.emit(c.id, c.slot_index)
		else:
			_run_enemy_turn(c, _battle_serial)
		return


## Ticks DoT/HoT and durations. Returns true if a stun/freeze makes this combatant skip its turn.
func _tick_effects_at_turn_start(c: Combatant) -> bool:
	var skip_turn: bool = c.has_effect_type(&"SKIP_TURN")
	var expired: Array[ActiveEffect] = []

	for eff: ActiveEffect in c.active_effects:
		if eff.effect_type == &"DOT":
			GameLogger.combat("%s took %d damage from %s!" % [c.name, int(eff.value), eff.name])
			_apply_damage_to_combatant(c, int(eff.value), null, null, false, "DOT")
		elif eff.effect_type == &"HOT":
			_heal_combatant(c, int(eff.value), eff.name)

		# duration < 0 = permanent (e.g. equipment-granted STAT_PCT); never tick/expire
		if eff.duration < 0:
			continue
		eff.duration -= 1
		if eff.duration <= 0:
			expired.append(eff)

	for eff: ActiveEffect in expired:
		c.active_effects.erase(eff)
		GameLogger.combat("%s wore off %s" % [eff.name, c.name])

	return skip_turn


## Every action ends here: reset the meter, check for victory/defeat, give animations time, continue.
func _end_action(actor: Combatant, serial: int) -> void:
	if serial != _battle_serial:
		return
	actor.turns_taken += 1
	signatures.end_turn(actor)
	_reset_combatant_meter(actor)
	if actor.sig.has("next_fill"):
		var change: float = actor.sig["next_fill"]
		actor.sig.erase("next_fill")
		if change < 0:
			actor.sig["debt"] = -change
		else:
			signatures.meter(actor, change)
	if _check_battle_state():
		return

	await _wait(action_recovery)
	if not _is_same_battle(serial):
		return

	active_combatant = null
	_is_resolving_action = false
	_process_turn_queue()


# ==============================================================================
# PLAYER ACTIONS
# ==============================================================================
func _on_player_action_selected(slot_index: int, action_type: StringName, target_index: int) -> void:
	if not is_combat_active or is_transitioning_out or _is_resolving_action:
		return
	if active_combatant == null or not active_combatant.is_player or active_combatant.slot_index != slot_index:
		return

	var actor: Combatant = active_combatant
	var serial: int = _battle_serial
	is_paused_for_input = false
	_is_resolving_action = true

	actor.sig.erase("vanish")
	match action_type:
		&"DEFEND", &"GUARD":
			execute_guard_action(actor.slot_index)
		&"RUN", &"FLEE", &"FLEED":
			execute_run_action(int(actor.get_effective_speed()), _get_average_enemy_speed())
		&"ITEM":
			await _execute_item_use_in_combat(actor, target_index)
		&"SPELL", &"SKILL":
			var target_mgr: Node = get_tree().root.get_node_or_null("TargetSelectionManager")
			var ability: Resource = target_mgr.call("get_pending_ability") if is_instance_valid(target_mgr) and target_mgr.has_method("get_pending_ability") else null
			if is_instance_valid(target_mgr) and target_mgr.has_method("clear_pending_ability"):
				target_mgr.call("clear_pending_ability")
			if ability is SkillData and ability.skill_id.begins_with("sig_"):
				if not signatures.activate(actor, ability, target_index):
					_resume_selection(actor)
					return
			elif ability is SkillData and ability.skill_id == FlaskBrewing.SKILL_ID:
				if not _brew_flasks(actor, ability as SkillData):
					_resume_selection(actor)
					return
			else:
				if ability is SpellData:
					var targets: Array[Combatant] = _resolve_ability_targets(actor, ability, target_index, false)
					if signatures.spell_cost(actor, ability, targets) > actor.current_mp:
						_toast("Not enough energy", true)
						_resume_selection(actor)
						return
				await _execute_ability(actor, ability, action_type, target_index, serial)
		_:
			await _execute_physical_attack(actor, target_index, serial)

	if not _is_same_battle(serial):
		return
	_reload_flasks(actor)
	_end_action(actor, serial)


func _resume_selection(actor: Combatant) -> void:
	_is_resolving_action = false
	is_paused_for_input = true
	# Let HUD listeners finish closing the previous action before reopening the bar.
	_reopen_turn.call_deferred(actor, _battle_serial)


func _reopen_turn(actor: Combatant, serial: int) -> void:
	if _is_same_battle(serial) and active_combatant == actor and is_paused_for_input:
		SignalBus.combatant_turn_ready.emit(actor.id, actor.slot_index)


func _execute_physical_attack(attacker: Combatant, target_index: int, serial: int) -> void:
	var attack_type: String = attacker.attack_type
	# Nothing in either hand any more (flasks/arrows ran out, weapon removed) -> fists.
	if attacker.is_player and not _has_weapon_equipped(attacker):
		attack_type = "UNARMED"
		attacker.attack_type = "UNARMED"
	# Decide flask-throw vs bow BEFORE ammo is used: throwing the last flask unequips it.
	var throws_flasks: bool = attacker.is_player and attack_type == "RANGED" and _throws_flasks(attacker)
	if attacker.is_player and attack_type == "RANGED" and not _consume_ranged_ammo(attacker):
		GameLogger.combat("%s has no ammo! Falling back to an unarmed attack." % attacker.name)
		attack_type = "UNARMED"
		throws_flasks = false

	var target: Combatant = _pick_opponent(attacker, target_index)
	if target == null:
		return

	# 1. Start the swing / attack animation (flask throwers are RANGED but get the potion throw)
	if attacker.is_player:
		var swing_type: String = "POTION_THROW" if throws_flasks else attack_type
		_emit_weapon_swing(attacker, swing_type)
	else:
		SignalBus.enemy_attack_started.emit(attacker.id)
		_play_enemy_type_sound(attacker, "attack")

	# 2. Let it wind up, then land the hit
	await _wait(player_attack_windup if attacker.is_player else enemy_attack_windup)
	if not _is_same_battle(serial):
		return
	if target.current_hp <= 0:
		target = _pick_opponent(attacker, -1)
		if target == null:
			return

	var basic_scale: float = signatures.basic_attempt(attacker, target, attack_type)
	var hit_chance: float = signatures.hit_chance(attacker, target, attack_type)
	if randf() > hit_chance:
		attacker.sig.erase("momentum")
		if target.kit.has("Blindside"):
			signatures.timed(target, "blindside", 3)
		if is_instance_valid(AudioManager) and AudioManager.has_method("play_miss_sound"):
			AudioManager.play_miss_sound(false)
		GameLogger.combat("%s attacked %s (%s), but MISSED! (%d%% to hit)" % [attacker.name, target.name, attack_type, roundi(hit_chance * 100.0)])
		var miss_msg: String = "%s dodged %s!" % [target.name, attacker.name] if target.get_effective_evasion() >= 8 else "%s missed %s!" % [attacker.name, target.name]
		_toast(miss_msg, attacker.is_player)
	else:
		var damage: int = _calculate_physical_damage(attacker, target, attack_type, basic_scale)
		if damage <= 0:
			if is_instance_valid(AudioManager) and AudioManager.has_method("play_miss_sound"):
				AudioManager.play_miss_sound(false)
			GameLogger.combat("%s attacked %s (%s), but MISSED!" % [attacker.name, target.name, attack_type])
			_toast("%s missed %s!" % [attacker.name, target.name], attacker.is_player)
		else:
			var crit: float = CombatMath.physical_crit_chance(attacker)
			crit += signatures.crit_bonus(attacker, attack_type)
			var is_crit: bool = randf() < crit
			if is_crit:
				damage = maxi(1, roundi(float(damage) * CombatMath.PHYSICAL_CRIT_MULT))
				_toast("CRITICAL HIT! %s struck %s!" % [attacker.name, target.name], not attacker.is_player)
			damage = signatures.basic_hit(attacker, target, attack_type, damage)
			damage = CombatMath.cap_enemy_hit(attacker, target, damage, false, _is_guarding(target))
			var parried: bool = target.has_effect_type(&"PARRY") and not target.sig.has("counter")
			if parried:
				damage = maxi(1, roundi(float(damage) * 0.5))
				GameLogger.combat("%s PARRIED %s's attack (damage halved to %d)!" % [target.name, attacker.name, damage])
				_toast("⚔ %s PARRIED %s!" % [target.name, attacker.name], false)
			GameLogger.combat("%s attacked %s (%s%s) for %d damage (%d%% to hit)" % [
				attacker.name, target.name, attack_type, " CRIT" if is_crit else "", damage, roundi(hit_chance * 100.0)])
			_apply_damage_to_combatant(target, damage, attacker, _get_weapon_resource(attacker, attack_type), false, attack_type)

			# Riposte counterattack if the defender parried a melee strike and survived
			if parried and target.current_hp > 0 and attacker.current_hp > 0 and attack_type in CombatMath.MELEE_TYPES:
				var counter_dmg: int = CombatMath.physical_damage(target, attacker, target.attack_type, false, weakness_multiplier, 0.75)
				GameLogger.combat("%s RIPOSTED %s for %d damage!" % [target.name, attacker.name, counter_dmg])
				_toast("⚔ %s RIPOSTED %s for %d!" % [target.name, attacker.name, counter_dmg], false)
				_apply_damage_to_combatant(attacker, counter_dmg, target, _get_weapon_resource(target, target.attack_type), false, target.attack_type)

			# 3. Weapon on-hit effects (Burn / Freeze / Stun)
			if attack_type != "UNARMED" and target.current_hp > 0:
				for proc: Dictionary in attacker.on_hit_statuses:
					if randf() < float(proc.get("chance", 0.0)):
						_apply_status(target, str(proc.get("id", "")), attacker)

	# 4. 2nd Strike follow-up (requires sk_second_strike):
	#    - Dual-wield: off-hand weapon strike (DEX-scaled + DEX crit + off-hand procs)
	#    - Two-handed: 2nd swing at 75% power (keeping 2H ATK + inherent armor pierce)
	if attacker.is_player and attacker.has_second_strike and attack_type != "UNARMED" and not throws_flasks:
		if attacker.has_offhand_weapon or attacker.is_two_handed:
			await _execute_second_strike(attacker, target, attack_type, serial)


func _execute_second_strike(attacker: Combatant, initial_target: Combatant, main_attack_type: String, serial: int) -> void:
	if not _is_same_battle(serial):
		return
	var target: Combatant = initial_target
	if target == null or target.current_hp <= 0:
		target = _pick_opponent(attacker, -1)
		if target == null:
			return

	await _wait(0.18)
	if not _is_same_battle(serial):
		return

	var is_dual_wield: bool = attacker.has_offhand_weapon and not attacker.is_two_handed
	var strike_type: String = attacker.offhand_attack_type if is_dual_wield else main_attack_type
	if strike_type == "UNARMED" or strike_type.is_empty():
		strike_type = main_attack_type

	if is_dual_wield:
		_emit_offhand_weapon_swing(attacker)
	else:
		_emit_weapon_swing(attacker, strike_type)

	await _wait(player_attack_windup)
	if not _is_same_battle(serial):
		return
	if target.current_hp <= 0:
		target = _pick_opponent(attacker, -1)
		if target == null:
			return

	var hit_chance: float = signatures.hit_chance(attacker, target, strike_type)
	if randf() > hit_chance:
		if is_instance_valid(AudioManager) and AudioManager.has_method("play_miss_sound"):
			AudioManager.play_miss_sound(false)
		GameLogger.combat("%s's 2nd strike missed %s (%d%% to hit)!" % [attacker.name, target.name, roundi(hit_chance * 100.0)])
		_toast("%s's 2nd strike missed %s!" % [attacker.name, target.name], true)
		return

	var damage: int = 1
	var is_crit: bool = false
	var weapon_res: Resource = null
	var procs: Array[Dictionary] = []

	if is_dual_wield:
		damage = CombatMath.offhand_physical_damage(attacker, target, strike_type, _is_guarding(target), weakness_multiplier)
		if randf() < CombatMath.offhand_crit_chance(attacker.get_effective_dexterity()) + signatures.crit_bonus(attacker, strike_type):
			is_crit = true
			damage = maxi(1, roundi(float(damage) * CombatMath.OFFHAND_CRIT_MULT))
			_toast("%s landed an off-hand critical!" % attacker.name, false)
		weapon_res = _get_offhand_weapon_resource(attacker)
		procs = attacker.offhand_on_hit_statuses
	else:
		damage = _calculate_physical_damage(attacker, target, strike_type, CombatMath.TWO_HANDED_SECOND_STRIKE_MULT)
		weapon_res = _get_weapon_resource(attacker, strike_type)
		procs = attacker.on_hit_statuses

	damage = signatures.blade_bonus(attacker, target, strike_type, damage)
	GameLogger.combat("%s landed 2nd strike (%s%s) on %s for %d damage" % [
		attacker.name, "off-hand " if is_dual_wield else "2H ", "CRIT" if is_crit else strike_type, target.name, damage])
	_apply_damage_to_combatant(target, damage, attacker, weapon_res, false, strike_type)

	if target.current_hp > 0:
		for proc: Dictionary in procs:
			if randf() < float(proc.get("chance", 0.0)):
				_apply_status(target, str(proc.get("id", "")), attacker)


func _cat_has_second_strike(cat: Resource) -> bool:
	if not is_instance_valid(cat):
		return false
	if cat.has_method("has_skill"):
		return bool(cat.call("has_skill", "sk_second_strike"))
	if "known_skills" in cat and cat.get("known_skills") is Array:
		for sk: Variant in (cat.get("known_skills") as Array):
			if is_instance_valid(sk) and "skill_id" in sk and str(sk.get("skill_id")).strip_edges().to_lower() == "sk_second_strike":
				return true
	return false


func _weapon_attack_type(item: ItemData) -> String:
	if not is_instance_valid(item):
		return "UNARMED"
	match item.weapon_type:
		ItemData.WeaponType.BLADE:
			return "BLADE"
		ItemData.WeaponType.BASH:
			return "BASH"
		ItemData.WeaponType.RANGED:
			return "RANGED"
	var w_name: String = item.item_name.to_upper()
	if "SWORD" in w_name or "BLADE" in w_name or "KATANA" in w_name or "DAGGER" in w_name or "WAKIZASHI" in w_name:
		return "BLADE"
	if "STAFF" in w_name or "WAND" in w_name or "ORB" in w_name or "FOCUS" in w_name:
		return "MAGIC"
	return "BASH"


func _get_offhand_weapon_resource(attacker: Combatant) -> Resource:
	if not attacker.is_player or not is_instance_valid(attacker.ref):
		return null
	if attacker.ref.has_method("get_equipped_item"):
		return attacker.ref.call("get_equipped_item", "LEFT_HAND") as Resource
	return null


## "<enemy_type>_<action>.mp3" (beast_attack, minotaur_attack...) if the enemy type has one.
func _play_enemy_type_sound(enemy: Combatant, action: String) -> void:
	if enemy == null or enemy.is_player or not is_instance_valid(enemy.ref) or not is_instance_valid(AudioManager):
		return
	var e_type: String = str(enemy.ref.get("enemy_type")) if "enemy_type" in enemy.ref else ""
	if AudioManager.has_method("play_enemy_action_sound"):
		AudioManager.play_enemy_action_sound(e_type, action)


func _has_full_voice(enemy: Combatant) -> bool:
	return is_instance_valid(enemy.ref) and "enemy_type" in enemy.ref \
			and EnemyBodySounds.has_voice(str(enemy.ref.get("enemy_type")))


func _get_weapon_resource(attacker: Combatant, attack_type: String) -> Resource:
	if attack_type == "UNARMED" or not attacker.is_player or not is_instance_valid(attacker.ref):
		return null
	if attacker.ref.has_method("get_equipped_item"):
		var right: Resource = attacker.ref.call("get_equipped_item", "RIGHT_HAND") as Resource
		if is_instance_valid(right):
			return right
		return attacker.ref.call("get_equipped_item", "LEFT_HAND") as Resource
	return null


## Process a Guard Command
func execute_guard_action(caster_index: int) -> void:
	if not guarding_characters.has(caster_index):
		guarding_characters.append(caster_index)
	SignalBus.character_guarded.emit(caster_index)
	var guard_cat: Combatant = _party_combatant_at(caster_index)
	if guard_cat != null and guard_cat.has_shield:
		SignalBus.shield_raise_requested.emit()
	GameLogger.combat("Slot %d raises their defense!" % (caster_index + 1))
	_toast("Slot %d guards!" % (caster_index + 1), false)


## Process a Run / Flee Command
func execute_run_action(caster_speed: int, enemy_avg_speed: int) -> void:
	var final_flee_chance: float = CombatMath.flee_chance(base_flee_chance, caster_speed, enemy_avg_speed)

	if randf() <= final_flee_chance:
		GameLogger.combat("The party successfully fled from battle!")
		SignalBus.party_flee_attempted.emit(true)
		_toast("The party successfully fled from battle!", false)
		_finish_battle(false)
	else:
		GameLogger.combat("Escape failed! The enemies block your retreat!")
		SignalBus.party_flee_attempted.emit(false)
		_toast("Escape failed! The enemies block your retreat!", true)


# ==============================================================================
# ENEMY TURN
# ==============================================================================
func _run_enemy_turn(enemy: Combatant, serial: int) -> void:
	_is_resolving_action = true

	# If this enemy spent its previous turn charging, unleash the telegraphed heavy attack!
	if enemy.is_charging:
		var charged_ab: Resource = enemy.charged_ability
		var charge_name: String = enemy.charge_label if not enemy.charge_label.is_empty() else "HEAVY ASSAULT"
		enemy.is_charging = false
		enemy.charged_ability = null
		enemy.charge_label = ""
		SignalBus.enemy_charging_changed.emit(enemy.id, false, "")
		_toast("🔥 %s UNLEASHES %s!" % [enemy.name.to_upper(), charge_name.to_upper()], true)
		if is_instance_valid(charged_ab):
			if SignalBus.has_signal(&"enemy_special_attack_started"):
				SignalBus.enemy_special_attack_started.emit(enemy.id)
			else:
				SignalBus.enemy_attack_started.emit(enemy.id)
			var kind: StringName = &"SKILL" if charged_ab is SkillData else &"SPELL"
			await _execute_ability(enemy, charged_ab, kind, -1, serial)
		else:
			await _execute_charged_assault(enemy, serial)
		if not _is_same_battle(serial):
			return
		_end_action(enemy, serial)
		return

	# Bosses & heavy elites can telegraph a charged heavy attack a turn ahead
	if _can_enemy_charge(enemy) and randf() < 0.35:
		var heavy_ab: Resource = _choose_charged_ability(enemy)
		var label: String = AbilityInfo.display_name(heavy_ab) if is_instance_valid(heavy_ab) else "DEVASTATING STRIKE"
		enemy.is_charging = true
		enemy.charged_ability = heavy_ab
		enemy.charge_label = label
		SignalBus.enemy_charging_changed.emit(enemy.id, true, label)
		SignalBus.edge_flash_requested.emit(Color(1.0, 0.15, 0.12, 0.75), 0.55)
		_play_enemy_type_sound(enemy, "attack")
		GameLogger.combat("⚠️ %s is CHARGING %s! Defend or shield!" % [enemy.name, label])
		_toast("⚠️ %s is CHARGING %s! DEFEND!" % [enemy.name, label], true)
		await _wait(0.65)
		if not _is_same_battle(serial):
			return
		_end_action(enemy, serial)
		return

	var ability: Resource = _choose_enemy_spell(enemy)
	if is_instance_valid(ability):
		if SignalBus.has_signal(&"enemy_special_attack_started"):
			SignalBus.enemy_special_attack_started.emit(enemy.id)
		else:
			SignalBus.enemy_attack_started.emit(enemy.id)
		var kind: StringName = &"SKILL" if ability is SkillData else &"SPELL"
		await _execute_ability(enemy, ability, kind, -1, serial)
	else:
		await _execute_physical_attack(enemy, -1, serial)

	if not _is_same_battle(serial):
		return
	_end_action(enemy, serial)


func _can_enemy_charge(enemy: Combatant) -> bool:
	if enemy == null or enemy.is_player or enemy.current_hp <= 0:
		return false
	if CombatFormation.is_boss(enemy.ref):
		return true
	return enemy.max_hp >= 120


func _choose_charged_ability(enemy: Combatant) -> Resource:
	if not enemy.can_cast_spells or enemy.spells.is_empty():
		return null
	var locked_magic: bool = enemy.has_effect_type(&"LOCK_MAGIC")
	var best_aoe: Resource = null
	var best_any: Resource = null
	for ab: Resource in enemy.spells:
		if not is_instance_valid(ab):
			continue
		if locked_magic and ab is SpellData:
			continue
		var tt: int = int(ab.get("target_type")) if "target_type" in ab else 0
		if tt == CombatTargeting.TargetType.ALL_ENEMY:
			best_aoe = ab
		elif best_any == null:
			best_any = ab
	return best_aoe if best_aoe != null else best_any


func _execute_charged_assault(attacker: Combatant, serial: int) -> void:
	if SignalBus.has_signal(&"enemy_special_attack_started"):
		SignalBus.enemy_special_attack_started.emit(attacker.id)
	else:
		SignalBus.enemy_attack_started.emit(attacker.id)
	_play_enemy_type_sound(attacker, "attack")
	await _wait(enemy_attack_windup)
	if not _is_same_battle(serial):
		return
	var living_party: Array[Combatant] = CombatTargeting.living(combatants, true)
	for t: Combatant in living_party:
		if t.current_hp <= 0:
			continue
		var is_guarding: bool = guarding_characters.has(t.slot_index)
		if is_guarding:
			_emit_shield_block(t)
		var dmg: int = CombatMath.physical_damage(attacker, t, attacker.attack_type, is_guarding, weakness_multiplier, 1.55)
		dmg = CombatMath.cap_enemy_hit(attacker, t, dmg, true, is_guarding)
		if t.has_effect_type(&"PARRY") and not t.sig.has("counter"):
			dmg = maxi(1, roundi(float(dmg) * 0.5))
		GameLogger.combat("%s's Charged Assault struck %s for %d damage!" % [attacker.name, t.name, dmg])
		_apply_damage_to_combatant(t, dmg, attacker, null, false, attacker.attack_type)


func _choose_enemy_spell(enemy: Combatant) -> Resource:
	if not enemy.can_cast_spells or enemy.spells.is_empty():
		return null
	if randf() > enemy_spell_chance:
		return null
	var locked_magic: bool = enemy.has_effect_type(&"LOCK_MAGIC")
	var affordable: Array[Resource] = []
	for ab: Resource in enemy.spells:
		if not is_instance_valid(ab):
			continue
		if locked_magic and ab is SpellData:
			continue
		var cost: int = int(ab.get("energy_cost")) if "energy_cost" in ab else 0
		if cost > 0 and enemy.max_mp > 0 and enemy.current_mp < cost:
			continue
		affordable.append(ab)
	if affordable.is_empty():
		return null
	return affordable.pick_random()


## Resolves EnemyData.spell_ids (or other spell properties) into SpellData resources, once per battle.
func _resolve_enemy_spells(enemy_ref: Resource) -> Array[Resource]:
	var found: Array[Resource] = []
	for key: String in ["spell_ids", "spells", "known_spells", "abilities"]:
		if not key in enemy_ref:
			continue
		var val: Variant = enemy_ref.get(key)
		var entries: Array = val if val is Array else [val]
		for entry in entries:
			if entry is Resource:
				found.append(entry as Resource)
			elif entry is String and not str(entry).strip_edges().is_empty():
				var spell: Resource = _load_spell_by_id(str(entry))
				if is_instance_valid(spell):
					found.append(spell)
				else:
					GameLogger.combat("[AI] Unknown spell id '%s' on %s" % [entry, enemy_ref.get("enemy_name")])
	return found


func _load_spell_by_id(spell_id: String) -> Resource:
	if spell_id.begins_with("res://"):
		return load(spell_id) as Resource if ResourceLoader.exists(spell_id) else null

	var sp: Resource = AbilityLibrary.spell_by_id(spell_id)
	if is_instance_valid(sp):
		return sp
	return AbilityLibrary.skill_by_id(spell_id)


# ==============================================================================
# SPELLS & SKILLS (players and enemies)
# ==============================================================================
func _execute_ability(caster: Combatant, ability: Resource, kind: StringName, target_index: int, serial: int) -> void:
	if not is_instance_valid(ability):
		GameLogger.combat("%s tried to use an ability, but none was selected." % caster.name)
		return

	var ability_name: String = AbilityInfo.display_name(ability)
	var category: String = AbilityInfo.category(ability)
	var skill_id: String = AbilityInfo.id(ability)
	var throw_anim_override: String = ""
	var hit_count: int = 1

	if kind == &"SPELL" and caster.has_effect_type(&"LOCK_MAGIC"):
		_toast("%s is silenced and can't cast %s!" % [caster.name, ability_name], true)
		return

	# Ammo availability before spending mana (consume only after the accuracy check lands).
	if kind == &"SKILL" and skill_id == "sk_deadly_throw":
		if not is_instance_valid(_find_throw_blade_or_star(caster)):
			_toast("%s has no knives or stars to throw!" % caster.name, true)
			return
	elif kind == &"SKILL" and skill_id == "sk_dual_flask":
		if not _has_flask_ammo(caster, 2):
			_toast("%s needs at least 2 flasks for Dual Flask!" % caster.name, true)
			return
		hit_count = 2

	var is_revive: bool = AbilityInfo.is_revive(ability)
	var targets: Array[Combatant] = _resolve_ability_targets(caster, ability, target_index, is_revive)
	if targets.is_empty():
		return
	var cast: Dictionary = {}
	var cost: int = int(ability.get("energy_cost")) if "energy_cost" in ability else 0
	if ability is SpellData:
		cost = signatures.spell_cost(caster, ability, targets)
		if caster.current_mp >= cost or not caster.is_player:
			cast = signatures.begin_spell(caster, ability, targets)
	if cost > 0 and (caster.is_player or caster.max_mp > 0):
		if caster.current_mp < cost:
			if caster.is_player:
				_toast("%s doesn't have enough MANA to cast %s!" % [caster.name, ability_name], true)
			return
		caster.current_mp -= cost
		_sync_mp_to_ref(caster)
		if caster.is_player:
			SignalBus.character_mana_changed.emit(caster.slot_index, caster.current_mp, caster.max_mp)
		else:
			GameLogger.combat("%s spent %d MP on %s (%d/%d MP left)." % [caster.name, cost, ability_name, caster.current_mp, caster.max_mp])

	if kind == &"SKILL":
		var accuracy: float = float(ability.get("accuracy")) if "accuracy" in ability else 100.0
		accuracy *= caster.get_stat_multiplier(&"accuracy")
		if randf() * 100.0 > accuracy:
			if is_instance_valid(AudioManager) and AudioManager.has_method("play_miss_sound"):
				AudioManager.play_miss_sound(true)
			GameLogger.combat("%s used %s, but it MISSED!" % [caster.name, ability_name])
			_toast("%s's %s missed!" % [caster.name, ability_name], caster.is_player)
			return
		if is_instance_valid(AudioManager):
			AudioManager.play_skill_sound(ability_name)

	if kind == &"SKILL" and skill_id == "sk_deadly_throw":
		var thrown: ItemData = _consume_throw_blade_or_star(caster)
		if not is_instance_valid(thrown):
			_toast("%s has no knives or stars to throw!" % caster.name, true)
			return
		throw_anim_override = thrown.get_throw_anim()
	elif kind == &"SKILL" and skill_id == "sk_dual_flask":
		if not _consume_flask_ammo(caster, 2):
			_toast("%s needs at least 2 flasks for Dual Flask!" % caster.name, true)
			return
		throw_anim_override = "big_potion_throw"

	# Cast VFX once, then wind up
	SignalBus.ability_vfx_started.emit(ability, caster.is_player, targets.size())
	var anim_name: String = throw_anim_override
	if anim_name.is_empty():
		anim_name = str(ability.get("animation")) if "animation" in ability else "NONE"
	if kind == &"SKILL" and (anim_name == "NONE" or anim_name.is_empty()):
		anim_name = _default_skill_anim(ability, category)

	if not caster.is_player and kind == &"SPELL":
		var element: ItemData.ElementalBase = (ability as SpellData).element if ability is SpellData else ItemData.ElementalBase.NONE
		var ally_id: String = "" if targets[0].is_player else targets[0].id
		SignalBus.spell_vfx_requested.emit(anim_name, element, caster.id, ally_id, spell_windup)
		if ally_id.is_empty():
			SignalBus.camera_shake_requested.emit(0.6)
	elif ThrowAnimator.has_clip(anim_name):
		SignalBus.throw_requested.emit(anim_name)
	elif anim_name == "potion_throw" or ability_name == "Alchemy Bomb":
		SignalBus.weapon_swing_requested.emit("potion_throw")
	elif anim_name != "NONE" and not anim_name.is_empty():
		var vfx_element: ItemData.ElementalBase = ItemData.ElementalBase.NONE
		if ability is SpellData:
			vfx_element = (ability as SpellData).element
		SignalBus.spell_vfx_requested.emit(anim_name, vfx_element, "", "", spell_windup)
		SignalBus.camera_shake_requested.emit(0.6)
		if kind == &"SKILL" and caster.is_player and category == "DAMAGE":
			_emit_skill_weapon_swing(caster, anim_name)
	elif kind == &"SKILL" and caster.is_player and category == "DAMAGE":
		_emit_weapon_swing(caster, caster.attack_type)

	await _wait(spell_windup)
	if not _is_same_battle(serial):
		return

	var power: float = CombatMath.ability_power(caster, ability, kind)
	var status_id: String = AbilityInfo.status_id(ability)
	var duration: int = CombatMath.ability_duration(ability, kind)

	for t: Combatant in targets:
		if t.current_hp <= 0 and not is_revive:
			continue
		match category:
			"DAMAGE":
				for _hit: int in range(hit_count):
					if t.current_hp <= 0:
						break
					if _hit > 0 and caster.is_player:
						# Each extra hit gets its own swing / throw.
						_emit_extra_hit_swing(caster, anim_name, ability_name)
						await _wait(player_attack_windup)
						if not _is_same_battle(serial):
							return
						if t.current_hp <= 0:
							break
					var damage: int = _calculate_ability_damage(caster, t, ability, kind, power)
					var before: int = t.current_hp
					if ability is SkillData and CombatMath.skill_element(caster, ability) == ItemData.EffectElement.BLADE:
						damage = signatures.blade_bonus(caster, t, "BLADE", damage)
					if ability is SpellData:
						damage = roundi(damage * float(cast["scale"]))
						if ability.element != ItemData.ElementalBase.NONE and t.sig.erase("catalyst"):
							damage = roundi(damage * 1.25)
					damage = CombatMath.cap_enemy_hit(caster, t, damage, targets.size() > 1, _is_guarding(t))
					GameLogger.combat("%s used %s on %s for %d damage" % [caster.name, ability_name, t.name, damage])
					_apply_damage_to_combatant(t, damage, caster, ability, kind == &"SPELL", "SPELL" if kind == &"SPELL" else caster.attack_type)
					if ability is SpellData:
						signatures.spell_hit(caster, t, cast, before - t.current_hp)
				if t.current_hp > 0 and not status_id.is_empty():
					_apply_status(t, status_id, caster, duration)
			"HEAL":
				var heal_amt: int = maxi(1, roundi(power))
				var old_hp: int = t.current_hp
				if ability is SpellData and caster.kit.has("Triage") and old_hp < t.max_hp * 0.35:
					heal_amt = roundi(heal_amt * 1.2)
				_heal_combatant(t, heal_amt, ability_name)
				if targets.size() == 1:
					signatures.remember(t, t.current_hp - old_hp)
				if ability is SpellData:
					signatures.spell_heal(caster, t, t.current_hp - old_hp, cast)
				if skill_id == "sp_nano_repair":
					var cured_poison: Array[String] = t.cleanse_effects("ANTIDOTE")
					if not cured_poison.is_empty():
						GameLogger.combat("%s purged %s from %s" % [ability_name, ", ".join(cured_poison), t.name])
						_toast("Cured %s on %s!" % [", ".join(cured_poison), t.name], false)
				if skill_id == "sp_stimulant_mist" and t.max_mp > 0:
					var mp_restore: int = maxi(1, roundi(power * 0.5))
					t.current_mp = mini(t.max_mp, t.current_mp + mp_restore)
					_sync_mp_to_ref(t)
					if t.is_player:
						SignalBus.character_mana_changed.emit(t.slot_index, t.current_mp, t.max_mp)
					GameLogger.combat("%s restored %d MP to %s (%d/%d MP)" % [ability_name, mp_restore, t.name, t.current_mp, t.max_mp])
				if not status_id.is_empty():
					_apply_status(t, status_id, caster, duration)
				elif kind == &"SPELL" and duration > 1:
					t.add_effect(ActiveEffect.new(AbilityInfo.id(ability), ability_name, duration - 1, &"HOT", &"", power, caster.id))
			"BUFF":
				if not status_id.is_empty():
					_apply_status(t, status_id, caster, duration)
				else:
					t.add_effect(ActiveEffect.new(AbilityInfo.id(ability), ability_name, duration, &"STAT_BUFF", &"defense", power, caster.id))
					GameLogger.combat("%s: %s gains +%.0f defense for %d turns" % [ability_name, t.name, power, duration])
			"DEBUFF":
				if skill_id == "sp_feedback_glitch" and t.max_mp > 0:
					var drained: int = mini(t.current_mp, maxi(1, roundi(power)))
					t.current_mp -= drained
					_sync_mp_to_ref(t)
					if t.is_player:
						SignalBus.character_mana_changed.emit(t.slot_index, t.current_mp, t.max_mp)
					GameLogger.combat("%s drained %d MP from %s!" % [ability_name, drained, t.name])
					if drained > 0:
						_toast("%s lost %d MP!" % [t.name, drained], t.is_player)
				if not status_id.is_empty():
					_apply_status(t, status_id, caster, duration)
				else:
					t.add_effect(ActiveEffect.new(AbilityInfo.id(ability), ability_name, duration, &"STAT_BUFF", &"defense", -power, caster.id))
					GameLogger.combat("%s: %s loses %.0f defense for %d turns" % [ability_name, t.name, power, duration])
			_:
				if ability is SkillData and (ability as SkillData).effect_type == SkillData.EffectType.TAUNT:
					var taunt_dur: int = maxi(2, duration)
					t.add_effect(ActiveEffect.new("eff_taunt", "Taunt", taunt_dur, &"TAUNT", &"", 1.0, caster.id))
					t.add_effect(ActiveEffect.new("eff_taunt_def", "Braced", taunt_dur, &"STAT_PCT", &"defense", maxf(25.0, power), caster.id))
					GameLogger.combat("%s activated %s! Drawing enemy attacks (+%.0f%% DEF) for %d turns." % [t.name, ability_name, maxf(25.0, power), taunt_dur])
					_toast("🛡 %s TAUNTED the enemy!" % t.name, false)
				elif ability is SkillData and (ability as SkillData).effect_type == SkillData.EffectType.PARRY:
					var parry_dur: int = maxi(2, duration)
					t.add_effect(ActiveEffect.new("eff_parry", "Riposte", parry_dur, &"PARRY", &"", 1.0, caster.id))
					GameLogger.combat("%s entered %s! Parrying & countering melee attacks for %d turns." % [t.name, ability_name, parry_dur])
					_toast("⚔ %s entered Riposte Stance!" % t.name, false)
				elif skill_id == "sp_cleanse":
					var cured: Array[String] = t.cleanse_effects("CLEANSE")
					if cured.is_empty():
						_toast("%s has no ailments to cleanse." % t.name, false)
					else:
						GameLogger.combat("%s cleansed %s from %s" % [ability_name, ", ".join(cured), t.name])
						_toast("%s cleansed %s!" % [t.name, ", ".join(cured)], false)
				elif skill_id == "sp_dispel":
					var dispelled: Array[String] = t.dispel_positive_effects()
					if dispelled.is_empty():
						_toast("%s has no buffs to dispel." % t.name, false)
					else:
						GameLogger.combat("%s dispelled %s from %s" % [ability_name, ", ".join(dispelled), t.name])
						_toast("Dispelled %s from %s!" % [", ".join(dispelled), t.name], false)
				elif not status_id.is_empty():
					_apply_status(t, status_id, caster, duration)
				else:
					GameLogger.combat("%s used %s (no combat effect)" % [caster.name, ability_name])

	signatures.finish_spell(caster, cast)


## Ability damage to one target (formula: CombatMath.ability_damage). Adds guard state + logging.
func _calculate_ability_damage(caster: Combatant, target: Combatant, ability: Resource, kind: StringName, power: float) -> int:
	if kind == &"SPELL" and CombatMath.spell_hits_weakness(target, ability):
		GameLogger.combat("%s is weak to magic!" % target.name)
	return CombatMath.ability_damage(caster, target, ability, kind, power, _is_guarding(target), weakness_multiplier)


func _resolve_ability_targets(caster: Combatant, ability: Resource, target_index: int, allow_dead_ally: bool) -> Array[Combatant]:
	return CombatTargeting.resolve_ability_targets(combatants, caster, ability, target_index, allow_dead_ally)


# ==============================================================================
# STATUS EFFECTS (data-driven from Data/StatusEffects via StatusEffectDatabase)
# ==============================================================================
func _apply_status(target: Combatant, status_id: String, caster: Combatant = null, duration_override: int = 0) -> void:
	var data: StatusEffectData = StatusEffectDatabase.get_effect(status_id)
	if not is_instance_valid(data):
		GameLogger.combat("Unknown status effect '%s' - nothing applied" % status_id)
		return

	var runtime_type: StringName = &""
	match data.modifier_type:
		StatusEffectData.ModifierType.CC_SKIP_TURN:
			runtime_type = &"SKIP_TURN"
		StatusEffectData.ModifierType.CC_LOCK_MAGIC:
			runtime_type = &"LOCK_MAGIC"
		StatusEffectData.ModifierType.PERCENT_MAX_HP_TICK:
			runtime_type = &"DOT"
	if data.type == StatusEffectData.EffectType.NEGATIVE and target.is_immune_to_status(data.effect_id, runtime_type):
		GameLogger.combat("%s is IMMUNE to %s!" % [target.name, data.name])
		_toast("%s resisted %s (IMMUNE)!" % [target.name, data.name], false)
		return

	var duration: int = maxi(data.duration, duration_override)
	var caster_id: String = caster.id if caster != null else ""
	var value: float = data.modifier_value
	var effect: ActiveEffect = null

	match data.modifier_type:
		StatusEffectData.ModifierType.MULTIPLIER:
			effect = ActiveEffect.new(data.effect_id, data.name, duration, &"STAT_PCT", CombatMath.modifier_stat_name(data.modifier_stat), value, caster_id)
		StatusEffectData.ModifierType.PERCENT_MAX_HP_HEAL:
			effect = ActiveEffect.new(data.effect_id, data.name, duration, &"HOT", &"", maxf(1.0, target.max_hp * value / 100.0), caster_id)
		StatusEffectData.ModifierType.PERCENT_MAX_HP_TICK:
			effect = ActiveEffect.new(data.effect_id, data.name, duration, &"DOT", &"", maxf(1.0, target.max_hp * value / 100.0), caster_id)
		StatusEffectData.ModifierType.PERCENT_SHIELD:
			effect = ActiveEffect.new(data.effect_id, data.name, duration, &"SHIELD", &"", maxf(1.0, target.max_hp * value / 100.0), caster_id)
		StatusEffectData.ModifierType.PERCENT_MAGIC_SHIELD:
			effect = ActiveEffect.new(data.effect_id, data.name, duration, &"MAGIC_SHIELD", &"", maxf(1.0, target.max_hp * value / 100.0), caster_id)
		StatusEffectData.ModifierType.CC_SKIP_TURN:
			effect = ActiveEffect.new(data.effect_id, data.name, duration, &"SKIP_TURN", &"", value, caster_id)
			target.meter = 0.0
			SignalBus.turn_meter_updated.emit(target.id, 0.0)
		StatusEffectData.ModifierType.CC_LOCK_MAGIC:
			effect = ActiveEffect.new(data.effect_id, data.name, duration, &"LOCK_MAGIC", &"", value, caster_id)
		StatusEffectData.ModifierType.FLAT:
			effect = ActiveEffect.new(data.effect_id, data.name, duration, &"STAT_BUFF", CombatMath.modifier_stat_name(data.modifier_stat), value, caster_id)

	if effect == null:
		return
	target.add_effect(effect)
	GameLogger.combat("%s is affected by %s (%d turns)" % [target.name, data.name, duration])
	_toast("%s: %s" % [target.name, data.name], target.is_player and data.type == StatusEffectData.EffectType.NEGATIVE)


# ==============================================================================
# ITEMS
# ==============================================================================
func _execute_item_use_in_combat(acting_char: Combatant, target_slot_index: int) -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if not is_instance_valid(gs) or not "inventory" in gs or gs.inventory == null:
		return

	var inv: Inventory = gs.inventory as Inventory
	var target_mgr: Node = get_tree().root.get_node_or_null("TargetSelectionManager")
	var item_slot_idx: int = target_mgr.call("get_pending_slot_index") if is_instance_valid(target_mgr) and target_mgr.has_method("get_pending_slot_index") else -1
	if inv == null or item_slot_idx < 0 or item_slot_idx >= inv.size():
		GameLogger.combat("CombatManager: Invalid item slot index %d requested!" % item_slot_idx)
		return

	var item: ItemData = inv.get_items()[item_slot_idx]
	if not is_instance_valid(item):
		return

	if item.effects.strip_edges().to_upper() == "CURESTATUS":
		var cure_tag: String = item.effect_stat.strip_edges().to_upper()
		var target_c: Combatant = _find_combatant_by_slot(target_slot_index, true)
		if target_c == null:
			target_c = acting_char
		var cured: Array[String] = target_c.cleanse_effects(cure_tag)
		if cured.is_empty():
			_toast("%s had no matching ailments to cure." % target_c.name, true)
		else:
			inv.item_used.emit(item)
			inv.consume_one(item_slot_idx)
			GameLogger.combat("%s used %s on %s, curing %s" % [acting_char.name, item.item_name, target_c.name, ", ".join(cured)])
			_toast("%s cured %s on %s!" % [item.item_name, ", ".join(cured), target_c.name], false)
		return

	var measure: bool = acting_char.kit.has("Careful Measure") and not acting_char.sig.has("measure") and item.item_type == ItemData.ItemType.POTION
	var scale: float = 1.25 if measure else 1.0
	match item.get_battle_target_type():
		ItemData.TargetType.ALL_PARTY:
			var party_refs: Array = []
			for c: Combatant in combatants:
				if c.is_player and is_instance_valid(c.ref):
					party_refs.append(c.ref)
			if inv.use_item_on_targets(item_slot_idx, party_refs, scale):
				if measure:
					acting_char.sig["measure"] = true
				_sync_party_from_refs()
				_toast("%s used %s on the whole party!" % [acting_char.name, item.item_name], false)
			else:
				_toast("%s had no effect." % item.item_name, true)

		ItemData.TargetType.ALL_ENEMIES, ItemData.TargetType.SINGLE_ENEMY:
			await _use_offensive_item(acting_char, inv, item_slot_idx, item, target_slot_index)

		_:
			# SINGLE_PARTY_MEMBER / NONE: one party member (falls back to the user)
			var target_cat: Resource = null
			var target_c: Combatant = _find_combatant_by_slot(target_slot_index, true)
			if target_c != null:
				target_cat = target_c.ref
			if not is_instance_valid(target_cat):
				target_cat = acting_char.ref
			if is_instance_valid(target_cat) and inv.use_item(item_slot_idx, target_cat, scale):
				if measure:
					acting_char.sig["measure"] = true
				if target_c != null:
					signatures.remember(target_c, int(target_cat.get("current_hp")) - target_c.current_hp)
				_sync_party_from_refs()
				_toast("%s used %s." % [acting_char.name, item.item_name], false)
			else:
				_toast("The item had no effect.", true)


## Items aimed at enemies: damage = effect_amount (falls back to attack_bonus / heal_amount),
## plus any granted_status_effects. ALL_ENEMIES hits every enemy, SINGLE_ENEMY hits target_index.
func _use_offensive_item(acting_char: Combatant, inv: Inventory, item_slot_idx: int, item: ItemData, target_index: int) -> void:
	var targets: Array[Combatant] = []
	if item.get_battle_target_type() == ItemData.TargetType.ALL_ENEMIES:
		for c: Combatant in combatants:
			if not c.is_player and c.current_hp > 0:
				targets.append(c)
	else:
		var foe: Combatant = _pick_opponent(acting_char, target_index)
		if foe != null:
			targets.append(foe)
	if targets.is_empty():
		_toast("No enemies to target!", true)
		return

	if item.is_throwable:
		_emit_throw_anim(item.get_throw_anim())
		var throw_serial: int = _battle_serial
		await _wait(player_attack_windup)
		if not _is_same_battle(throw_serial):
			return
		_throw_item(acting_char, item, targets)
		inv.item_used.emit(item)
		inv.consume_one(item_slot_idx)
		if item.crafted_throwable and acting_char.kit.has("Stable Mixture") and not acting_char.sig.has("mixture"):
			acting_char.sig["mixture"] = true
			signatures.energy(acting_char, 3)
		return

	var damage: int = int(item.effect_amount)
	if damage <= 0:
		damage = item.attack_bonus if item.attack_bonus > 0 else item.heal_amount
	var is_magic: bool = item.effect_element == ItemData.EffectElement.MAGIC

	_toast("%s threw %s!" % [acting_char.name, item.item_name], false)
	for t: Combatant in targets:
		if damage > 0:
			var dealt: float = float(damage)
			if is_magic:
				dealt *= 1.0 - t.get_resist(ItemData.EffectElement.MAGIC)
			elif t.weakness != ItemData.EffectElement.NONE and t.weakness == item.effect_element:
				dealt *= weakness_multiplier
			_apply_damage_to_combatant(t, maxi(1, roundi(dealt)), acting_char, item, is_magic, "SPELL" if is_magic else "BASH")
		if t.current_hp > 0:
			for status_id: String in item.granted_status_effects:
				_apply_status(t, status_id, acting_char)

	inv.item_used.emit(item)
	inv.consume_one(item_slot_idx)


## Thrown items (ItemData.is_throwable): each target rolls to hit off the thrower's DEX vs the target's
## speed, then takes CombatMath.throw_damage (STR-scaled, ignores half the armour), maybe a DEX crit,
## plus its Burn / Freeze / Stun chance and granted_status_effects. Formulas + tuning: CombatMath "Throwing".
func _throw_item(acting_char: Combatant, item: ItemData, targets: Array[Combatant]) -> void:
	var dex: int = _thrower_dexterity(acting_char)
	var strength: int = _thrower_strength(acting_char)
	var element: int = int(item.effect_element) if item.effect_element != ItemData.EffectElement.NONE else int(ItemData.EffectElement.RANGED)
	_toast("%s threw %s!" % [acting_char.name, item.item_name], false)
	for t: Combatant in targets:
		var hit_chance: float = CombatMath.throw_hit_chance(dex, t.speed)
		if randf() > hit_chance:
			GameLogger.combat("%s's %s missed %s (%d%% to hit)" % [acting_char.name, item.item_name, t.name, roundi(hit_chance * 100.0)])
			_toast("%s missed %s!" % [item.item_name, t.name], true)
			continue
		var dmg: int = CombatMath.throw_damage(item.get_throw_power(), strength, t, weakness_multiplier, element)
		var crit: bool = randf() < CombatMath.throw_crit_chance(dex)
		if crit:
			dmg = roundi(float(dmg) * CombatMath.THROW_CRIT_MULT)
			_toast("Critical throw!", false)
		GameLogger.combat("%s threw %s at %s: %d damage%s (STR %d, DEX %d, %d%% to hit)" % [
			acting_char.name, item.item_name, t.name, dmg, " CRIT" if crit else "", strength, dex, roundi(hit_chance * 100.0)])
		_apply_damage_to_combatant(t, dmg, acting_char, item, false, "RANGED")
		if t.current_hp > 0:
			var proc: Dictionary = CombatMath.on_hit_proc(item)
			if not proc.is_empty() and randf() < float(proc["chance"]):
				_apply_status(t, str(proc["id"]), acting_char)
			for status_id: String in item.granted_status_effects:
				_apply_status(t, status_id, acting_char)


func _thrower_dexterity(c: Combatant) -> int:
	if c.is_player and is_instance_valid(c.ref):
		return CombatMath.cat_attribute(c.ref, &"dexterity", 10)
	return roundi(c.speed)


func _thrower_strength(c: Combatant) -> int:
	if c.is_player and is_instance_valid(c.ref):
		return CombatMath.cat_attribute(c.ref, &"strength", 10)
	return roundi(c.attack)


## Pulls HP/MP back from the CatCharacter resources after an item changed them.
func _sync_party_from_refs() -> void:
	for c: Combatant in combatants:
		if not c.is_player or not is_instance_valid(c.ref):
			continue
		if "current_hp" in c.ref:
			c.current_hp = clampi(int(c.ref.get("current_hp")), 0, c.max_hp)
		if "current_energy" in c.ref:
			c.current_mp = int(c.ref.get("current_energy"))
		elif "current_mp" in c.ref:
			c.current_mp = int(c.ref.get("current_mp"))
		SignalBus.character_health_changed.emit(c.slot_index, c.current_hp)
		SignalBus.character_mana_changed.emit(c.slot_index, c.current_mp, c.max_mp)


func _consume_ranged_ammo(acting_char: Combatant) -> bool:
	if not is_instance_valid(acting_char.ref):
		return true

	var cat: Resource = acting_char.ref
	var right_item: ItemData = null
	var left_item: ItemData = null
	if cat.has_method("get_equipped_item"):
		right_item = cat.call("get_equipped_item", "RIGHT_HAND") as ItemData
		left_item = cat.call("get_equipped_item", "LEFT_HAND") as ItemData

	var ammo_item: ItemData = null
	var ammo_slot: String = ""
	if _is_ammo_resource(left_item):
		ammo_item = left_item
		ammo_slot = "LEFT_HAND"
	elif _is_ammo_resource(right_item):
		ammo_item = right_item
		ammo_slot = "RIGHT_HAND"

	if not is_instance_valid(ammo_item):
		var launcher_name: String = right_item.item_name if is_instance_valid(right_item) else (left_item.item_name if is_instance_valid(left_item) else "Ranged Weapon")
		_notify_out_of_ammo(acting_char, launcher_name)
		return false

	if ammo_item.quantity <= 0:
		_notify_out_of_ammo(acting_char, ammo_item.item_name)
		return false

	ammo_item.quantity -= 1
	GameLogger.combat("%s fired 1 projectile from %s! (%d remaining)" % [acting_char.name, ammo_item.item_name, ammo_item.quantity])

	if ammo_item.quantity <= 0:
		if cat.has_method("unequip_item"):
			cat.call("unequip_item", ammo_slot)
		_toast("%s ran out of %s!" % [acting_char.name, ammo_item.item_name], true)

	return true


func _is_ammo_resource(item: ItemData) -> bool:
	return CombatMath.is_ammo_item(item)


## First knife / kunai / shuriken in hands or pack (does not consume).
func _find_throw_blade_or_star(acting_char: Combatant) -> ItemData:
	if is_instance_valid(acting_char.ref) and acting_char.ref.has_method("get_equipped_item"):
		for hand: String in ["LEFT_HAND", "RIGHT_HAND"]:
			var equipped: ItemData = acting_char.ref.call("get_equipped_item", hand) as ItemData
			if CombatMath.is_throw_blade_or_star(equipped) and equipped.quantity > 0:
				return equipped
	var inv: Inventory = GameState.inventory if is_instance_valid(GameState) else null
	if not is_instance_valid(inv):
		return null
	for stack: ItemData in inv.get_items():
		if CombatMath.is_throw_blade_or_star(stack) and stack.quantity > 0:
			return stack
	return null


## Consumes one knife / kunai / shuriken from equipped hands or the party pack. Returns the item used.
func _consume_throw_blade_or_star(acting_char: Combatant) -> ItemData:
	if is_instance_valid(acting_char.ref) and acting_char.ref.has_method("get_equipped_item"):
		for hand: String in ["LEFT_HAND", "RIGHT_HAND"]:
			var equipped: ItemData = acting_char.ref.call("get_equipped_item", hand) as ItemData
			if not CombatMath.is_throw_blade_or_star(equipped) or equipped.quantity <= 0:
				continue
			equipped.quantity -= 1
			GameLogger.combat("%s used 1 %s for Deadly Throw (%d left)" % [
				acting_char.name, equipped.item_name, equipped.quantity])
			if equipped.quantity <= 0 and acting_char.ref.has_method("unequip_item"):
				acting_char.ref.call("unequip_item", hand)
			return equipped

	var inv: Inventory = GameState.inventory if is_instance_valid(GameState) else null
	if not is_instance_valid(inv):
		return null
	for stack: ItemData in inv.get_items():
		if not CombatMath.is_throw_blade_or_star(stack) or stack.quantity <= 0:
			continue
		inv.remove_item(stack, 1)
		GameLogger.combat("%s used 1 %s from the pack for Deadly Throw" % [acting_char.name, stack.item_name])
		return stack
	return null


func _find_flask_ammo(acting_char: Combatant) -> Dictionary:
	var result: Dictionary = {"item": null, "slot": ""}
	if not is_instance_valid(acting_char.ref) or not acting_char.ref.has_method("get_equipped_item"):
		return result
	for hand: String in ["LEFT_HAND", "RIGHT_HAND"]:
		var item: ItemData = acting_char.ref.call("get_equipped_item", hand) as ItemData
		if is_instance_valid(item) and "FLASK" in (item.item_name + " " + item.item_id).to_upper():
			result["item"] = item
			result["slot"] = hand
			break
	return result


func _has_flask_ammo(acting_char: Combatant, amount: int) -> bool:
	var found: Dictionary = _find_flask_ammo(acting_char)
	var ammo_item: ItemData = found.get("item") as ItemData
	return is_instance_valid(ammo_item) and ammo_item.quantity >= amount


## Auto Battler check: could `ability` go on `target` right now, and would it do anything? Must be false
## whenever the action would be refused: a refused action reopens the turn and Auto would pick it again.
func can_auto_use(actor: Combatant, ability: Resource, target: Combatant) -> bool:
	if ability is SpellData:
		return signatures.spell_cost(actor, ability as SpellData, []) <= actor.current_mp
	var skill_id: String = AbilityInfo.id(ability)
	if skill_id.begins_with("sig_"):
		var signature: String = AbilityInfo.display_name(ability)
		if signature in ["Through Shot", "Pinning Shot"] and not _has_ranged_ammo(actor):
			return false
		return signatures.unavailable(actor, signature, target).is_empty() and signatures.worth_using(actor, signature, target)
	match skill_id:
		"sk_deadly_throw":
			return is_instance_valid(_find_throw_blade_or_star(actor))
		"sk_dual_flask":
			return _has_flask_ammo(actor, 2)
		FlaskBrewing.SKILL_ID:
			return FlaskBrewing.needs_batch(actor.ref as CatCharacter, GameState.inventory)
	return true


## Arrows, flasks or other ammo in hand. Same pick as _consume_ranged_ammo, without using any.
func _has_ranged_ammo(acting_char: Combatant) -> bool:
	for hand: String in ["LEFT_HAND", "RIGHT_HAND"]:
		var item: ItemData = acting_char.ref.call("get_equipped_item", hand) as ItemData
		if _is_ammo_resource(item):
			return item.quantity > 0
	return false


## Spends `amount` flask ammo from either hand. Returns false when not enough.
func _consume_flask_ammo(acting_char: Combatant, amount: int) -> bool:
	if amount <= 0:
		return true
	var found: Dictionary = _find_flask_ammo(acting_char)
	var ammo_item: ItemData = found.get("item") as ItemData
	var ammo_slot: String = str(found.get("slot", ""))
	if not is_instance_valid(ammo_item) or ammo_item.quantity < amount:
		return false

	ammo_item.quantity -= amount
	GameLogger.combat("%s spent %d flasks (%d remaining)" % [acting_char.name, amount, ammo_item.quantity])
	if ammo_item.quantity <= 0 and acting_char.ref.has_method("unequip_item"):
		acting_char.ref.call("unequip_item", ammo_slot)
		_toast("%s ran out of %s!" % [acting_char.name, ammo_item.item_name], true)
	return true


## Brew Flasks in battle: takes the turn. False (turn kept) when it can't be done.
func _brew_flasks(actor: Combatant, skill: SkillData) -> bool:
	var cat: CatCharacter = actor.ref as CatCharacter
	if cat == null or actor.current_mp < skill.energy_cost:
		_toast("Not enough energy", true)
		return false
	var brewed: ItemData = FlaskBrewing.brew(cat, skill, GameState.inventory)
	if brewed == null:
		_toast("Inventory full. Could not brew flasks.", true)
		return false
	actor.current_mp -= skill.energy_cost
	_sync_mp_to_ref(actor)
	SignalBus.character_mana_changed.emit(actor.slot_index, actor.current_mp, actor.max_mp)
	AudioManager.play_skill_sound(skill.skill_name)
	_refresh_hand_weapon(actor)
	GameLogger.combat("%s brewed %d x %s" % [actor.name, brewed.quantity, brewed.item_name])
	_toast("%s brewed %d x %s!" % [actor.name, brewed.quantity, brewed.item_name], false)
	return true


## After the last flask in hand is thrown, the next ones come from the pack.
func _reload_flasks(actor: Combatant) -> void:
	var cat: CatCharacter = actor.ref as CatCharacter
	if cat == null or actor.attack_type != "RANGED" or GameState.inventory == null:
		return
	var loaded: ItemData = FlaskBrewing.reload_from_pack(cat, GameState.inventory)
	if loaded != null:
		_refresh_hand_weapon(actor)
		_toast("%s takes %d x %s from the pack." % [actor.name, loaded.quantity, loaded.item_name], false)


## Element of the flask in hand (ItemData.effect_element), NONE for plain flasks and every other weapon.
func _flask_element(cat: Resource) -> int:
	if not cat.has_method("get_equipped_item"):
		return ItemData.EffectElement.NONE
	for hand: String in ["LEFT_HAND", "RIGHT_HAND"]:
		var item: ItemData = cat.call("get_equipped_item", hand) as ItemData
		if FlaskBrewing.is_flask(item):
			return item.effect_element
	return ItemData.EffectElement.NONE


## Re-reads the main hand after it changed mid-battle (same rules as _build_player_combatant).
func _refresh_hand_weapon(c: Combatant) -> void:
	var weapon_atk: int = 0
	c.on_hit_statuses.clear()
	c.weapon_element = _flask_element(c.ref)
	for entry: Dictionary in _get_equipped_items(c.ref):
		var item: ItemData = entry["item"] as ItemData
		var slot_name: String = entry["slot"]
		if _is_hand_weapon(item, slot_name) and (slot_name != "LEFT_HAND" or CombatMath.is_ammo_item(item)):
			weapon_atk += item.attack_bonus
		var is_offhand: bool = slot_name == "LEFT_HAND" and _is_hand_weapon(item, slot_name) and not CombatMath.is_ammo_item(item)
		var proc: Dictionary = CombatMath.on_hit_proc(item)
		if not is_offhand and not proc.is_empty():
			c.on_hit_statuses.append(proc)
	c.strength += weapon_atk - c.weapon_attack
	c.weapon_attack = weapon_atk
	c.attack_type = str(c.ref.call("get_attack_type_string"))
	c.reach = _resolve_hand_reach(c.ref, "RIGHT_HAND", c.attack_type)


func _notify_out_of_ammo(acting_char: Combatant, weapon_or_ammo_name: String) -> void:
	var msg: String = "No ammo! %s has no projectiles for %s!" % [acting_char.name, weapon_or_ammo_name]
	GameLogger.combat(msg)
	_toast(msg, true)


# ==============================================================================
# DAMAGE & HEALING
# ==============================================================================
## Weapon damage (formula: CombatMath.physical_damage). Adds guard state + logging.
func _calculate_physical_damage(attacker: Combatant, defender: Combatant, attack_type: String = "UNARMED", power_multiplier: float = 1.0) -> int:
	if attacker == null or defender == null:
		return 1
	if _is_guarding(defender):
		GameLogger.combat("%s is guarding! (50%% damage)" % defender.name)
		_emit_shield_block(defender)
	var element: int = CombatMath.weapon_hit_element(attacker, attack_type)
	if CombatMath.is_weak_to(defender, element):
		GameLogger.combat("%s is weak to %s!" % [defender.name, ItemData.EffectElement.keys()[element]])
	return CombatMath.physical_damage(attacker, defender, attack_type, _is_guarding(defender), weakness_multiplier, power_multiplier)


## Guarding party members take half damage until their next turn.
func _is_guarding(target: Combatant) -> bool:
	return target.is_player and guarding_characters.has(target.slot_index)


## A guarding cat with a shield blocks with it: raise the first-person shield (WeaponAnimator).
func _emit_shield_block(defender: Combatant) -> void:
	if defender != null and defender.is_player and defender.has_shield:
		SignalBus.shield_raise_requested.emit()


## Living-or-not party combatant in formation slot `slot_index` (null if none).
func _party_combatant_at(slot_index: int) -> Combatant:
	for c: Combatant in combatants:
		if c.is_player and c.slot_index == slot_index:
			return c
	return null


## Smallest hit an enemy can land on a party member (see _apply_damage_to_combatant).
const MIN_ENEMY_HIT_DAMAGE: int = 2
## Chance that a floored hit does MIN_ENEMY_HIT_DAMAGE + 1 instead.
const MIN_ENEMY_HIT_BONUS_CHANCE: float = 0.25


## hit_kind: BLADE / BASH / RANGED / MAGIC / UNARMED for weapon hits, "SPELL" for magic, "DOT" for ticks.
func _apply_damage_to_combatant(target: Combatant, damage: int, attacker: Combatant = null, source: Resource = null, is_magic: bool = false, hit_kind: String = "", secondary: bool = false) -> void:
	if target == null or target.current_hp <= 0 or damage <= 0:
		return

	var final_damage: int = damage
	if hit_kind not in ["DOT", "TRANSFER"]:
		final_damage = target.absorb_with_shields(damage, is_magic)
		if final_damage < damage:
			GameLogger.combat("%s's shield absorbed %d damage" % [target.name, damage - final_damage])
	if final_damage <= 0:
		_toast("%s's shield absorbed the hit!" % target.name, false)
		return

	# Enemy hits on the party always sting: a 1-damage hit becomes 2 (25% chance of 3).
	# Damage-over-time ticks keep their own numbers.
	if target.is_player and attacker != null and not attacker.is_player and hit_kind not in ["DOT", "TRANSFER"] \
			and final_damage < MIN_ENEMY_HIT_DAMAGE:
		final_damage = MIN_ENEMY_HIT_DAMAGE + (1 if randf() < MIN_ENEMY_HIT_BONUS_CHANCE else 0)

	var before: int = target.current_hp
	var physical: bool = not is_magic and hit_kind not in ["DOT", "TRANSFER"]
	if not secondary:
		final_damage = signatures.mitigate(target, attacker, final_damage, physical)
	target.current_hp = max(0, target.current_hp - final_damage)
	_sync_hp_to_ref(target)
	_emit_hit_feedback(target, final_damage, source, is_magic, hit_kind)

	var attacker_name: String = attacker.name if attacker != null else ""
	if target.is_player:
		var msg: String = "⚡ %s took %d damage!" % [target.name, final_damage]
		GameLogger.combat(msg)
		_toast(msg, true)
	else:
		var msg: String = "💥 %s took %d damage!" % [target.name, final_damage]
		if not attacker_name.is_empty():
			msg = "💥 %s %s %s for %d damage!" % [attacker_name, AbilityInfo.hit_verb(hit_kind), target.name, final_damage]
		GameLogger.combat(msg)
		_toast(msg, false)

	if target.current_hp <= 0:
		_on_combatant_defeated(target)
	signatures.after_hit(target, attacker, before, physical and not secondary)


func _heal_combatant(t: Combatant, amount: int, source_name: String) -> void:
	var was_dead: bool = t.current_hp <= 0
	t.current_hp = mini(t.max_hp, t.current_hp + amount)
	_sync_hp_to_ref(t)
	if t.is_player:
		SignalBus.character_health_changed.emit(t.slot_index, t.current_hp)
	else:
		SignalBus.enemy_health_changed.emit(t.id, t.current_hp, t.max_hp)
	var verb: String = "revived" if was_dead else "healed"
	GameLogger.combat("%s %s %d HP from %s (HP %d/%d)" % [t.name, verb, amount, source_name, t.current_hp, t.max_hp])
	_toast("%s %s %d HP!" % [t.name, verb, amount], false)


func _on_combatant_defeated(target: Combatant) -> void:
	signatures.defeated(target)
	target.active_effects.clear()
	turn_queue.erase(target)
	if target.is_player:
		guarding_characters.erase(target.slot_index)
		var death_msg: String = "💀 %s HAS FALLEN IN BATTLE!" % target.name.to_upper()
		GameLogger.combat(death_msg)
		_toast(death_msg, true)
		_advance_party_back_row_if_needed(false)
		_fallen_slots[target.slot_index] = true
		if _fallen_slots.size() >= AutoBattle.FALLEN_TO_STOP:
			GameState.stop_auto_battle()
		return

	if target.is_charging:
		target.is_charging = false
		target.charged_ability = null
		target.charge_label = ""
		SignalBus.enemy_charging_changed.emit(target.id, false, "")

	var death_msg: String = "☠️ %s HAS BEEN DEFEATED!" % target.name.to_upper()
	GameLogger.combat(death_msg)
	_toast(death_msg, false)
	_advance_enemy_back_row_if_needed()
	GameState.enemies_killed += 1
	var e_type: String = ""
	if is_instance_valid(target.ref):
		if "enemy_type" in target.ref and not str(target.ref.get("enemy_type")).is_empty():
			e_type = str(target.ref.get("enemy_type"))
		elif "enemy_id" in target.ref:
			e_type = str(target.ref.get("enemy_id"))
	if is_instance_valid(AudioManager):
		AudioManager.play_enemy_death_sound(e_type)


# ==============================================================================
# VISUAL / AUDIO FEEDBACK
# ==============================================================================
## Weapon animation at the START of a player attack (the hit lands after player_attack_windup).
## True when the party member's ranged ammo is alchemy flasks (thrown by hand, no bow).
func _throws_flasks(attacker: Combatant) -> bool:
	if not is_instance_valid(attacker.ref) or not attacker.ref.has_method("get_equipped_item"):
		return false
	for hand: String in ["RIGHT_HAND", "LEFT_HAND"]:
		var item: ItemData = attacker.ref.call("get_equipped_item", hand) as ItemData
		if is_instance_valid(item) and "FLASK" in (item.item_name + item.item_id).to_upper():
			return true
	return false


## Throwing knives / stars / big potions go to ThrowAnimator; anything else (flasks) to WeaponAnimator.
func _emit_throw_anim(anim_name: String) -> void:
	if ThrowAnimator.has_clip(anim_name):
		SignalBus.throw_requested.emit(anim_name)
	else:
		SignalBus.weapon_swing_requested.emit(anim_name)


## True when the party member holds anything in either hand.
func _has_weapon_equipped(attacker: Combatant) -> bool:
	if not is_instance_valid(attacker.ref) or not attacker.ref.has_method("get_equipped_item"):
		return true # can't tell - keep whatever attack type they had
	for hand: String in ["RIGHT_HAND", "LEFT_HAND"]:
		if is_instance_valid(attacker.ref.call("get_equipped_item", hand)):
			return true
	return false


func _default_skill_anim(ability: Resource, category: String) -> String:
	if category == "HEAL":
		return "PURR_HEAL"
	if "element" in ability:
		match int(ability.get("element")):
			ItemData.EffectElement.BASH:
				return "KINETIC_SLAM"
			ItemData.EffectElement.RANGED:
				return "TARGET_LOCK"
			ItemData.EffectElement.LIFE:
				return "PURR_HEAL"
	return "OVERDRIVE"


## Swing / throw for the 2nd+ hit of a multi-hit skill (same clip the first hit used).
func _emit_extra_hit_swing(caster: Combatant, anim_name: String, ability_name: String) -> void:
	if ThrowAnimator.has_clip(anim_name):
		SignalBus.throw_requested.emit(anim_name)
	elif anim_name == "potion_throw" or ability_name == "Alchemy Bomb":
		SignalBus.weapon_swing_requested.emit("potion_throw")
	else:
		_emit_skill_weapon_swing(caster, anim_name)


func _emit_skill_weapon_swing(caster: Combatant, anim_name: String) -> void:
	match anim_name.strip_edges().to_upper():
		"ACID_SPIT":
			return # breath/spit racial skill — shader burst only, no weapon swing
		"SEISMIC_PALM":
			SignalBus.weapon_swing_requested.emit("unarmed_swing")
		"TARGET_LOCK":
			SignalBus.weapon_swing_requested.emit("bow_shot")
		"FERAL_POUNCE":
			SignalBus.weapon_swing_requested.emit("claw_swing")
		_:
			_emit_weapon_swing(caster, caster.attack_type)


func _emit_weapon_swing(attacker: Combatant, attack_type: String) -> void:
	# Unarmed (or nothing in hand) always shows the fist, whatever they used to fight with.
	if attack_type == "UNARMED" or (attacker.is_player and not _has_weapon_equipped(attacker)):
		SignalBus.weapon_swing_requested.emit("unarmed_swing")
		return
	var weapon: Resource = _get_weapon_resource(attacker, attack_type)
	if weapon is ItemData:
		var custom_anim: String = (weapon as ItemData).get_swing_anim()
		if not custom_anim.is_empty():
			SignalBus.weapon_swing_requested.emit(custom_anim)
			return
	elif is_instance_valid(weapon) and "swing_anim" in weapon:
		var custom: String = str(weapon.get("swing_anim")).strip_edges()
		if not custom.is_empty():
			SignalBus.weapon_swing_requested.emit(custom)
			return
	if weapon is ItemData and (weapon as ItemData).is_knife():
		SignalBus.weapon_swing_requested.emit("knife_swing")
		return
	match attack_type:
		"BASH", "MAGIC":
			SignalBus.weapon_swing_requested.emit("staff_bash")
		"RANGED":
			SignalBus.weapon_swing_requested.emit("bow_shot")
		"POTION", "BOMB", "ALCHEMY_BOMB", "POTION_THROW":
			SignalBus.weapon_swing_requested.emit("potion_throw")
		"BLADE", _:
			SignalBus.weapon_swing_requested.emit("sword_swing")


func _emit_offhand_weapon_swing(attacker: Combatant) -> void:
	var custom: String = attacker.offhand_swing_anim.strip_edges()
	if not custom.is_empty():
		SignalBus.weapon_swing_requested.emit(custom)
		return
	match attacker.offhand_attack_type:
		"BASH", "MAGIC":
			SignalBus.weapon_swing_requested.emit("staff_bash")
		"RANGED":
			SignalBus.weapon_swing_requested.emit("bow_shot")
		_:
			# Off-hand blades are usually knives / daggers / short swords.
			var offhand: Resource = _get_offhand_weapon_resource(attacker)
			var is_long_blade: bool = offhand is ItemData and not (offhand as ItemData).is_knife() \
				and (offhand as ItemData).item_name.to_lower().contains("sword")
			SignalBus.weapon_swing_requested.emit("sword_swing" if is_long_blade else "knife_swing")


## Impact feedback at the moment damage lands.
func _emit_hit_feedback(target: Combatant, damage: int, source: Resource, is_magic: bool, hit_kind: String) -> void:
	if target.is_player:
		SignalBus.character_health_changed.emit(target.slot_index, target.current_hp)
		if damage > 0 and is_instance_valid(GameState) and GameState.has_method(&"flash_character_portrait"):
			GameState.flash_character_portrait(target.slot_index)
		SignalBus.chevron_flash_requested.emit(true)
		if hit_kind == "DOT":
			return
		if is_magic:
			SignalBus.camera_shake_requested.emit(0.65)
		else:
			SignalBus.screen_slice_requested.emit()
			SignalBus.camera_shake_requested.emit(0.85)
		return

	SignalBus.enemy_damaged_visual.emit(target.id, damage)
	SignalBus.enemy_health_changed.emit(target.id, target.current_hp, target.max_hp)
	SignalBus.chevron_flash_requested.emit(false)
	if hit_kind != "DOT" and damage > 0 and target.current_hp > 0 and _has_full_voice(target):
		_play_enemy_type_sound(target, "damage")
	if hit_kind == "DOT" or is_magic:
		return

	if is_instance_valid(AudioManager):
		AudioManager.play_attack_sound(hit_kind)
	match hit_kind:
		"BASH", "MAGIC":
			SignalBus.camera_shake_requested.emit(0.50)
		"RANGED":
			SignalBus.camera_shake_requested.emit(0.40)
		"BLADE":
			SignalBus.camera_shake_requested.emit(0.55)
		_:
			SignalBus.camera_shake_requested.emit(0.40)
	if hit_kind == "BLADE" or _is_water_battle:
		SignalBus.screen_slice_requested.emit()

	var vfx_frames: SpriteFrames = null
	if is_instance_valid(source) and "attack_vfx" in source:
		vfx_frames = source.get("attack_vfx") as SpriteFrames
	if is_instance_valid(vfx_frames):
		SignalBus.target_vfx_requested.emit(target.id, vfx_frames, 0.5)


func _detect_water_battle() -> bool:
	for c: Combatant in combatants:
		if c.is_player or not is_instance_valid(c.ref) or not "enemy_id" in c.ref:
			continue
		var e_id: String = str(c.ref.get("enemy_id"))
		if e_id == "en_lake_tentacle" or e_id == "en_lake_monster":
			return true
	return false


func _toast(message: String, is_error: bool) -> void:
	if is_instance_valid(SignalBus) and SignalBus.has_signal(&"show_toast"):
		SignalBus.show_toast.emit(message, is_error)


# ==============================================================================
# BATTLE END
# ==============================================================================
## Returns true (and starts the end-of-battle sequence) if one side is wiped out.
func _check_battle_state() -> bool:
	if not is_combat_active or is_transitioning_out:
		return true

	var any_enemies_alive: bool = false
	var any_party_alive: bool = false
	for c: Combatant in combatants:
		if c.current_hp > 0:
			if c.is_player:
				any_party_alive = true
			else:
				any_enemies_alive = true

	if not any_enemies_alive:
		_finish_battle(true)
		return true
	if not any_party_alive:
		_toast("The party has been defeated...", true)
		_party_wiped = true
		_finish_battle(false)
		return true
	return false


## The ONLY place combat_ended is emitted. Victory waits victory_linger for death animations.
func _finish_battle(victory: bool) -> void:
	if not is_combat_active or is_transitioning_out:
		return

	GameLogger.combat("BATTLE ENDED! Victory = %s" % str(victory))
	is_transitioning_out = true # Stops meters, queue and any in-flight action
	is_paused_for_input = true
	turn_queue.clear()
	var serial: int = _battle_serial

	var victory_data: Dictionary = {}
	if victory:
		victory_data = _collect_victory_rewards()
		await _wait_for_enemy_deaths(serial)
		if serial != _battle_serial:
			return
		await _wait(maxf(0.35, minf(victory_linger, 0.6)))
		if serial != _battle_serial:
			return

	var gs: Node = get_tree().root.get_node_or_null("GameState")
	var wiped: bool = _party_wiped
	_party_wiped = false
	if not victory:
		GameState.take_boss_rewards() # lost / fled: the boss keeps its loot until beaten
	_persist_party_status_ailments()
	if not wiped and is_instance_valid(gs) and "current_party" in gs and is_instance_valid(gs.current_party) and gs.current_party.has_method("ensure_living_front_row"):
		gs.current_party.call("ensure_living_front_row")
	_reset_battle_state()
	SignalBus.combat_ended.emit(victory)

	if wiped:
		# Never save a dead party - the Game Over screen offers the last good save.
		SignalBus.party_defeated.emit()
		return
	if is_instance_valid(gs) and gs.has_method("save_game"):
		gs.save_game()
	if victory:
		SignalBus.popup_requested.emit(&"BATTLE_VICTORY", victory_data)


## Only reached when something OTHER than this manager emits combat_ended (e.g. DebugMenu END BATTLE).
## By the time our own emit fires, is_combat_active is already false.
func _on_combat_ended(_victory: bool) -> void:
	if is_combat_active:
		_battle_serial += 1
		_reset_battle_state()


## Waits for any in-progress enemy death animations (e.g. Mixamo death clips) to finish
## before showing the Victory popup, even when there is only 1 enemy.
func _wait_for_enemy_deaths(serial: int) -> void:
	# Give EnemyVisualManager one frame to receive enemy_health_changed(0) and start _play_death.
	await get_tree().process_frame
	if serial != _battle_serial:
		return
	var evm: Node = get_tree().root.find_child("EnemyVisualManager", true, false)
	if not is_instance_valid(evm) or not evm.has_method("has_active_deaths"):
		await _wait(victory_linger)
		return
	var waited: float = 0.0
	var max_wait: float = 8.5
	while bool(evm.call("has_active_deaths")) and waited < max_wait and serial == _battle_serial:
		await get_tree().process_frame
		waited += get_process_delta_time()


func _collect_victory_rewards() -> Dictionary:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	var total_xp: int = 0
	var total_gold: int = 0
	var living_party_members: int = 0
	var total_party_members: int = 0
	var enemies_killed: int = 0
	var items_dropped: Array[ItemData] = []

	for c: Combatant in combatants:
		if c.is_player:
			total_party_members += 1
			if c.current_hp > 0:
				living_party_members += 1
			continue
		if c.current_hp > 0:
			continue
		enemies_killed += 1
		var single_xp: int = 50
		var single_gold: int = 25
		if is_instance_valid(c.ref):
			if "xp_value" in c.ref and int(c.ref.get("xp_value")) > 0:
				single_xp = int(c.ref.get("xp_value"))
			if "gold_value" in c.ref and int(c.ref.get("gold_value")) > 0:
				single_gold = int(c.ref.get("gold_value"))
			var drops_loot: bool = bool(c.ref.get("drops_loot")) if "drops_loot" in c.ref else true
			if drops_loot:
				var rolled: Array[ItemData] = _resolve_enemy_loot(c.ref)
				items_dropped.append_array(rolled)
				if is_instance_valid(gs) and "inventory" in gs and gs.inventory != null and gs.inventory.has_method("add_item"):
					for dropped_item: ItemData in rolled:
						gs.inventory.add_item(dropped_item)
		total_xp += single_xp
		total_gold += single_gold

	if enemies_killed == 0:
		enemies_killed = 1
		total_xp = 50
		total_gold = 25

	if is_instance_valid(gs) and gs.has_method("add_gold"):
		gs.add_gold(total_gold)

	var had_boss: bool = false
	for c_check: Combatant in combatants:
		if not c_check.is_player and is_instance_valid(c_check.ref) and CombatFormation.is_boss(c_check.ref):
			had_boss = true
			break

	items_dropped.append_array(_grant_boss_rewards(had_boss))

	return {
		"enemies_killed": enemies_killed,
		"total_xp": total_xp,
		"total_gold": total_gold,
		"items_dropped": items_dropped,
		"living_members": max(1, living_party_members),
		"total_members": max(1, total_party_members),
	}


## Spell Books / Skill Crystals a boss registered for this fight (GameState.register_boss_rewards),
## plus a guaranteed low-level accessory ring drop whenever a boss is defeated.
## Adds them to the inventory and returns one entry per item for the victory screen.
func _grant_boss_rewards(had_boss: bool = false) -> Array[ItemData]:
	var granted: Array[ItemData] = []
	var rewards: Dictionary = GameState.take_boss_rewards()
	var plan: Array = [
		[BOSS_SPELL_BOOK_PATH, int(rewards.get("spell_books", 0))],
		[BOSS_SKILL_CRYSTAL_PATH, int(rewards.get("skill_crystals", 0))],
	]
	if rewards.has("equipment"):
		var prize: ItemData = load(str(rewards["equipment"])) as ItemData
		if prize != null and GameState.inventory != null:
			GameState.inventory.add_boss_equipment(prize)
			granted.append(prize)
	for entry: Array in plan:
		var count: int = int(entry[1])
		if count <= 0 or not ResourceLoader.exists(str(entry[0])):
			continue
		var item: ItemData = load(str(entry[0])) as ItemData
		if GameState.inventory != null:
			GameState.inventory.add_item(item, count)
		for i: int in range(count):
			granted.append(item)
		GameLogger.combat("Boss reward: %d x %s" % [count, item.item_name])

	if had_boss or not granted.is_empty():
		var ring: ItemData = PartyGearLoot.roll_low_level_ring()
		if is_instance_valid(ring):
			if GameState.inventory != null:
				GameState.inventory.add_item(ring, 1)
			granted.append(ring)
			GameLogger.combat("Boss ring drop: %s" % ring.item_name)

	if had_boss:
		var trophy: ItemData = _roll_boss_trophy_weapon()
		if trophy != null:
			if GameState.inventory != null:
				GameState.inventory.add_item(trophy, 1)
			granted.append(trophy)
			GameLogger.combat("Boss trophy weapon: %s" % trophy.item_name)
	return granted


## The Bloody Ax, unless someone in the party already carries one (pack or equipped).
func _roll_boss_trophy_weapon() -> ItemData:
	if not ResourceLoader.exists(BOSS_TROPHY_WEAPON_PATH):
		return null
	var trophy: ItemData = load(BOSS_TROPHY_WEAPON_PATH) as ItemData
	if trophy == null or _party_owns_item(trophy.item_id):
		return null
	return trophy.duplicate(true) as ItemData


func _party_owns_item(item_id: String) -> bool:
	if GameState.inventory != null:
		for it: ItemData in GameState.inventory.get_items():
			if is_instance_valid(it) and it.item_id == item_id:
				return true
	if GameState.current_party != null:
		for member: Variant in GameState.current_party.slots:
			var cat: CatCharacter = member as CatCharacter
			if cat == null:
				continue
			for equipped: Variant in cat.equipment.values():
				var eq: ItemData = equipped as ItemData
				if eq != null and eq.item_id == item_id:
					return true
	return false


func _resolve_enemy_loot(enemy_ref: Resource) -> Array[ItemData]:
	if not is_instance_valid(enemy_ref):
		return _generate_fallback_loot()
	if "loot_table" in enemy_ref and is_instance_valid(enemy_ref.get("loot_table")):
		var table: LootTable = enemy_ref.get("loot_table") as LootTable
		return table.roll_table()
	return _generate_fallback_loot()


## Which gem drops when an enemy without its own loot table drops one. Higher = more common.
## Every gem crafts a different torch colour, so all of them need to be findable.
const GEM_DROP_WEIGHTS: Dictionary[String, int] = {
	"GemDataQuartz": 24,
	"GemManaBattery": 16,
	"GemCorruptEmerald": 16,
	"GemGlowOpal": 14,
	"GemNeonRuby": 14,
	"GemFluxSapphire": 10,
	"GemAetherChip": 8,
	"GemCyberSoul": 6,
	"GemQuantumTopaz": 5,
	"GemSynthDiamond": 3,
}


static func pick_gem_path() -> String:
	var total: int = 0
	for weight: int in GEM_DROP_WEIGHTS.values():
		total += weight
	var roll: int = randi_range(1, total)
	for gem: String in GEM_DROP_WEIGHTS:
		roll -= GEM_DROP_WEIGHTS[gem]
		if roll <= 0:
			return "res://Data/Items/Loot/%s.tres" % gem
	return "res://Data/Items/Loot/GemDataQuartz.tres"


## Half the drops are a gem, half a consumable.
func _generate_fallback_loot() -> Array[ItemData]:
	var drops: Array[ItemData] = []
	var item_paths: Array[String] = [
		"res://Data/Items/Consumables/PotHealthVial.tres",
		"res://Data/Items/Consumables/PotCyberRation.tres",
		"res://Data/Items/Consumables/PotManaStim.tres",
	]
	if randf() < 0.5:
		item_paths = [pick_gem_path()]
	var pool: Array[ItemData] = []
	for p: String in item_paths:
		if ResourceLoader.exists(p):
			var item: ItemData = load(p) as ItemData
			if is_instance_valid(item):
				pool.append(item)
	if not pool.is_empty():
		drops.append(pool.pick_random())
	return drops


# ==============================================================================
# HELPERS
# ==============================================================================
## Picks a living opponent of `attacker` (rules: CombatTargeting.pick_opponent).
func _pick_opponent(attacker: Combatant, target_index: int) -> Combatant:
	return CombatTargeting.pick_opponent(combatants, attacker, target_index)


func _sync_hp_to_ref(c: Combatant) -> void:
	if not is_instance_valid(c.ref):
		return
	if "current_hp" in c.ref:
		c.ref.set("current_hp", c.current_hp)
	elif "current_health" in c.ref:
		c.ref.set("current_health", c.current_hp)


func _sync_mp_to_ref(c: Combatant) -> void:
	if not is_instance_valid(c.ref):
		return
	if "current_energy" in c.ref:
		c.ref.set("current_energy", c.current_mp)
	elif "current_mp" in c.ref:
		c.ref.set("current_mp", c.current_mp)
	elif "current_mana" in c.ref:
		c.ref.set("current_mana", c.current_mp)


## Copies lingering ailments (Poison, HP Burn, Silence) from living party combatants onto CatCharacter.persistent_statuses.
func _persist_party_status_ailments() -> void:
	for c: Combatant in combatants:
		if not c.is_player or not is_instance_valid(c.ref):
			continue
		var cat: CatCharacter = c.ref as CatCharacter
		if not is_instance_valid(cat):
			continue
		cat.clear_persistent_statuses()
		if c.current_hp <= 0:
			continue
		for eff: ActiveEffect in c.active_effects:
			if not is_instance_valid(eff) or eff.duration == 0:
				continue
			var base_id: String = eff.id.split("@")[0]
			if base_id.begins_with("eff_poison") or base_id.begins_with("eff_hp_burn") or base_id.begins_with("eff_silence"):
				cat.add_persistent_status(base_id)


func _reset_combatant_meter(combatant: Combatant) -> void:
	if combatant != null:
		combatant.meter = 0.0
		SignalBus.turn_meter_updated.emit(combatant.id, 0.0)


func _find_combatant_by_id(id: String) -> Combatant:
	return CombatTargeting.find_by_id(combatants, id)


func _find_combatant_by_slot(slot_idx: int, is_player_target: bool) -> Combatant:
	return CombatTargeting.find_by_slot(combatants, slot_idx, is_player_target)


func _get_average_enemy_speed() -> int:
	return CombatMath.average_speed(combatants, false)


## Resolves any enemy payload variant (Array, WorldEnemy node, EnemyGroupData, or single Resource) into a typed Array[Resource]
func _resolve_enemy_resources(payload: Variant) -> Array[Resource]:
	var result: Array[Resource] = []

	if payload is Array:
		for item in (payload as Array):
			if item is Resource:
				result.append(item as Resource)
			elif is_instance_valid(item) and "enemy_group" in item:
				var group_array: Variant = item.get("enemy_group")
				if group_array is Array:
					for sub_item in (group_array as Array):
						if sub_item is Resource:
							result.append(sub_item as Resource)

	elif is_instance_valid(payload):
		if "enemy_group" in payload:
			var group_val: Variant = payload.get("enemy_group")
			if group_val is Array and not (group_val as Array).is_empty():
				for item in (group_val as Array):
					if item is Resource:
						result.append(item as Resource)

		if result.is_empty() and "members" in payload:
			var members_val: Variant = payload.get("members")
			if members_val is Array and not (members_val as Array).is_empty():
				for item in (members_val as Array):
					if item is Resource:
						result.append(item as Resource)

		if result.is_empty() and payload is Resource:
			var target_res: Resource = payload as Resource
			var best_node: Node3D = _find_nearest_world_enemy(target_res)

			if is_instance_valid(best_node) and ("enemy_group" in best_node):
				var grp: Variant = best_node.get("enemy_group")
				if grp is Array and not (grp as Array).is_empty():
					for item in (grp as Array):
						if item is Resource:
							result.append(item as Resource)

			if result.is_empty():
				var count: int = 1
				if is_instance_valid(best_node) and "pack_size" in best_node:
					count = max(1, int(best_node.get("pack_size")))
				elif "pack_size" in payload:
					count = max(1, int(payload.get("pack_size")))
				for i in range(count):
					result.append(target_res.duplicate(true) if count > 1 else target_res)

	return result


func _find_nearest_world_enemy(target_res: Resource) -> Node3D:
	var overworld_enemies: Array[Node] = get_tree().get_nodes_in_group(&"world_enemies")
	if overworld_enemies.is_empty():
		overworld_enemies = get_tree().root.find_children("*", "WorldEnemy", true, false)

	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var player_pos: Vector3 = player.global_position if is_instance_valid(player) else Vector3.ZERO
	var player_cell: Vector2i = player.current_grid_pos if is_instance_valid(player) and ("current_grid_pos" in player) else Vector2i(-9999, -9999)

	var best_node: Node3D = null
	var min_dist: float = INF

	for node in overworld_enemies:
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var enemy_node: Node3D = node as Node3D
		if not enemy_node.visible and not ("_is_in_active_combat" in enemy_node and bool(enemy_node.get("_is_in_active_combat"))):
			continue

		var grp: Variant = enemy_node.get("enemy_group") if "enemy_group" in enemy_node else null
		var n_data: Variant = enemy_node.get("data") if "data" in enemy_node else null
		var n_edata: Variant = enemy_node.get("enemy_data") if "enemy_data" in enemy_node else null

		var matches: bool = n_data == target_res or n_edata == target_res
		if not matches and grp is Array:
			matches = (grp as Array).has(target_res)
		if not matches:
			continue

		var dist: float = enemy_node.global_position.distance_to(player_pos)
		if enemy_node.has_method("get_grid_pos") and player_cell != Vector2i(-9999, -9999):
			var n_cell: Vector2i = enemy_node.get_grid_pos()
			dist = float(absi(n_cell.x - player_cell.x) + absi(n_cell.y - player_cell.y))

		if dist < min_dist:
			min_dist = dist
			best_node = enemy_node

	return best_node


func _resolve_hand_reach(cat: Resource, hand_slot: String, attack_type: String) -> String:
	if attack_type == "RANGED" or attack_type == "MAGIC":
		return "L"
	if is_instance_valid(cat) and cat.has_method("get_equipped_item"):
		var item: ItemData = cat.call("get_equipped_item", hand_slot) as ItemData
		if not is_instance_valid(item) and hand_slot == "RIGHT_HAND":
			item = cat.call("get_equipped_item", "BOTH_HANDS") as ItemData
		if is_instance_valid(item) and not item.reach.is_empty():
			return item.reach.to_upper()
	return "S"


## Ensures at least 1 living party member is in the Front Row during battle.
## When every front-row party member has fallen, the first living back-row member steps up.
func _advance_party_back_row_if_needed(silent: bool = false) -> void:
	var promoted: Combatant = CombatTargeting.advance_party_back_row_if_needed(combatants)
	if promoted == null:
		return
	GameLogger.combat("Front line fallen! %s stepped up to the Front Row!" % promoted.name)
	if not silent:
		_toast("⇄ %s moves up to the Front Row!" % promoted.name, false)


## If every front-row enemy has been defeated, back-row enemies advance to the front row.
func _advance_enemy_back_row_if_needed() -> void:
	var has_front: bool = false
	var back_enemies: Array[Combatant] = []
	for c: Combatant in combatants:
		if c.is_player or c.current_hp <= 0:
			continue
		if c.is_front_row:
			has_front = true
			break
		back_enemies.append(c)
	if not has_front and not back_enemies.is_empty():
		for b: Combatant in back_enemies:
			b.is_front_row = true
		SignalBus.enemy_back_row_advanced.emit()
		GameLogger.combat("Enemy front line collapsed! Back-row enemies advanced to the front!")
		_toast("Enemy back row advanced to the front!", false)
