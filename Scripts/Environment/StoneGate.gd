class_name StoneGate
extends DungeonInteractable

@export_file("*.tscn") var target_dungeon_scene: String = ""
## Marker node in the target map where the party appears (faces the marker's -Z).
@export var arrival_point_name: String = "SpawnPoint"
@export_multiline var prompt_text: String = "You see a massive stone that appears to be movable. Move it and descend into the depths?"
## When set, the gate doesn't travel: it just shows this message with an OK button
## (for areas that aren't built yet / hard locks).
@export_multiline var locked_message: String = ""
@export var locked_title: String = "Coming Soon"

@export_group("Zone Unlock")
## Total Arcanum Shards the party must have collected before the gate opens. 0 = no requirement.
## Checked against ShardLedger.collected_count() (every shard picked up so far, saved with the game).
@export_range(0, 99) var required_shards: int = 0
## Shown when the party has too few shards. Empty = a default "need X shards" message.
## Either way the party's shard count is added underneath.
@export_multiline var shards_needed_message: String = ""
@export var shards_needed_title: String = "Sealed Gate"


func interact(_player: Node3D) -> void:
	_open_confirmation_ui()


## True when the gate will offer travel (not hard-locked and shard requirement met).
## Extend later for named zone unlocks / quest flags.
func is_unlocked() -> bool:
	if not locked_message.is_empty():
		return false
	if not _has_enough_shards():
		return false
	return true


func _open_confirmation_ui() -> void:
	if not locked_message.is_empty():
		_show_message(locked_title, locked_message)
		return
	if not _has_enough_shards():
		_show_message(shards_needed_title, _shards_needed_text())
		return
	if is_instance_valid(SignalBus):
		SignalBus.popup_requested.emit(&"CONFIRMATION", {
			"message": prompt_text,
			"confirm_text": "Yes",
			"cancel_text": "No",
			"on_confirm": Callable(self, "_on_descend_confirmed")
		})


func _show_message(title: String, message: String) -> void:
	if is_instance_valid(SignalBus):
		SignalBus.popup_requested.emit(&"CONFIRMATION", {
			"title": title,
			"message": message,
			"confirm_text": "OK",
			"hide_cancel": true,
		})


func _has_enough_shards() -> bool:
	return required_shards <= 0 or _get_shards_collected() >= required_shards


func _shards_needed_text() -> String:
	var collected: int = _get_shards_collected()
	var count_line: String = "(Shards collected: %d / %d)" % [collected, required_shards]
	if not shards_needed_message.is_empty():
		return "%s\n%s" % [shards_needed_message, count_line]
	var noun: String = "Arcanum Shard" if required_shards == 1 else "Arcanum Shards"
	return "An old ward seals this gate. It will only yield to a party carrying %d %s.\n%s" % [
		required_shards, noun, count_line
	]


func _get_shards_collected() -> int:
	return ShardLedger.collected_count()


func _on_descend_confirmed() -> void:
	# Re-check in case shards/state changed while the popup was open.
	if not is_unlocked():
		return
	var am: Node = get_tree().root.get_node_or_null("AudioManager")
	if is_instance_valid(am):
		am.call("play_environment", "teleport")
	# Swap the sub-map through MapManager and place the party on `arrival_point_name`.
	MapTransition.travel(get_tree(), target_dungeon_scene, arrival_point_name)
