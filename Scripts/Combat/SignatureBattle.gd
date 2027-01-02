extends RefCounted
## One instance per encounter. Combatant state uses IDs, never references to other combatants.
const ATTACH := ["Blade Channeling", "Arc Flash", "Starfall", "Margin Notes", "Twin Folio"]
const ONCE := ["Sanctuary", "Vanish", "Nine Lives", "Crescendo", "Stillness", "Starfall", "Twin Folio"]
var party_used: Dictionary = {}
var last_patient: String = ""
var last_heal: int = 0
var sanctuary: String = ""


func living(players: bool = true) -> Array[Combatant]:
	return CombatTargeting.living(CombatManager.combatants, players)


func energy(c: Combatant, amount: int) -> void:
	c.current_mp = clampi(c.current_mp + amount, 0, c.max_mp)
	CombatManager._sync_mp_to_ref(c)
	SignalBus.character_mana_changed.emit(c.slot_index, c.current_mp, c.max_mp)


func meter(c: Combatant, delta: float) -> void:
	c.meter = clampf(c.meter + delta, 0.0, CombatManager.MAX_TURN_METER)
	if c.meter < CombatManager.MAX_TURN_METER:
		CombatManager.turn_queue.erase(c)
	elif c != CombatManager.active_combatant and not CombatManager.turn_queue.has(c):
		CombatManager.turn_queue.append(c)
	SignalBus.turn_meter_updated.emit(c.id, c.meter / CombatManager.MAX_TURN_METER)


func open_battle() -> void:
	var enemies: Array[Combatant] = living(false)
	if enemies.is_empty():
		return
	var fast: Combatant = enemies[0]
	var first: Combatant = fast
	for e: Combatant in enemies:
		if e.get_effective_speed() > fast.get_effective_speed():
			fast = e
		if e.meter > first.meter:
			first = e
	for c: Combatant in living():
		if c.kit.has("Downbeat"):
			var slow: Combatant = null
			for ally: Combatant in living():
				if ally != c and (slow == null or ally.get_effective_speed() < slow.get_effective_speed()):
					slow = ally
			if slow != null:
				meter(slow, 15)
		if c.kit.has("Trail Sign"):
			c.sig["trail"] = fast.id
			CombatManager._toast("Trail Sign  %s  HP %d  DEF %d  MRES %d%%" % [fast.name, fast.current_hp, fast.get_effective_defense(), roundi(100 * fast.get_resist(ItemData.EffectElement.MAGIC))], false)
		if c.kit.has("Read Intent"):
			c.sig["intent"] = first.id
			CombatManager._toast("Read Intent  %s is ready first" % first.name, false)


func release(c: Combatant) -> void:
	if sanctuary == c.id:
		sanctuary = ""
	for foe: Combatant in living(false):
		if foe.sig.get("frozen", "") == c.id:
			foe.sig.erase("frozen")
			meter(foe, 0)


func defeated(c: Combatant) -> void:
	release(c)
	c.duration.clear()
	# Reviving a cat must not refresh its battle-limited actions.
	for key: String in c.sig.keys():
		if not key.begins_with("used_") and key not in ["oath", "refund", "rear", "reserve", "venom", "opened", "palm", "mixture", "measure", "trail", "intent"]:
			c.sig.erase(key)
	for ally: Combatant in living():
		if ally.sig.get("cover", "") == c.id:
			ally.sig.erase("cover")


func start_turn(c: Combatant) -> void:
	release(c)
	for key: String in ["slip", "counter", "water"]:
		c.sig.erase(key)
	for key: String in c.duration.keys():
		c.duration[key] -= 1
		if c.duration[key] <= 0:
			c.duration.erase(key)
			c.sig.erase(key)


func end_turn(c: Combatant) -> void:
	if c.current_hp > 0 and c.sig.has("thread"):
		heal(c, c.max_hp * 0.08, "Life Thread")
		c.sig["thread"] -= 1
		if c.sig["thread"] <= 0:
			c.sig.erase("thread")


