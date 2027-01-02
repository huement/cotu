# res://Scripts/Progression/FlaskBrewing.gd
class_name FlaskBrewing
extends RefCounted
## The Maester's Brew Flasks skill (sk_flask_brew): attack potions made from Energy alone.
## Every Maester knows it (AbilityRules.INNATE_SKILLS). The brewer's level picks the flask (TIERS);
## the skill's rank adds to the batch. Used from the character sheet (SkillSpellDetailPopup) and in
## battle (CombatManager). Neither spends Energy unless brew() made something.
## Tests: tests/progression/test_flask_brewing.gd

const SKILL_ID: String = "sk_flask_brew"
const HAND: String = "RIGHT_HAND"
const FLASKS_PER_RANK: int = 2
## Lowest level that brews each flask. Power is attack_bonus in Data/basic_items.csv.
const TIERS: Dictionary = {
	1: "res://Data/Items/Equipment/WeapMaesterRegularPrimary.tres",
	4: "res://Data/Items/Equipment/WeapFlaskPotent.tres",
	8: "res://Data/Items/Equipment/WeapFlaskVolatile.tres",
	12: "res://Data/Items/Equipment/WeapFlaskPlasma.tres",
	18: "res://Data/Items/Equipment/WeapFlaskStarfire.tres",
}


static func is_flask(item: ItemData) -> bool:
	return is_instance_valid(item) and "FLASK" in (item.item_name + " " + item.item_id).to_upper()


## The strongest flask a character of this level can brew.
static func flask_for_level(level: int) -> ItemData:
	var path: String = TIERS[1]
	for tier_level: int in TIERS:
		if level >= tier_level:
			path = TIERS[tier_level]
	return load(path) as ItemData


static func batch_size(cat: CatCharacter, skill: SkillData) -> int:
	return maxi(1, skill.effect_amount) + FLASKS_PER_RANK * (cat.get_ability_rank(SKILL_ID) - 1)


## For the Auto Battler: no flasks left in hand or pack, and room for a new batch.
static func needs_batch(cat: CatCharacter, bag: Inventory) -> bool:
	if cat == null or bag == null or is_flask(cat.get_equipped_item("LEFT_HAND") as ItemData) or is_flask(cat.get_equipped_item(HAND) as ItemData):
		return false
	for stack: ItemData in bag.get_items():
		if is_flask(stack):
			return false
	var fits_hand: bool = cat.get_equipped_item(HAND) == null and cat.can_equip_item(flask_for_level(cat.level))
	return fits_hand or bag.get_items().size() < bag.max_slots


## What the brewer makes now and what comes next, for the level-up screen.
static func progress_text(cat: CatCharacter) -> String:
	var text: String = "Already learned. Brews %s.\nEach rank: +%d flasks." % [flask_for_level(cat.level).item_name, FLASKS_PER_RANK]
	for tier_level: int in TIERS:
		if tier_level > cat.level:
			return text + " Level %d: %s." % [tier_level, flask_for_level(tier_level).item_name]
	return text


## Brews one batch. It goes into the throwing hand when that is empty or holds flasks (weaker ones
## move to the pack), otherwise into the pack. Returns the flask brewed, or null when nothing fits.
static func brew(cat: CatCharacter, skill: SkillData, bag: Inventory) -> ItemData:
	var batch: ItemData = flask_for_level(cat.level).duplicate() as ItemData
	batch.quantity = batch_size(cat, skill)
	var held: ItemData = cat.get_equipped_item(HAND) as ItemData
	if is_flask(held) and held.item_id == batch.item_id and held.quantity + batch.quantity <= Inventory.MAX_STACK:
		held.quantity += batch.quantity
		cat.equipment_changed.emit()
		return batch
	var wants_hand: bool = held == null or (is_flask(held) and held.attack_bonus < batch.attack_bonus)
	if wants_hand and cat.can_equip_item(batch):
		if held != null and not bag.add_item(held, held.quantity):
			return null
		cat.equip_item(HAND, batch)
		return batch
	return batch if bag.add_item(batch, batch.quantity) else null


## Takes the strongest flasks from the pack into an empty throwing hand. Returns them, or null.
static func reload_from_pack(cat: CatCharacter, bag: Inventory) -> ItemData:
	if cat.get_equipped_item(HAND) != null:
		return null
	var best: ItemData = null
	for stack: ItemData in bag.get_items():
		if is_flask(stack) and cat.can_equip_item(stack) and (best == null or stack.attack_bonus > best.attack_bonus):
			best = stack
	if best != null:
		bag.remove_item(best)
		cat.equip_item(HAND, best)
	return best
