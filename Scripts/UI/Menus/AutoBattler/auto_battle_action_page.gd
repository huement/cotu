# res://Scripts/UI/Menus/AutoBattler/auto_battle_action_page.gd
class_name AutoBattleActionPage
extends VBoxContainer
## The PRIMARY and SECONDARY tabs of the Auto Battler menu. Same layout; SECONDARY also asks when to
## use it. Edits the character's live settings (GameState.auto_battle_config) in place.

## A setting changed (the menu refreshes its tabs and character row).
signal changed

const WHEN_HINTS: Dictionary = {
	AutoBattle.WHEN_INITIAL: "Used on this character's first turn of the battle.",
	AutoBattle.WHEN_HARD: "Used every turn when enemies average 50% more HP than the party, or are 3+ levels higher.",
	AutoBattle.WHEN_FALLBACK: "Used when the Primary action can't be: not enough MP, silenced, not ready, or nobody needs it.",
}

var _is_secondary: bool = false
var _cat: CatCharacter = null
var _config: Dictionary = {}

var _kind_row: AutoBattleRow
var _ability_row: AutoBattleRow
var _target_row: AutoBattleRow
var _heal_row: AutoBattleRow
var _when_row: AutoBattleRow
var _reserve_row: AutoBattleRow
var _hint: Label


static func create(is_secondary: bool) -> AutoBattleActionPage:
	var page: AutoBattleActionPage = AutoBattleActionPage.new()
	page._is_secondary = is_secondary
	page._build()
	return page


func _build() -> void:
	add_theme_constant_override("separation", 12)
	_kind_row = _add(AutoBattleRow.select_row("Secondary action" if _is_secondary else "Default attack"))
	_ability_row = _add(AutoBattleRow.select_row(""))
	_target_row = _add(AutoBattleRow.select_row("Use it on"))
	_heal_row = _add(AutoBattleRow.percent_row("Heal when HP is below"))
	_when_row = _add(AutoBattleRow.select_row("Use when"))
	_reserve_row = _add(AutoBattleRow.percent_row("MP Reserve"))
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ShardsMenuStyle.style_body(_hint, 14, true)
	add_child(_hint)


func _add(row: AutoBattleRow) -> AutoBattleRow:
	row.changed.connect(_on_row_changed.bind(row))
	add_child(row)
	return row


func show_character(cat: CatCharacter, config: Dictionary) -> void:
	_cat = cat
	_config = config
	_refresh(false)


func _action() -> Dictionary:
	return _config["secondary" if _is_secondary else "primary"] as Dictionary


func _on_row_changed(row: AutoBattleRow) -> void:
	var action: Dictionary = _action()
	if row == _kind_row:
		action["kind"] = _kind_row.selected()
		action["ability_id"] = ""
	elif row == _ability_row:
		action["ability_id"] = _ability_row.selected()
	elif row == _target_row:
		action["target"] = _target_row.selected()
	elif row == _heal_row:
		action["heal_below"] = _heal_row.percent()
	elif row == _when_row:
		action["when"] = _when_row.selected()
	elif row == _reserve_row:
		action["mp_reserve"] = _reserve_row.percent()
	# The sliders and fields don't change which rows are shown, and must not be refilled mid-typing.
	if row == _heal_row or row == _reserve_row:
		_refresh_hint()
	else:
		_refresh(true)
	changed.emit()


