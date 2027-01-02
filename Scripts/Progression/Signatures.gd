extends RefCounted
## Class signatures are automatic and unranked. Derive them on demand for old saves too.
const ICONS: Dictionary = {
	"Spartan": "res://ui/icons/skills/super_strike.png",
	"Shade": "res://ui/icons/skills/shadow_step.png",
	"Soulwright": "res://ui/icons/skills/purr_renewal.png",
	"Archanist": "res://ui/icons/spells/arcane_cataclysm.png",
	"Warden": "res://ui/icons/skills/snipers_eye.png",
	"Echo": "res://ui/icons/spells/adrenaline_surge.png",
	"Maester": "res://ui/icons/skills/alchemy.png",
	"Psynic": "res://ui/icons/spells/psychic_wave.png",
	"Amazon": "res://ui/icons/skills/whirlwind.png",
	"Wizard": "res://ui/icons/skills/enchant_gear.png",
	"Crusader": "res://ui/icons/skills/shield_bash.png",
	"Ronin": "res://ui/icons/skills/wild_pounce.png",
	"Voidhand": "res://ui/icons/skills/iron_fist.png",
	"Ghostblade": "res://ui/icons/spells/smoke_screen.png",
}

## Each row is level, name, energy (-1 passive), target, description.
const KITS: Dictionary = {
	"Spartan": [
		[1, "Hold the Line", -1, SkillData.TargetType.SELF, "Each consecutive basic hit on the same foe adds 10% damage to the next, up to 30%. Reset on miss or switch."],
		[4, "Shield Drive", 3, SkillData.TargetType.SINGLE_ENEMY, "Strike for 90% and reduce the target's next physical hit by 25%. Requires the front row."],
		[8, "Iron Reserve", -1, SkillData.TargetType.SELF, "Once per battle, crossing below 40% HP grants a barrier worth 20% of maximum HP for two turns."],
		[12, "Unbroken", 6, SkillData.TargetType.SINGLE_ENEMY, "At full momentum, spend it for three 65% hits on one foe. Roll accuracy separately. No extra strikes."],
	],
	"Shade": [
		[1, "Soft Paws", -1, SkillData.TargetType.SELF, "Once per lock, retry a failed lockpick check before the failure penalty. The second result stands."],
		[4, "Slip Away", 3, SkillData.TargetType.SELF, "Gain 25 percentage points of evasion against the next physical attack before your next turn."],
		[8, "Blindside", -1, SkillData.TargetType.SELF, "After dodging, your next basic hit within two turns deals 45% extra damage. Store one charge."],
		[12, "Borrowed Time", 5, SkillData.TargetType.SINGLE_ENEMY, "Strike for 110% and steal 20% of a full turn meter, limited to the target's current fill. Bosses lose 5% at most."],
	],
	"Soulwright": [
		[1, "Triage", -1, SkillData.TargetType.SELF, "Healing spells restore 20% more HP to allies below 35% HP. Check before each cast."],
		[4, "Life Thread", 4, SkillData.TargetType.SINGLE_ALLY, "Choose a living ally. Restore 8% of their maximum HP at the end of each of their next three turns."],
		[8, "Absolution", 5, SkillData.TargetType.SINGLE_ALLY, "Remove one dispellable harmful effect from an ally. If removed, also heal 12% of their maximum HP."],
		[12, "Nine Lives", 10, SkillData.TargetType.SINGLE_ALLY, "Once per battle, revive one fallen ally at 35% HP and zero turn meter. Restore no energy."],
	],
	"Archanist": [
		[1, "Kindle", -1, SkillData.TargetType.SELF, "Casting a damaging spell primes the same element for your next spell, adding 15% damage. No stacking."],
		[4, "Arc Flash", 3, SkillData.TargetType.SELF, "Prime your next single-target damage spell to splash 35% of its damage to one other random foe."],
		[8, "Overcharge", -1, SkillData.TargetType.SELF, "When above 75% energy before casting, damaging spells gain 10% power and cost 1 extra EN."],
		[12, "Starfall", 8, SkillData.TargetType.SELF, "Once per battle, prime the next damaging spell for 60% extra damage. Cannot combine with Arc Flash."],
	],
	"Warden": [
		[1, "Trail Sign", -1, SkillData.TargetType.SELF, "Reveal the fastest enemy's current HP and defenses at battle start. Gain 10 percentage points of accuracy against it."],
		[4, "Pinning Shot", 4, SkillData.TargetType.SINGLE_ENEMY, "Fire for 105% damage and cut the target's meter gain by 20% for two turns. Bosses take half the slow."],
		[8, "Spotter", 3, SkillData.TargetType.SINGLE_ENEMY, "Mark one foe for two turns. Allies gain 10 percentage points of ranged hit chance against it."],
		[12, "Through Shot", 6, SkillData.TargetType.SINGLE_ENEMY, "Fire for 130% damage and hit a second random enemy for 60%. Spend one round of ammunition."],
	],
	"Echo": [
		[1, "Downbeat", -1, SkillData.TargetType.SELF, "At battle start, give the other living ally with the lowest SPD 15% of a full turn meter. Break ties by slot."],
		[4, "Counterpoint", 4, SkillData.TargetType.SINGLE_ALLY, "For two turns, one other ally deals 15% more damage if their target was last hit by a different ally."],
		[8, "Refrain", 5, SkillData.TargetType.SELF, "Repeat 30% of the last single-target heal received by a living ally this battle on that ally. Cannot copy itself."],
		[12, "Crescendo", 8, SkillData.TargetType.SELF, "Once per battle, give all other living allies 20% of a full turn meter. No overflow or immediate extra action."],
	],
	"Maester": [
		[1, "Careful Measure", -1, SkillData.TargetType.SELF, "The first potion you use in battle restores 25% more HP or energy. Consume it normally."],
		[4, "Catalyst", 3, SkillData.TargetType.SINGLE_ENEMY, "Prime one enemy for two turns. The next elemental spell hit against it deals 25% extra damage, then clears the mark."],
		[8, "Stable Mixture", -1, SkillData.TargetType.SELF, "Once per battle, using a crafted throwable refunds 3 EN after consumption. Never duplicates an item."],
		[12, "Chain Reaction", 6, SkillData.TargetType.SINGLE_ENEMY, "Consume Catalyst to deal 150% physical damage to its target and 50% to each of up to two others. Requires the mark."],
	],
	"Psynic": [
		[1, "Read Intent", -1, SkillData.TargetType.SELF, "At battle start, identify the foe with the fullest meter. Your first spell against it costs 2 EN less, minimum 1."],
		[4, "Mind Fog", 3, SkillData.TargetType.SINGLE_ENEMY, "Reduce one foe's physical hit chance by 15 percentage points for two turns. Bosses lose 5 points."],
		[8, "Feedback", -1, SkillData.TargetType.SELF, "Once per enemy turn, a hostile spell against you costs its caster 10% of a full turn meter after its action, taken from its next fill."],
		[12, "Stillness", 7, SkillData.TargetType.SINGLE_ENEMY, "Once per battle, freeze one foe's meter until your next turn. Against a boss, remove 15% of a full meter instead."],
	],
	"Amazon": [
		[1, "Long Reach", -1, SkillData.TargetType.SELF, "Blade basics from the back row ignore the outgoing row penalty. All other range checks still apply."],
		[4, "Sweeping Arc", 4, SkillData.TargetType.SINGLE_ENEMY, "Strike a primary foe for 90% and one other random foe for 65%. Unused damage is lost."],
		[8, "Rear Guard", -1, SkillData.TargetType.SELF, "Once per battle, answer a physical hit on a back-row ally with a 75% strike against the attacker."],
		[12, "Phalanx", 7, SkillData.TargetType.SINGLE_ENEMY, "Strike up to three different foes for 80% each. Reduce the next hit on each front-row ally by 15% for one turn."],
	],
	"Wizard": [
		[1, "Cross Study", -1, SkillData.TargetType.SELF, "Switching between Soulwright and Archanist spells reduces the new cast's cost by 1 EN, minimum 1."],
		[4, "Margin Notes", 3, SkillData.TargetType.SELF, "The next healing spell also removes one dispellable debuff from its primary target. Single-target spells only."],
		[8, "Mirror Script", -1, SkillData.TargetType.SELF, "After casting a direct heal, the next damaging spell within two turns gains 15% damage. Does not stack."],
		[12, "Twin Folio", 7, SkillData.TargetType.SELF, "Once per battle, the next damaging spell heals the lowest-HP ally for 25% of total damage, capped at 25% of their max HP."],
	],
	"Crusader": [
		[1, "Oathguard", -1, SkillData.TargetType.SELF, "While in front, reduce the first hit against the ally directly behind you by 25% each battle."],
		[4, "Intercede", 4, SkillData.TargetType.SINGLE_ALLY, "Take half of one ally's incoming damage for two turns. Use damage after mitigation. No further transfers."],
		[8, "Mercy Plate", -1, SkillData.TargetType.SELF, "Healing an ally with a spell gives them a two-turn barrier equal to 25% of actual HP restored."],
		[12, "Sanctuary", 9, SkillData.TargetType.SELF, "Once per battle, reduce party damage taken by 30% until your next turn. Suspend Intercede while active."],
	],
	"Ronin": [
		[1, "Iaijutsu", -1, SkillData.TargetType.SELF, "Your first blade basic each battle deals 60% extra damage if the target is at full HP. A miss spends the attempt."],
		[4, "Perfect Counter", 4, SkillData.TargetType.SELF, "Halve the next physical hit before your next turn and return a 90% blade strike. Replaces Riposte Stance while active."],
		[8, "Blade Channeling", 5, SkillData.TargetType.SELF, "Choose a known elemental Archanist spell. Your next two blade hits add 20% of each hit in that element. No spell cast."],
		[12, "Last Stand", -1, SkillData.TargetType.SELF, "Below 30% HP, gain 20 percentage points of blade critical chance. Recheck before each attack. Excludes counters."],
	],
	"Voidhand": [
		[1, "Open Palm", -1, SkillData.TargetType.SELF, "Every third successful unarmed basic hit restores 2 EN, up to three times per battle. Misses do not advance the count."],
		[4, "Still Water", 2, SkillData.TargetType.SELF, "Reduce the next hit taken by 40% before your next turn. If struck, restore 3 EN. No counterattack."],
		[8, "Pressure Point", 4, SkillData.TargetType.SINGLE_ENEMY, "Strike for 115% and reduce the target's physical defense by 15% for two turns. Bosses lose 5%."],
		[12, "Empty Sky", 6, SkillData.TargetType.SINGLE_ENEMY, "Land four unarmed strikes at 45% each on one enemy. Roll accuracy separately. Cannot trigger Open Palm or extra hits."],
	],
	"Ghostblade": [
		[1, "Venom Edge", -1, SkillData.TargetType.SELF, "The first basic hit per battle poisons for 15% of that hit per turn for three turns. Respect poison immunity."],
		[4, "Vanish", 4, SkillData.TargetType.SELF, "Avoid direct enemy targeting until your next action. Area damage still hits and ends the effect. Once per battle."],
		[8, "Open Wound", 4, SkillData.TargetType.SINGLE_ENEMY, "Deal 115% damage. Against a poisoned foe, extend poison by one turn, once per poison application."],
		[12, "Quiet End", 7, SkillData.TargetType.SINGLE_ENEMY, "Deal 190% below 30% target HP or 105% otherwise. A kill refunds 3 EN once per battle."],
	],
}


