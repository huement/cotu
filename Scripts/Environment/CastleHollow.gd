extends Node3D

const GUARD: EnemyData = preload("res://Data/Enemies/EnDreadGolem.tres")
const WIZARD: EnemyData = preload("res://Data/Enemies/EnCyberLichPrime.tres")
const STATE: String = "drowned_keep"

var fighting: bool = false
var rising: bool = false

func _ready() -> void:
	for lock: DoorLockPuzzle in [$RoseDoor, $CrestDoor]:
		(lock.get_node("Door") as MeshInstance3D).material_override = $Altar/Plinth.material_override
		lock.puzzle_solved.connect(_unlock.bind(lock))
		# A same-frame map reload can temporarily suffix the new map's node name.
		if lock.is_solved or _has(lock.object_id):
			lock.is_solved = true
			_clear(lock)
	$Wizard.activated.connect(_challenge_wizard)
	if _has("wizard_defeated"):
		_end_barrage()
	else:
		$Wizard.visible = _has("entered")
		for mesh: MeshInstance3D in $Wizard/Caster.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = WIZARD.custom_material
		var stance: AnimationPlayer = $Wizard/Caster/AnimationPlayer as AnimationPlayer
		stance.get_animation(&"fight_idle").loop_mode = Animation.LOOP_LINEAR
		stance.play(&"fight_idle")
	$Guardian.activated.connect(_challenge)
	$Altar.activated.connect(_raise_keep)
	$DoorSeal.activated.connect(_open_gate)
	SignalBus.party_moved.connect(_approach)
	if _has("iron"):
		_clear($Guardian)
	if _has("raised"):
		$Keep.position.y = 0
		_connect_bridge()
		if _has("entered"):
			_open_gate()

func _has(key: String) -> bool:
	return bool(GameState.get_object_state("CastleHollow", STATE).get(key, false))

func _save(key: String) -> void:
	GameState.set_object_state_flag("CastleHollow", STATE, key, true)

func _clear(obj: DungeonInteractable) -> void:
	obj.is_blocking = false
	obj.hide()
	for group: StringName in [&"dungeon_interactables", &"searchable", &"interactable"]:
		if obj.is_in_group(group):
			obj.remove_from_group(group)
	var shape: CollisionShape3D = obj.get_node_or_null("StaticBody3D/CollisionShape3D") as CollisionShape3D
	if shape:
		shape.set_deferred("disabled", true)

func _unlock(_id: String, lock: DoorLockPuzzle) -> void:
	_save(lock.object_id)
	_clear(lock)
	if lock == $CrestDoor:
		_collect("glass", "Glass Crest")
	SignalBus.show_toast.emit(lock.solved_text, false)

# The map ledger retains each half even when the pack is full.
func _collect(key: String, label: String) -> void:
	_save(key)
	var item: ItemData = ItemData.new()
	item.item_id = "hollow_" + key
	item.item_name = label
	item.item_type = ItemData.ItemType.QUEST
	item.icon_path = "res://ui/icons/loot/diamond.png"
	item.description = "Half of the seal that raises the drowned keep in Castle Hollow."
	GameState.inventory.add_item(item)

func _approach(cell: Vector3i, _direction: Variant) -> void:
	if cell == Vector3i(48, 0, -27):
		_challenge_wizard.call_deferred()
	if cell.x == 31 and cell.z == 30 and not _has("iron"):
		_challenge.call_deferred()

func _challenge() -> void:
	if fighting or _has("iron") or not GameState.can_begin_encounter() or not GameState.current_party:
		return
	if not _has("glass"):
		SignalBus.show_toast.emit("Find the Glass Crest inside the hedges first.", false)
		return
	var boss: EnemyData = GUARD.duplicate(true) as EnemyData
	boss.enemy_name = "Bridge Warden"
	boss.max_health = 260
	boss.current_health = boss.max_health
	CombatFormation.mark_boss(boss)
	fighting = true
	$Guardian.hide()
	SignalBus.combat_ended.connect(_result, CONNECT_ONE_SHOT)
	SignalBus.combat_started.emit([boss], GameState.current_party.slots, "SOUTH")

func _result(victory: bool) -> void:
	fighting = false
	if not victory:
		$Guardian.show()
		return
	_clear($Guardian)
	_collect("iron", "Iron Crest")
	SignalBus.show_toast.emit("Iron Crest recovered. Search the amber stone at the lake.", false)

func _raise_keep() -> void:
	if rising or _has("raised"):
		return
	if not _has("glass") or not _has("iron"):
		SignalBus.show_toast.emit("Two sockets await the Glass and Iron Crests.", false)
		return
	rising = true
	_save("raised")
	for item: ItemData in GameState.inventory.get_items():
		if item.item_id in ["hollow_glass", "hollow_iron"]:
			GameState.inventory.remove_item(item)
	SignalBus.camera_shake_requested.emit(0.6)
	var player: DungeonPlayer = get_tree().get_first_node_in_group("player") as DungeonPlayer
	var previous: Camera3D = get_viewport().get_camera_3d()
	if player:
		player.set_movement_locked(true)
	$RiseView.make_current()
	var tween: Tween = create_tween()
	tween.tween_property($Keep, "position:y", 0.0, 5.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	_connect_bridge()
	await get_tree().create_timer(1.2).timeout
	if is_instance_valid(previous):
		previous.make_current()
	if is_instance_valid(player):
		player.set_movement_locked(false)
	rising = false
	SignalBus.show_toast.emit("The keep has risen. Search the gate to enter.", false)

func _connect_bridge() -> void:
	_clear($Altar)
	var row: int = $FloorMap.local_to_map($Altar.position).z
	for x: int in range(35, 46):
		$Bridges.set_cell_item(Vector3i(x, 0, row), 33 if x == 35 else 29)
	for x: int in range(46, 51):
		for z: int in range(row - 2, row + 3):
			$FloorMap.set_cell_item(Vector3i(x, 0, z), 1)

func _open_gate() -> void:
	if not _has("raised") or rising:
		return
	var animation: AnimationPlayer = $Keep/Gate.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation:
		animation.play("open")
		if _has("entered"):
			animation.advance(animation.current_animation_length)
	_clear($DoorSeal)
	_save("entered")

	$Wizard.visible = not _has("wizard_defeated")

func _challenge_wizard() -> void:
	if fighting or not $Wizard.visible or not GameState.can_begin_encounter() or not GameState.current_party:
		return
	var boss: EnemyData = WIZARD.duplicate(true) as EnemyData
	boss.enemy_id = "hollow_wizard"
	boss.enemy_name = "The Cinder Wizard"
	boss.max_health = 280
	boss.current_health = boss.max_health
	boss.spells = [preload("res://Data/Spells/SpPlasmaDart.tres")]
	boss.max_mana = 80
	boss.magic_power = 9
	CombatFormation.mark_boss(boss)
	fighting = true
	$Wizard.hide()
	SignalBus.combat_ended.connect(_wizard_result, CONNECT_ONE_SHOT)
	SignalBus.combat_started.emit([boss], GameState.current_party.slots, "WEST")

func _wizard_result(victory: bool) -> void:
	fighting = false
	if not victory:
		$Wizard.show()
		return
	_save("wizard_defeated")
	_end_barrage()
	SignalBus.show_toast.emit("The wizard falls. The skies over Castle Hollow are clear.", false)

func _end_barrage() -> void:
	_clear($Wizard)
	$Fireballs.queue_free()
