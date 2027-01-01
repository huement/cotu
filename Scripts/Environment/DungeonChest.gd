# res://Scripts/Environment/DungeonChest.gd
class_name DungeonChest
extends DungeonInteractable

## Optional LootTable resource to roll random loot
@export var loot_table: Resource

## Guaranteed items inside this chest
@export var guaranteed_items: Array[ItemData] = []

## Gold currency rewarded upon opening
@export var gold_amount: int = 0

## Chance (0..1) for this chest to include a bonus low-level accessory ring.
@export_range(0.0, 1.0, 0.05) var bonus_ring_chance: float = 0.25

## Node reference for the lid mesh/pivot to rotate when opened (fallback if no AnimationPlayer)
@export var lid_node: Node3D

## Angle in degrees to rotate the lid open (-80° on X axis). Used only when no open animation exists.
@export var open_angle_deg: float = -80.0

## Animation name on the chest GLB AnimationPlayer (chest.glb ships "open" / "close" / "open-close").
@export var open_animation: String = "open"

@export_group("Lock & Trap")
## When true, the player must pick/disarm or force the chest open before looting.
@export var is_locked: bool = false
## Optional trap triggered on failed lockpick or forced open: NONE, POISON, ALARM, DART.
@export_enum("NONE", "POISON", "ALARM", "DART") var trap_type: String = "NONE"
## Difficulty tier (1 = simple, 2 = sturdy, 3 = masterwork). Affects disarm chance & dart damage.
@export var lock_difficulty: int = 1

var is_opened: bool = false
var is_looted: bool = false
var trap_disarmed: bool = false
var soft_paws_used: bool = false
var stored_loot: Array[ItemData] = []
var _anim_player: AnimationPlayer = null


func _ready() -> void:
	super._ready()
	_auto_detect_animation_player()
	_auto_detect_lid_node()
	_load_saved_state()


func _auto_detect_animation_player() -> void:
	_anim_player = find_child("AnimationPlayer", true, false) as AnimationPlayer


func _auto_detect_lid_node() -> void:
	if is_instance_valid(lid_node):
		return
	# GLB lid is often lowercase "lid"; find_child patterns are case-sensitive.
	for child: Node in find_children("*", "Node3D", true, false):
		var n3: Node3D = child as Node3D
		if not is_instance_valid(n3):
			continue
		if n3.name.to_lower() == "lid" or "lid" in n3.name.to_lower():
			lid_node = n3
			return


## Restores opened/looted visual and data state from GameState persistence
func _load_saved_state() -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if not is_instance_valid(gs) or not gs.has_method("get_object_state"):
		return

	var map_id: String = _get_current_map_id()
	var state: Dictionary = gs.get_object_state(map_id, object_id) as Dictionary

	if state.has("is_opened"):
		is_opened = bool(state["is_opened"])
	if state.has("is_looted"):
		is_looted = bool(state["is_looted"])
	if state.has("is_unlocked") and bool(state["is_unlocked"]):
		is_locked = false
	soft_paws_used = bool(state.get("soft_paws_used", false))
	if state.has("trap_disarmed"):
		trap_disarmed = bool(state["trap_disarmed"])

	if is_opened:
		_snap_lid_open()


## Triggered when the player interacts with this chest
func interact(_player: Node3D) -> void:
	if is_looted:
		SignalBus.show_toast.emit("The chest is empty.", false)
		return

	if is_locked and not is_opened:
		if is_instance_valid(SignalBus):
			SignalBus.popup_requested.emit(&"LOCKED_CHEST", { "chest": self })
		return

	_open_and_loot()


func _open_and_loot() -> void:
	var map_id: String = _get_current_map_id()
	if not is_opened:
		_animate_open_lid()
		is_opened = true

		# Emit a bright, strong Gold edge flash (0.6s duration, 90% opacity)
		if is_instance_valid(SignalBus):
			SignalBus.edge_flash_requested.emit(Color(1.0, 0.84, 0.0, 0.9), 0.6)

		var gs: Node = get_tree().root.get_node_or_null("GameState")
		if is_instance_valid(gs) and gs.has_method("set_object_state_flag"):
			gs.set_object_state_flag(map_id, object_id, "is_opened", true)
		_generate_loot_contents()

	_open_loot_ui()


## Unlocks and disarms this chest cleanly (used by sk_lockpicking and successful disarm).
func unlock() -> void:
	is_locked = false
	trap_disarmed = true
	if is_inside_tree():
		var map_id: String = _get_current_map_id()
		var gs: Node = get_tree().root.get_node_or_null("GameState")
		if is_instance_valid(gs) and gs.has_method("set_object_state_flag"):
			gs.set_object_state_flag(map_id, object_id, "is_unlocked", true)
			gs.set_object_state_flag(map_id, object_id, "trap_disarmed", true)