func _refresh(animate: bool) -> void:
	var action: Dictionary = _action()
	var kind: String = str(action["kind"])
	_kind_row.set_options(_kind_options(), kind)

	var uses_ability: bool = kind == AutoBattle.KIND_SKILL or kind == AutoBattle.KIND_SPELL
	var abilities: Array[Resource] = AutoBattle.abilities_for(_cat, kind) if uses_ability else ([] as Array[Resource])
	if uses_ability and AutoBattle.find_ability(_cat, action) == null:
		action["ability_id"] = AbilityInfo.id(abilities[0]) if not abilities.is_empty() else ""
	var ability: Resource = AutoBattle.find_ability(_cat, action) if uses_ability else null
	(_ability_row.get_child(0).get_child(0) as Label).text = "Default magic" if kind == AutoBattle.KIND_SPELL else "Default skill"
	_ability_row.set_options(_ability_options(abilities), str(action["ability_id"]))
	_ability_row.set_shown(ability != null, animate)

	var picks_ally: bool = AutoBattle.needs_ally_target(ability) if ability != null else false
	if picks_ally:
		_target_row.set_options(_target_options(ability), str(action["target"]))
		action["target"] = _target_row.selected()
	_target_row.set_shown(picks_ally, animate)

	_heal_row.set_percent(int(action["heal_below"]))
	_heal_row.set_shown(AutoBattle.is_heal(ability), animate)

	if _is_secondary:
		_when_row.set_options(_when_options(), str(action["when"]))
		action["when"] = _when_row.selected()
	_when_row.set_shown(_is_secondary and ability != null, animate)

	_reserve_row.set_percent(int(action["mp_reserve"]))
	_reserve_row.set_shown(ability != null, animate)
	_refresh_hint()


func _refresh_hint() -> void:
	var action: Dictionary = _action()
	var lines: PackedStringArray = PackedStringArray()
	if _is_secondary and _when_row.visible:
		lines.append(str(WHEN_HINTS.get(action["when"], "")))
	if _reserve_row.visible:
		var reserve: int = int(action["mp_reserve"])
		if reserve > 0 and is_instance_valid(_cat):
			lines.append("Always keeps %d of %d MP unspent." % [ceili(float(_cat.max_energy * reserve) / 100.0), _cat.max_energy])
		else:
			lines.append("May use all of its MP. Without enough MP, it attacks.")
	var kind: String = str(action["kind"])
	if str(action["ability_id"]) == FlaskBrewing.SKILL_ID:
		lines.append("Brews only when no flasks are left. Otherwise it attacks.")
	if kind in [AutoBattle.KIND_SKILL, AutoBattle.KIND_SPELL] and not AutoBattle.is_action_set(action) and is_instance_valid(_cat):
		lines.append("%s knows no %s that Auto can use in battle yet. %s" % [
			_cat.name, "skills" if kind == AutoBattle.KIND_SKILL else "magic",
			"This is skipped." if _is_secondary else "Until you choose something else, this character waits for you on its turn."])
	if not _is_secondary and kind == AutoBattle.KIND_NONE:
		lines.append("Not set up: this character waits for you on its turn, even with Auto on.")
	_hint.text = "\n".join(lines)


## Skill and Magic are always listed; the hint explains when the character has nothing to use.
func _kind_options() -> Array[Array]:
	var options: Array[Array] = [["None" if _is_secondary else "Not set up", AutoBattle.KIND_NONE]]
	if not _is_secondary:
		options.append(["Attack", AutoBattle.KIND_ATTACK])
	options.append(["Skill", AutoBattle.KIND_SKILL])
	options.append(["Magic", AutoBattle.KIND_SPELL])
	return options


func _ability_options(abilities: Array[Resource]) -> Array[Array]:
	var options: Array[Array] = []
	for ability: Resource in abilities:
		options.append(["%s  (%d MP)" % [AbilityInfo.display_name(ability), int(ability.get("energy_cost"))], AbilityInfo.id(ability)])
	return options


## Intercede and Counterpoint only work on someone else.
func _target_options(ability: Resource) -> Array[Array]:
	var options: Array[Array] = [["Lowest HP", AutoBattle.TARGET_LOWEST]]
	for member: Variant in GameState.current_party.slots:
		var cat: CatCharacter = member as CatCharacter
		if is_instance_valid(cat) and not (cat == _cat and AbilityInfo.id(ability) in ["sig_intercede", "sig_counterpoint"]):
			options.append([cat.name + (" (self)" if cat == _cat else ""), AutoBattle.key_for(cat)])
	return options


## "Primary can't be used" makes no sense after Attack, which always can.
func _when_options() -> Array[Array]:
	var options: Array[Array] = [["Initial action", AutoBattle.WHEN_INITIAL], ["Hard battle", AutoBattle.WHEN_HARD]]
	if str((_config["primary"] as Dictionary)["kind"]) != AutoBattle.KIND_ATTACK:
		options.append(["Primary can't be used", AutoBattle.WHEN_FALLBACK])
	return options