func timed(c: Combatant, key: String, turns: int, value: Variant = true) -> void:
	c.sig[key] = value
	c.duration[key] = turns


func unavailable(c: Combatant, name: String, t: Combatant) -> String:
	if not c.kit.has(name) or int(c.kit[name][2]) < 0:
		return "Signature unavailable"
	if c.sig.has("used_" + name) or party_used.has(name):
		return "Already used this battle"
	if t == null or (t.current_hp <= 0) != (name == "Nine Lives"):
		return "Choose a valid target"
	if name in ["Intercede", "Counterpoint"] and c == t:
		return "Choose another ally"
	if name == "Blade Channeling" and int(c.sig.get("blade_hits", 0)) > 0:
		return "Blade already charged"
	if name == "Shield Drive" and not c.is_front_row:
		return "Move to the front row first"
	if name == "Unbroken" and (int(c.sig.get("momentum", 0)) < 3 or c.sig.get("victim", "") != t.id):
		return "Build three stacks of momentum first"
	if name == "Chain Reaction" and not t.sig.has("catalyst"):
		return "Apply Catalyst first"
	if name == "Crescendo" and living().size() < 2:
		return "Needs another living ally"
	if name == "Refrain" and (last_patient.is_empty() or not living().has(CombatManager._find_combatant_by_id(last_patient))):
		return "No recent heal to repeat"
	if name in ["Pressure Point", "Still Water", "Empty Sky"] and CombatManager._has_weapon_equipped(c):
		return "Requires empty hands"
	if name in ["Blade Channeling", "Perfect Counter"] and c.attack_type != "BLADE":
		return "Equip a blade first"
	if name in ["Through Shot", "Pinning Shot"] and c.attack_type != "RANGED":
		return "Equip a ranged weapon first"
	return ""


## For the Auto Battler: false when using it on `t` now would be wasted (already active, nothing to heal).
func worth_using(c: Combatant, name: String, t: Combatant) -> bool:
	match name:
		"Life Thread":
			return t.current_hp < t.max_hp and not t.sig.has("thread")
		"Absolution":
			return not t.get_negative_status_names().is_empty()
		"Refrain":
			var patient: Combatant = CombatManager._find_combatant_by_id(last_patient)
			return patient != null and patient.current_hp < patient.max_hp
		"Intercede":
			return not t.sig.has("cover")
		"Counterpoint":
			return not t.sig.has("counterpoint")
		"Spotter":
			return not t.sig.has("spot")
		"Catalyst":
			return not t.sig.has("catalyst")
		"Mind Fog":
			return not t.sig.has("fog") and not t.is_immune_to_status("DEBUFF_BLIND")
	return unavailable(c, name, t).is_empty()


func armed_option(c: Combatant, skill: SkillData) -> bool:
	return c.sig.get("armed", "") == skill.skill_name.get_slice(" · ", 0) and c.sig.get("channel_spell") == skill.channel_spell