## Computes the best party member's chance (20..95%) to pick/disarm this chest.
func compute_disarm_chance(party_slots: Array) -> Dictionary:
	var best_chance: int = clampi(55 - (maxi(1, lock_difficulty) - 1) * 12, 20, 95)
	var best_name: String = "Party"
	var best_has_skill: bool = false

	for member: Variant in party_slots:
		var cat: CatCharacter = member as CatCharacter
		if not is_instance_valid(cat) or cat.current_hp <= 0:
			continue
		var dex: int = CombatMath.cat_attribute(cat, &"dexterity", 10)
		var has_lp: bool = cat.has_skill("sk_lockpicking")
		var lp_rank: int = cat.get_ability_rank("sk_lockpicking") if has_lp else 0
		var chance: int = 55 + (dex - 10) * 3 - (maxi(1, lock_difficulty) - 1) * 12
		if has_lp:
			chance += 20 + (lp_rank - 1) * 5
		chance = clampi(chance, 20, 95)
		if chance > best_chance or (chance == best_chance and has_lp and not best_has_skill):
			best_chance = chance
			best_name = cat.name
			best_has_skill = has_lp

	return { "chance": best_chance, "actor_name": best_name, "has_lockpick": best_has_skill }


## Attempts to pick the lock and disarm any trap. On failure, springs the trap if armed.
func attempt_pick_and_disarm() -> bool:
	var party_slots: Array = GameState.current_party.slots if is_instance_valid(GameState) and GameState.current_party != null else []
	var info: Dictionary = compute_disarm_chance(party_slots)
	var chance: int = int(info.get("chance", 55))
	var actor_name: String = str(info.get("actor_name", "Party"))

	var success: bool = randi_range(1, 100) <= chance
	if not success and not soft_paws_used:
		for member: Variant in party_slots:
			if member is CatCharacter and member.current_hp > 0 and preload("res://Scripts/Progression/Signatures.gd").unlocked(member).has("Soft Paws"):
				soft_paws_used = true
				GameState.set_object_state_flag(_get_current_map_id(), object_id, "soft_paws_used", true)
				SignalBus.show_toast.emit("%s retries with Soft Paws" % member.name, false)
				success = randi_range(1, 100) <= chance
				break
	if success:
		unlock()
		if is_instance_valid(SignalBus):
			SignalBus.show_toast.emit("%s picked the lock and disarmed the chest!" % actor_name, false)
		_open_and_loot()
		return true

	if is_instance_valid(SignalBus):
		SignalBus.show_toast.emit("%s failed to pick the lock!" % actor_name, true)
	_trigger_trap()
	return false


## Forces the chest open immediately, springing any armed trap.
func force_open() -> void:
	var should_trigger: bool = not trap_disarmed and trap_type != "NONE"
	unlock()
	if should_trigger:
		_trigger_trap()
	_open_and_loot()


func _trigger_trap() -> void:
	if trap_disarmed or trap_type == "NONE":
		return
	trap_disarmed = true
	var map_id: String = _get_current_map_id()
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if is_instance_valid(gs) and gs.has_method("set_object_state_flag"):
		gs.set_object_state_flag(map_id, object_id, "trap_disarmed", true)

	var living: Array[CatCharacter] = []
	if is_instance_valid(GameState) and GameState.current_party != null:
		for s: Variant in GameState.current_party.slots:
			var c: CatCharacter = s as CatCharacter
			if is_instance_valid(c) and c.current_hp > 0:
				living.append(c)

	match trap_type.to_upper():
		"POISON":
			if not living.is_empty():
				var victim: CatCharacter = living.pick_random()
				if victim.has_method("add_persistent_status"):
					victim.add_persistent_status("eff_poison_1")
				if is_instance_valid(SignalBus):
					SignalBus.edge_flash_requested.emit(Color(0.2, 0.95, 0.25, 0.85), 0.5)
					SignalBus.show_toast.emit("TRAP! A poison needle pricks %s!" % victim.name, true)
		"ALARM":
			if is_instance_valid(SignalBus):
				SignalBus.edge_flash_requested.emit(Color(1.0, 0.2, 0.15, 0.9), 0.6)
				SignalBus.show_toast.emit("TRAP! An alarm blares — enemies ambush you!", true)
			var enemy_res: Resource = load("res://Data/Enemies/EnSlimeDrone.tres") as Resource
			if enemy_res == null:
				enemy_res = load("res://Data/Enemies/EnZombiePunk.tres") as Resource
			if enemy_res != null and is_instance_valid(GameState) and GameState.current_party != null:
				var pack: Array[Resource] = [enemy_res.duplicate(true), enemy_res.duplicate(true)]
				SignalBus.combat_started.emit(pack, GameState.current_party.slots, "NORTH")
		"DART":
			if not living.is_empty():
				var victim: CatCharacter = living.pick_random()
				var dmg: int = 8 + maxi(1, lock_difficulty) * 5
				victim.take_damage(dmg)
				var slot_idx: int = GameState.current_party.slots.find(victim)
				if is_instance_valid(SignalBus):
					SignalBus.edge_flash_requested.emit(Color(1.0, 0.2, 0.15, 0.85), 0.45)
					SignalBus.show_toast.emit("TRAP! A hidden dart hits %s for %d damage!" % [victim.name, dmg], true)
					if slot_idx >= 0:
						SignalBus.character_health_changed.emit(slot_idx, victim.current_hp)


