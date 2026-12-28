# res://Scripts/UI/Menus/AutoBattler/auto_battle_defense_page.gd
class_name AutoBattleDefensePage
extends VBoxContainer
## The DEFENSE tab of the Auto Battler menu: two low-HP rules, each with its own HP % and action.
## Edits the character's live settings (GameState.auto_battle_config) in place.

signal changed

const ACTIONS: Array[Array] = [
	["Do nothing special", AutoBattle.KIND_NONE],
	["Defend", AutoBattle.DEFEND],
	["Use item (health potion)", AutoBattle.USE_ITEM],
	["Run (whole party)", AutoBattle.RUN],
]

var _rules: Array = []
var _hp_rows: Array[AutoBattleRow] = []
var _action_rows: Array[AutoBattleRow] = []
var _group_rows: Array[AutoBattleRow] = []


func _init() -> void:
	add_theme_constant_override("separation", 12)
	for i: int in 2:
		if i > 0:
			add_child(HSeparator.new())
		_hp_rows.append(_add(AutoBattleRow.percent_row("When HP is below"), i))
		_action_rows.append(_add(AutoBattleRow.select_row("Then"), i))
		_group_rows.append(_add(AutoBattleRow.switch_row("Group heal?"), i))
	var hint: Label = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "If both apply, the lower HP % wins. With no potions left, the character takes its normal turn."
	ShardsMenuStyle.style_body(hint, 14, true)
	add_child(hint)


func _add(row: AutoBattleRow, index: int) -> AutoBattleRow:
	row.changed.connect(_on_row_changed.bind(index))
	add_child(row)
	return row


func show_character(config: Dictionary) -> void:
	_rules = config["defense"] as Array
	for i: int in _hp_rows.size():
		var rule: Dictionary = _rules[i] as Dictionary
		_hp_rows[i].set_percent(int(rule["hp"]))
		_action_rows[i].set_options(ACTIONS, str(rule["action"]))
		_group_rows[i].set_on(bool(rule["group_heal"]))
		_group_rows[i].set_shown(str(rule["action"]) == AutoBattle.USE_ITEM, false)


func _on_row_changed(index: int) -> void:
	var rule: Dictionary = _rules[index] as Dictionary
	rule["hp"] = _hp_rows[index].percent()
	rule["action"] = _action_rows[index].selected()
	rule["group_heal"] = _group_rows[index].is_on()
	_group_rows[index].set_shown(str(rule["action"]) == AutoBattle.USE_ITEM, true)
	changed.emit()