## False keeps the ATB turn open for an attachment, cancellation or invalid selection.
func activate(c: Combatant, skill: SkillData, slot: int) -> bool:
	var n: String = skill.skill_name.get_slice(" · ", 0)
	if not c.kit.has(n):
		return false
	if armed_option(c, skill):
		c.sig.erase("armed")
		c.sig.erase("channel_spell")
		CombatManager._toast("Attachment cancelled", false)
		return false
	var row: Array = c.kit[n]
	var cost: int = row[2]
	var t: Combatant = c
	if row[3] != SkillData.TargetType.SELF:
		t = CombatManager._find_combatant_by_slot(slot, row[3] == SkillData.TargetType.SINGLE_ALLY)
	var reason: String = unavailable(c, n, t)
	if not reason.is_empty() or c.current_mp < cost:
		CombatManager._toast(reason if not reason.is_empty() else "Not enough energy", true)
		return false
	if n in ATTACH:
		if n == "Blade Channeling":
			var cat: CatCharacter = c.ref as CatCharacter
			if skill.channel_spell == null or not cat.known_spells.has(skill.channel_spell) or skill.channel_spell.spellbook != SpellData.SpellbookType.ARCHANIST or skill.channel_spell.element == ItemData.ElementalBase.NONE:
				return false
		c.sig["armed"] = n
		c.sig["channel_spell"] = skill.channel_spell
		CombatManager._toast(n + " ready. Choose an attack or spell.", false)
		return false
	if n in ["Through Shot", "Pinning Shot"] and not CombatManager._consume_ranged_ammo(c):
		CombatManager._toast("Out of ammunition", true)
		return false
	energy(c, -cost)
	if n in ONCE:
		c.sig["used_" + n] = true
	if n in ["Crescendo", "Sanctuary"]:
		party_used[n] = true
	CombatManager._toast(c.name + " · " + n, false)
	var boss: bool = not t.is_player and CombatFormation.is_boss(t.ref)
	match n:
		"Shield Drive":
			if strike(c, t, 0.9):
				t.sig["drive"] = true
		"Unbroken", "Empty Sky":
			c.sig.erase("momentum")
			for i: int in range(3 if n == "Unbroken" else 4):
				strike(c, t, 0.65 if n == "Unbroken" else 0.45, i > 0)
		"Intercede": timed(t, "cover", 2, c.id)
		"Sanctuary": sanctuary = c.id
		"Slip Away": c.sig["slip"] = true
		"Borrowed Time":
			if strike(c, t, 1.1) and t.current_hp > 0:
				var stolen: float = minf(t.meter, 5.0 if boss else 20.0)
				meter(t, -stolen)
				c.sig["next_fill"] = stolen
		"Vanish": c.sig["vanish"] = true
		"Open Wound":
			if strike(c, t, 1.15):
				for eff: ActiveEffect in t.active_effects:
					if "poison" in eff.id.to_lower() and not eff.extended:
						eff.duration += 1
						eff.extended = true
						break
		"Quiet End":
			if strike(c, t, 1.9 if t.current_hp * 10 < t.max_hp * 3 else 1.05) and t.current_hp <= 0 and not c.sig.has("refund"):
				energy(c, 3)
				c.sig["refund"] = true
		"Life Thread": t.sig["thread"] = 3
		"Absolution":
			if not t.cleanse_effects("CLEANSE", 1).is_empty():
				heal(t, t.max_hp * 0.12, n)
		"Nine Lives":
			meter(t, -100)
			heal(t, t.max_hp * 0.35, n)
		"Counterpoint": timed(t, "counterpoint", 2)
		"Refrain": heal(CombatManager._find_combatant_by_id(last_patient), last_heal * 0.3, n)
		"Crescendo":
			for ally: Combatant in living():
				if ally != c:
					meter(ally, 20)
		"Pinning Shot":
			if strike(c, t, 1.05) and not t.is_immune_to_status("DEBUFF_SLOW"):
				timed(t, "slow", 2, 0.9 if boss else 0.8)
		"Spotter": timed(t, "spot", 2)
		"Through Shot", "Sweeping Arc", "Phalanx", "Chain Reaction":
			var factors: Array = {
				"Through Shot": [1.3, 0.6], "Sweeping Arc": [0.9, 0.65],
				"Phalanx": [0.8, 0.8, 0.8], "Chain Reaction": [1.5, 0.5, 0.5]
			}[n]
			if n == "Chain Reaction":
				t.sig.erase("catalyst")
			var others: Array[Combatant] = living(false)
			others.erase(t)
			others.shuffle()
			strike(c, t, factors[0])
			for i: int in mini(others.size(), factors.size() - 1):
				strike(c, others[i], factors[i + 1], true)
			if n == "Phalanx":
				for ally: Combatant in living():
					if ally.is_front_row:
						timed(ally, "phalanx", 1)
		"Catalyst": timed(t, "catalyst", 2)
		"Mind Fog":
			if not t.is_immune_to_status("DEBUFF_BLIND"):
				timed(t, "fog", 2, 0.05 if boss else 0.15)
		"Stillness":
			if boss:
				meter(t, -15)
			elif not t.is_immune_to_status("FREEZE", &"SKIP_TURN"):
				t.sig["frozen"] = c.id
				CombatManager.turn_queue.erase(t)
		"Perfect Counter": c.sig["counter"] = true
		"Still Water": c.sig["water"] = true
		"Pressure Point":
			if strike(c, t, 1.15) and not t.is_immune_to_status("DEBUFF_DEFENSE_DOWN"):
				t.add_effect(ActiveEffect.new(n, n, 2, &"STAT_PCT", &"defense", -5 if boss else -15, c.id))
	return true