## Plays the GLB "open" clip when present; otherwise tweens lid_node by open_angle_deg.
func _animate_open_lid() -> void:
	if _play_open_animation(false):
		return
	if not is_instance_valid(lid_node):
		return
	var tween: Tween = create_tween()
	tween.tween_property(lid_node, "rotation_degrees:x", open_angle_deg, 0.4) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)


## Instantly shows the opened pose (saved chests that were already opened).
func _snap_lid_open() -> void:
	if _play_open_animation(true):
		return
	if is_instance_valid(lid_node):
		lid_node.rotation_degrees.x = open_angle_deg


## Returns true when the AnimationPlayer handled the open pose.
func _play_open_animation(snap_to_end: bool) -> bool:
	if not is_instance_valid(_anim_player):
		return false
	var anim_name: String = open_animation.strip_edges()
	if anim_name.is_empty() or not _anim_player.has_animation(anim_name):
		return false
	var anim: Animation = _anim_player.get_animation(anim_name)
	_anim_player.play(anim_name)
	if snap_to_end and is_instance_valid(anim):
		_anim_player.seek(anim.length, true)
		_anim_player.pause()
	return true


## Generates and stores the loot array if not already rolled
func _generate_loot_contents() -> void:
	stored_loot.clear()

	for item in guaranteed_items:
		if not is_instance_valid(item):
			continue
		_append_resolved_item(item as ItemData)

	if is_instance_valid(loot_table) and loot_table.has_method("roll_table"):
		var rolled: Array = loot_table.call("roll_table") as Array
		for rolled_item in rolled:
			if rolled_item is ItemData:
				_append_resolved_item(rolled_item as ItemData)

	_append_party_gear_drops()

	if bonus_ring_chance > 0.0 and randf() < bonus_ring_chance:
		var bonus_ring: ItemData = PartyGearLoot.roll_low_level_ring()
		if is_instance_valid(bonus_ring):
			stored_loot.append(bonus_ring)


## Duplicates normal items; expands PartyGear tokens into live party gear.
func _append_resolved_item(item: ItemData) -> void:
	if PartyGearLoot.is_party_gear_token(item):
		stored_loot.append_array(PartyGearLoot.resolve_token(item))
		return
	stored_loot.append(item.duplicate() as ItemData)


## Pulls rolls from any PartyGearDrop (or roll_loot) children attached to this chest.
func _append_party_gear_drops() -> void:
	for child: Node in get_children():
		if not child.has_method("roll_loot"):
			continue
		var rolled_gear: Variant = child.call("roll_loot")
		if not (rolled_gear is Array):
			continue
		for gear_item: Variant in rolled_gear as Array:
			if gear_item is ItemData:
				stored_loot.append(gear_item as ItemData)


func _open_loot_ui() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_environment("open-chest")
	SignalBus.popup_requested.emit(&"CHEST_LOOT", {
		"chest": self,
		"loot": stored_loot,
		"gold": gold_amount,
		"object_id": object_id
	})


## Called by the Loot UI when all items are collected or accepted
func mark_as_looted() -> void:
	is_looted = true
	stored_loot.clear()
	var map_id: String = _get_current_map_id()
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if is_instance_valid(gs) and gs.has_method("set_object_state_flag"):
		gs.set_object_state_flag(map_id, object_id, "is_looted", true)
		if gs.has_method("save_game"):
			gs.save_game()
