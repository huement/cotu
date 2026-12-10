# res://resources/Party.gd
extends Resource
class_name DungeonParty

## The 6-Slot Structural Matrix for Wizardry-style Party:
## Slots 0, 1, 2 = Front Row (Exposed to Melee)
## Slots 3, 4, 5 = Back Row  (Supports Ranged/Magic)
## `reorganize_party_matrix()` packs living front cats into 0..2 and back into 3..5.
##
## NOTE: Typed as Array[Resource] to avoid cyclic compiler deadlocks in Godot 4
@export var slots: Array[Resource] = [null, null, null, null, null, null]


# ==============================================================================
# 1. INITIALIZATION
# ==============================================================================
func _init() -> void:
	if slots.is_empty() or slots.size() != 6:
		slots = [null, null, null, null, null, null]


# ==============================================================================
# 2. ROW & POSITION UTILITIES
# ==============================================================================
## Swaps two party members in the matrix (e.g., moving a cat to the Back Row)
func swap_slots(from_idx: int, to_idx: int) -> void:
	if from_idx >= 0 and from_idx < 6 and to_idx >= 0 and to_idx < 6:
		var temp: Resource = slots[from_idx]
		slots[from_idx] = slots[to_idx]
		slots[to_idx] = temp


## Returns total number of characters assigned to Front Row
func get_front_row_count() -> int:
	var count: int = 0
	for cat_res in slots:
		if is_instance_valid(cat_res):
			var is_front: bool = bool(cat_res.get("is_front_row")) if "is_front_row" in cat_res else true
			if is_front:
				count += 1
	return count


## Returns total number of living characters (HP > 0) in Front Row
func get_living_front_row_count() -> int:
	var count: int = 0
	for cat_res in slots:
		if is_instance_valid(cat_res) and _get_cat_hp(cat_res) > 0:
			var is_front: bool = bool(cat_res.get("is_front_row")) if "is_front_row" in cat_res else true
			if is_front:
				count += 1
	return count


## Returns total number of characters assigned to Back Row
func get_back_row_count() -> int:
	var count: int = 0
	for cat_res in slots:
		if is_instance_valid(cat_res):
			var is_front: bool = bool(cat_res.get("is_front_row")) if "is_front_row" in cat_res else true
			if not is_front:
				count += 1
	return count


## Ensures at least one living party member is in the Front Row.
## If every front-row member is dead (or Front Row is empty), promotes the first living back-row
## member into the Front Row (swapping a dead front-row member back if all 3 front slots are full).
func ensure_living_front_row() -> Resource:
	if get_living_front_row_count() > 0:
		return null

	var first_living_back: Resource = null
	for cat_res in slots:
		if is_instance_valid(cat_res) and _get_cat_hp(cat_res) > 0:
			var is_front: bool = bool(cat_res.get("is_front_row")) if "is_front_row" in cat_res else true
			if not is_front:
				first_living_back = cat_res
				break

	if not is_instance_valid(first_living_back):
		return null

	# If all 3 Front Row slots are occupied by fallen members, move one fallen member back to make room.
	if get_front_row_count() >= 3:
		for cat_res in slots:
			if is_instance_valid(cat_res) and _get_cat_hp(cat_res) <= 0:
				var is_front: bool = bool(cat_res.get("is_front_row")) if "is_front_row" in cat_res else true
				if is_front and "is_front_row" in cat_res:
					cat_res.set("is_front_row", false)
					break

	if "is_front_row" in first_living_back:
		first_living_back.set("is_front_row", true)
	reorganize_party_matrix()
	return first_living_back


## Assigns a character's row and reorganizes the 6-slot matrix
func set_character_row(cat: Resource, target_front: bool) -> void:
	if not is_instance_valid(cat):
		return

	if "is_front_row" in cat:
		cat.set("is_front_row", target_front)

	reorganize_party_matrix()


## Rebuilds matrix so Front Row cats occupy Slots 0-2 and Back Row cats occupy Slots 3-5
func reorganize_party_matrix() -> void:
	var front_cats: Array[Resource] = []
	var back_cats: Array[Resource] = []

	for cat_res in slots:
		if is_instance_valid(cat_res):
			var is_front: bool = bool(cat_res.get("is_front_row")) if "is_front_row" in cat_res else true
			if is_front:
				front_cats.append(cat_res)
			else:
				back_cats.append(cat_res)

	# Never drop overflow members if >3 were marked for the same row; spill excess into the other row.
	while front_cats.size() > 3 and back_cats.size() < 3:
		var spill_idx: int = front_cats.size() - 1
		for idx in range(front_cats.size() - 1, -1, -1):
			if _get_cat_hp(front_cats[idx]) <= 0:
				spill_idx = idx
				break
		var spilled: Resource = front_cats.pop_at(spill_idx)
		if "is_front_row" in spilled:
			spilled.set("is_front_row", false)
		back_cats.push_front(spilled)

	while back_cats.size() > 3 and front_cats.size() < 3:
		var spilled_back: Resource = back_cats.pop_front()
		if "is_front_row" in spilled_back:
			spilled_back.set("is_front_row", true)
		front_cats.append(spilled_back)

	var new_slots: Array[Resource] = [null, null, null, null, null, null]

	for i in range(min(3, front_cats.size())):
		new_slots[i] = front_cats[i]

	for i in range(min(3, back_cats.size())):
		new_slots[3 + i] = back_cats[i]

	slots = new_slots

	var sb: Node = Engine.get_main_loop().root.get_node_or_null("SignalBus") if Engine.get_main_loop() else null
	if sb and sb.has_signal("party_roster_updated"):
		sb.party_roster_updated.emit(slots)


func _get_cat_hp(cat_res: Resource) -> int:
	if "current_hp" in cat_res:
		return int(cat_res.get("current_hp"))
	if "current_health" in cat_res:
		return int(cat_res.get("current_health"))
	return 0


## Returns an array filtered down strictly to living combatants
func get_viable_combatants() -> Array[Resource]:
	var active_units: Array[Resource] = []
	for cat_res in slots:
		if is_instance_valid(cat_res):
			var hp: int = cat_res.get("current_hp") if "current_hp" in cat_res else (cat_res.get("current_health") if "current_health" in cat_res else 0)
			if hp > 0:
				active_units.append(cat_res)
	return active_units


## Profession names for every filled slot (duplicates kept — e.g. two Spartans → ["Spartan","Spartan"]).
func get_active_class_names() -> Array[String]:
	var classes: Array[String] = []
	for cat_res: Resource in slots:
		if not is_instance_valid(cat_res):
			continue
		var prof_name: String = _extract_class_name(cat_res)
		if not prof_name.is_empty():
			classes.append(prof_name)
	return classes


## Deduped profession names currently in the party.
func get_unique_active_classes() -> Array[String]:
	var unique: Array[String] = []
	for prof_name: String in get_active_class_names():
		if not unique.has(prof_name):
			unique.append(prof_name)
	return unique


func _extract_class_name(cat_res: Resource) -> String:
	if "profession" in cat_res and is_instance_valid(cat_res.get("profession")):
		var prof: Resource = cat_res.get("profession") as Resource
		if is_instance_valid(prof) and "profession_name" in prof:
			var from_prof: String = str(prof.get("profession_name")).strip_edges()
			if not from_prof.is_empty():
				return from_prof
	if "profession_name" in cat_res:
		var direct: String = str(cat_res.get("profession_name")).strip_edges()
		if not direct.is_empty():
			return direct
	return ""