func heal(t: Combatant, amount: float, source: String) -> void:
	var restored: int = mini(t.max_hp - t.current_hp, maxi(1, roundi(amount)))
	if restored > 0:
		CombatManager._heal_combatant(t, restored, source)
		if source != "Refrain":
			remember(t, restored)


func remember(t: Combatant, amount: int) -> void:
	if t.is_player and amount > 0:
		last_patient = t.id
		last_heal = amount


func hit_chance(c: Combatant, t: Combatant, kind: String) -> float:
	var chance: float = CombatMath.physical_hit_chance(c, t) - float(c.sig.get("fog", 0.0))
	if c.sig.get("trail", "") == t.id:
		chance += 0.1
	if kind == "RANGED" and t.sig.has("spot"):
		chance += 0.1
	if t.sig.erase("slip"):
		chance -= 0.25
	return clampf(chance, CombatMath.PHYSICAL_MIN_HIT, CombatMath.PHYSICAL_MAX_HIT)


func strike(c: Combatant, t: Combatant, factor: float, secondary: bool = false) -> bool:
	if c.current_hp <= 0 or t.current_hp <= 0:
		return false
	if not secondary:
		CombatManager._emit_weapon_swing(c, c.attack_type)
	if randf() > hit_chance(c, t, c.attack_type):
		CombatManager._toast(c.name + " missed", false)
		return false
	var amount: int = CombatManager._calculate_physical_damage(c, t, c.attack_type, factor)
	if not secondary and randf() < CombatMath.physical_crit_chance(c):
		amount = roundi(amount * CombatMath.PHYSICAL_CRIT_MULT)
	CombatManager._apply_damage_to_combatant(t, amount, c, null, false, c.attack_type, secondary)
	return true


func basic_attempt(c: Combatant, t: Combatant, kind: String) -> float:
	var multiplier: float = 1.0
	if kind == "BLADE":
		if c.kit.has("Iaijutsu") and not c.sig.has("opened"):
			c.sig["opened"] = true
			if t.current_hp == t.max_hp:
				multiplier += 0.6
		if c.kit.has("Long Reach") and not c.is_front_row:
			multiplier *= CombatMath.reach_row_multiplier(true, t.is_front_row, c.reach, true) / CombatMath.reach_row_multiplier(false, t.is_front_row, c.reach, true)
		if c.sig.get("armed", "") == "Blade Channeling" and c.current_mp >= int(c.kit["Blade Channeling"][2]):
			energy(c, -int(c.kit["Blade Channeling"][2]))
			c.sig.erase("armed")
			c.sig["blade_hits"] = 2
			c.sig["element"] = c.sig["channel_spell"]
	if c.sig.get("victim", "") != t.id:
		c.sig.erase("momentum")
	return multiplier


func blade_bonus(c: Combatant, t: Combatant, kind: String, damage: int) -> int:
	if kind != "BLADE" or int(c.sig.get("blade_hits", 0)) <= 0:
		return damage
	c.sig["blade_hits"] -= 1
	var extra: float = damage * 0.2 * (1.0 - t.get_resist(ItemData.EffectElement.MAGIC))
	if CombatMath.spell_hits_weakness(t, c.sig["element"]):
		extra *= CombatManager.weakness_multiplier
	return damage + roundi(extra)