static func unlocked(cat: Resource) -> Dictionary:
	var entries: Dictionary = {}
	if cat is CatCharacter and cat.profession is ProfessionData:
		for row: Array in KITS.get(cat.profession.profession_name, []):
			if cat.level >= int(row[0]):
				entries[row[1]] = row
	return entries


## Signatures this character's class gets at a higher level, passives included (lowest level first).
static func upcoming(cat: CatCharacter) -> Array[SkillData]:
	var result: Array[SkillData] = []
	var job: String = AbilityRules.class_name_of(cat)
	for row: Array in KITS.get(job, []):
		if cat.level < int(row[0]):
			result.append(_make_skill(row, job))
	return result


## Level at which `class_title` gets the signature `skill_name` (0 = not one of theirs).
static func unlock_level(class_title: String, skill_name: String) -> int:
	for row: Array in KITS.get(class_title, []):
		if str(row[1]) == skill_name:
			return int(row[0])
	return 0


static func is_signature(ability: Resource) -> bool:
	return ability is SkillData and (ability as SkillData).skill_id.begins_with("sig_")


static func _make_skill(row: Array, job: String) -> SkillData:
	var skill: SkillData = SkillData.new()
	skill.assigned_classes.append(job)
	skill.icon_path = ICONS[job]
	skill.icon = load(skill.icon_path) as Texture2D
	skill.skill_name = row[1]
	skill.skill_id = "sig_" + skill.skill_name.to_snake_case()
	skill.energy_cost = maxi(0, row[2])
	if int(row[2]) < 0:
		skill.skill_type = SkillData.SkillType.PASSIVE
	skill.target_type = row[3]
	skill.description = row[4]
	skill.accuracy = 100
	return skill


static func actions(cat: Resource, include_passive: bool = false) -> Array[Resource]:
	var result: Array[Resource] = []
	for row: Array in unlocked(cat).values():
		if int(row[2]) < 0 and not include_passive:
			continue
		var skill: SkillData = _make_skill(row, AbilityRules.class_name_of(cat as CatCharacter))
		if not include_passive and skill.skill_name == "Blade Channeling":
			for known: Resource in (cat as CatCharacter).known_spells:
				if known is SpellData and known.spellbook == SpellData.SpellbookType.ARCHANIST and known.element != ItemData.ElementalBase.NONE:
					var option: SkillData = skill.duplicate() as SkillData
					option.channel_spell = known
					option.skill_name += " · " + known.spell_name
					result.append(option)
		else:
			result.append(skill)
	return result