func crit_bonus(c: Combatant, kind: String) -> float:
	return 0.2 if c.kit.has("Last Stand") and kind == "BLADE" and c.current_hp < c.max_hp * 0.3 else 0.0


func basic_hit(c: Combatant, t: Combatant, kind: String, damage: int) -> int:
	if c.kit.has("Hold the Line"):
		var stacks: int = int(c.sig.get("momentum", 0))
		damage = roundi(damage * (1.0 + stacks * 0.1))
		c.sig["victim"] = t.id
		c.sig["momentum"] = mini(3, stacks + 1)
	if c.sig.erase("blindside"):
		damage = roundi(damage * 1.45)
	if c.kit.has("Venom Edge") and not c.sig.has("venom"):
		c.sig["venom"] = true
		if not t.is_immune_to_status("POISON"):
			t.add_effect(ActiveEffect.new("sig_poison", "Venom Edge", 3, &"DOT", &"", maxi(1, roundi(damage * 0.15)), c.id))
	if kind == "UNARMED" and c.kit.has("Open Palm") and not CombatManager._has_weapon_equipped(c):
		var hits: int = int(c.sig.get("palm", 0)) + 1
		c.sig["palm"] = hits
		if hits <= 9 and hits % 3 == 0:
			energy(c, 2)
	return blade_bonus(c, t, kind, damage)


func mitigate(t: Combatant, c: Combatant, damage: int, physical: bool) -> int:
	if c != null:
		t.sig.erase("vanish")
		if c.sig.has("counterpoint") and t.sig.has("last") and t.sig["last"] != c.id:
			damage = roundi(damage * 1.15)
		t.sig["last"] = c.id
		if physical and c.sig.erase("drive"):
			damage = roundi(damage * 0.75)
	if not t.is_player:
		return damage
	var scale: float = 1.0
	if c != null and t.sig.erase("water"):
		scale *= 0.6
		energy(t, 3)
	if physical and t.sig.erase("counter"):
		scale *= 0.5
		t.sig["retaliate"] = true
	if c != null and t.sig.erase("phalanx"):
		scale *= 0.85
	var guard: Combatant = CombatManager._party_combatant_at(t.slot_index - 3) if t.slot_index >= 3 else null
	if c != null and guard != null and guard.current_hp > 0 and guard.is_front_row and guard.kit.has("Oathguard") and not guard.sig.has("oath"):
		guard.sig["oath"] = true
		scale *= 0.75
	if not sanctuary.is_empty():
		scale *= 0.7
	damage = maxi(1, roundi(damage * scale))
	if sanctuary.is_empty() and t.sig.has("cover"):
		var protector: Combatant = CombatManager._find_combatant_by_id(t.sig["cover"])
		if protector != null and protector.current_hp > 0:
			var transfer: int = floori(damage * 0.5)
			damage -= transfer
			CombatManager._apply_damage_to_combatant(protector, transfer, c, null, false, "TRANSFER", true)
	return damage


func after_hit(t: Combatant, c: Combatant, before: int, physical: bool) -> void:
	if t.current_hp > 0 and t.kit.has("Iron Reserve") and not t.sig.has("reserve") and before >= t.max_hp * 0.4 and t.current_hp < t.max_hp * 0.4:
		t.sig["reserve"] = true
		t.add_effect(ActiveEffect.new("reserve", "Iron Reserve", 2, &"SHIELD", &"", roundi(t.max_hp * 0.2)))
	if physical and c != null and t.is_player and not c.is_player:
		if t.sig.erase("retaliate") and t.current_hp > 0:
			strike(t, c, 0.9, true)
		if not t.is_front_row:
			for ally: Combatant in living():
				if ally.kit.has("Rear Guard") and not ally.sig.has("rear") and c.current_hp > 0:
					ally.sig["rear"] = true
					strike(ally, c, 0.75, true)


func attachment(c: Combatant, spell: SpellData) -> String:
	var armed: String = c.sig.get("armed", "")
	if armed == "Margin Notes" and spell.effect_type == SpellData.EffectType.HEAL and spell.target_type == SpellData.TargetType.SINGLE_ALLY:
		return armed
	if spell.effect_type == SpellData.EffectType.DAMAGE:
		if armed == "Arc Flash" and spell.target_type == SpellData.TargetType.SINGLE_ENEMY:
			return armed
		if armed in ["Starfall", "Twin Folio"]:
			return armed
	return ""


func spell_cost(c: Combatant, spell: SpellData, targets: Array[Combatant]) -> int:
	var cost: int = spell.energy_cost
	if not c.is_player:
		return cost
	var books: Array[int] = [SpellData.SpellbookType.SOULWRIGHT, SpellData.SpellbookType.ARCHANIST]
	if c.kit.has("Cross Study") and c.sig.get("book", -1) in books and spell.spellbook in books and c.sig["book"] != spell.spellbook:
		cost = maxi(1, cost - 1)
	for t: Combatant in targets:
		if c.sig.get("intent", "") == t.id:
			cost = maxi(1, cost - 2)
	if overcharge(c, spell):
		cost += 1
	var armed: String = attachment(c, spell)
	if not armed.is_empty():
		cost += int(c.kit[armed][2])
	return cost


func overcharge(c: Combatant, spell: SpellData) -> bool:
	return c.kit.has("Overcharge") and spell.effect_type == SpellData.EffectType.DAMAGE and c.current_mp > c.max_mp * 0.75


func begin_spell(c: Combatant, spell: SpellData, targets: Array[Combatant]) -> Dictionary:
	var armed: String = attachment(c, spell)
	if not armed.is_empty():
		c.sig.erase("armed")
		if armed in ONCE:
			c.sig["used_" + armed] = true
	var scale: float = 1.1 if overcharge(c, spell) else 1.0
	if armed == "Starfall":
		scale += 0.6
	if c.kit.has("Kindle"):
		if c.sig.get("kindle", -1) == spell.element:
			scale += 0.15
		c.sig.erase("kindle")
		if spell.effect_type == SpellData.EffectType.DAMAGE and spell.element != ItemData.ElementalBase.NONE:
			c.sig["kindle"] = spell.element
	c.sig["book"] = spell.spellbook
	if spell.effect_type == SpellData.EffectType.DAMAGE and c.sig.erase("mirror"):
		scale += 0.15
	for t: Combatant in targets:
		if c.sig.get("intent", "") == t.id:
			c.sig.erase("intent")
		if not c.is_player and t.kit.has("Feedback"):
			c.sig["next_fill"] = -10.0
	return {"armed": armed, "scale": scale, "total": 0}


func spell_hit(c: Combatant, t: Combatant, cast: Dictionary, dealt: int) -> void:
	cast["total"] += dealt
	if cast["armed"] == "Arc Flash":
		var foes: Array[Combatant] = living(false)
		foes.erase(t)
		if not foes.is_empty():
			CombatManager._apply_damage_to_combatant(foes.pick_random(), roundi(dealt * 0.35), c, null, true, "SPELL", true)


func finish_spell(c: Combatant, cast: Dictionary) -> void:
	if cast.get("armed", "") != "Twin Folio" or int(cast["total"]) <= 0:
		return
	var patient: Combatant = c
	for ally: Combatant in living():
		if ally.current_hp < patient.current_hp:
			patient = ally
	heal(patient, minf(patient.max_hp, cast["total"]) * 0.25, "Twin Folio")


func spell_heal(c: Combatant, t: Combatant, actual: int, cast: Dictionary) -> void:
	if cast["armed"] == "Margin Notes":
		t.cleanse_effects("CLEANSE", 1)
	if actual > 0:
		if c.kit.has("Mercy Plate"):
			t.add_effect(ActiveEffect.new("mercy", "Mercy Plate", 2, &"SHIELD", &"", maxi(1, roundi(actual * 0.25))))
		if c.kit.has("Mirror Script"):
			timed(c, "mirror", 3)
