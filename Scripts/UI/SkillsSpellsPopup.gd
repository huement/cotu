# res://Scripts/UI/SkillsSpellsPopup.gd
extends VBoxContainer
class_name SkillsSpellsPopup
## ALL SKILLS / ALL SPELLS, opened from the character sheet. Left: everything this character knows or
## can ever learn, grouped and with the requirement (AbilityCatalog). Right: the same page Ask Nine shows
## for the selected one (NineCodex), plus a button that opens the cast menu (SkillSpellDetailPopup).

signal closed

enum Mode {
	SKILLS,
	SPELLS,
}

## The popup fills the screen height up to this size, minus SCREEN_MARGIN on each side.
const MAX_SIZE: Vector2 = Vector2(1080.0, 760.0)
const SCREEN_MARGIN: float = 24.0
const TOUCH_MAX_WIDTH: float = 1300.0
const TOUCH_ROW_SCALE: float = 1.45
const TOUCH_FONT_SCALE: float = 1.25

const COLOR_KNOWN: Color = AbilityRow.COLOR_TEAL
const COLOR_READY: Color = Color(1.0, 0.8, 0.18)
const COLOR_LATER: Color = AbilityRow.COLOR_WARN

@onready var skills_button: Button = %SkillsButton as Button
@onready var spells_button: Button = %SpellsButton as Button
@onready var list_container: VBoxContainer = %ListContainer as VBoxContainer
@onready var class_name_label: Label = %ClassNameLabel as Label
@onready var close_button: Button = %CloseButton as Button
@onready var list_scroll: ScrollContainer = %ListScroll as ScrollContainer
@onready var detail_panel: PanelContainer = %DetailPanel as PanelContainer
@onready var detail_scroll: ScrollContainer = %DetailScroll as ScrollContainer
@onready var detail_content: VBoxContainer = %DetailContent as VBoxContainer
@onready var detail_icon: TextureRect = %DetailIcon as TextureRect
@onready var detail_title: Label = %DetailTitle as Label
@onready var detail_requirement: Label = %DetailRequirement as Label
@onready var detail_body: Label = %DetailBody as Label
@onready var detail_facts: VBoxContainer = %DetailFacts as VBoxContainer
@onready var cast_button: Button = %CastButton as Button

var current_mode: Mode = Mode.SPELLS
var current_cat: CatCharacter = null
var selected: AbilityCatalog.Entry = null


func _ready() -> void:
	skills_button.pressed.connect(_on_tab_pressed.bind(Mode.SKILLS))
	spells_button.pressed.connect(_on_tab_pressed.bind(Mode.SPELLS))
	close_button.pressed.connect(_on_close_pressed)
	cast_button.pressed.connect(_on_cast_pressed)
	# Casting spends energy while this menu stays open behind the cast menu.
	SignalBus.character_mana_changed.connect(_on_mana_changed)
	_style()
	_fit_to_screen()
	_update_tab_ui()


## PUBLIC API: Pass character resource and initial tab mode
func display_character_abilities(cat: CatCharacter, initial_mode: Mode = Mode.SPELLS) -> void:
	current_cat = cat
	current_mode = initial_mode
	_update_tab_ui()
	_render_list()


func _on_close_pressed() -> void:
	closed.emit()


func _on_tab_pressed(mode: Mode) -> void:
	AudioManager.play_button_press()
	current_mode = mode
	_update_tab_ui()
	_render_list()


func _style() -> void:
	detail_panel.add_theme_stylebox_override("panel", ShardsMenuStyle.box(
		ShardsMenuStyle.COLOR_TILE, ShardsMenuStyle.COLOR_BORDER, 1, 6))
	ShardsMenuStyle.style_title(detail_title, 22)
	ShardsMenuStyle.style_title(detail_requirement, 14)
	ShardsMenuStyle.style_body(detail_body, 15)
	ShardsMenuStyle.style_button(cast_button, AbilityRow.COLOR_TEAL, 18)


func _fit_to_screen() -> void:
	var touch: bool = MobileUI.is_wanted()
	var limit: Vector2 = Vector2(TOUCH_MAX_WIDTH if touch else MAX_SIZE.x, MAX_SIZE.y)
	custom_minimum_size = limit.min(get_viewport_rect().size - Vector2.ONE * SCREEN_MARGIN * 2.0)
	if touch:
		cast_button.custom_minimum_size.y = 56.0
		MobileUI.scale_fonts(detail_content, TOUCH_FONT_SCALE)
		MobileUI.scale_font(cast_button, TOUCH_FONT_SCALE)


func _update_tab_ui() -> void:
	_style_tab(skills_button, "SKILLS", current_mode == Mode.SKILLS)
	_style_tab(spells_button, "SPELLS", current_mode == Mode.SPELLS)
	var title: String = AbilityRules.class_name_of(current_cat).to_upper() if is_instance_valid(current_cat) else ""
	class_name_label.text = title if not title.is_empty() else "UNASSIGNED"


func _style_tab(button: Button, label: String, active: bool) -> void:
	button.text = "[ %s ]" % label if active else "  %s  " % label
	button.modulate = Color(0.0, 1.0, 0.8, 1.0) if active else Color(0.5, 0.6, 0.7, 0.5)


# ------------------------------------------------------------------------------
# List
# ------------------------------------------------------------------------------
func _render_list() -> void:
	_clear(list_container)
	list_scroll.scroll_vertical = 0
	if not is_instance_valid(current_cat):
		_add_label("NO CHARACTER SELECTED", ShardsMenuStyle.COLOR_MUTED)
		_select(null)
		return

	var is_skills: bool = current_mode == Mode.SKILLS
	var entries: Array[AbilityCatalog.Entry] = AbilityCatalog.skills_for(current_cat) if is_skills \
		else AbilityCatalog.spells_for(current_cat)
	var group := ButtonGroup.new()
	var last_state: int = -1
	for entry: AbilityCatalog.Entry in entries:
		if entry.state != last_state:
			last_state = entry.state
			var count: int = entries.filter(func(e: AbilityCatalog.Entry) -> bool: return e.state == entry.state).size()
			_add_label("%s (%d)" % [_state_title(entry.state), count], _state_color(entry.state))
		_add_row(entry, group)

	if entries.is_empty():
		var cls: String = AbilityRules.class_name_of(current_cat)
		_add_label("%s can't learn any %s." % ["A " + cls if not cls.is_empty() else "This character", "skills" if is_skills else "spells"],
			ShardsMenuStyle.COLOR_MUTED)
		_select(null)
	else:
		_select(entries[0])


func _add_row(entry: AbilityCatalog.Entry, group: ButtonGroup) -> void:
	var details: String = AbilityRow.description_of(entry.ability) if entry.state == AbilityCatalog.State.KNOWN else entry.requirement
	var row: AbilityRow = AbilityRow.create(entry.ability, { "details": details, "toggle": true, "button_group": group })
	if entry.state == AbilityCatalog.State.READY:
		row.set_details(details, COLOR_READY)
	elif entry.state == AbilityCatalog.State.LATER:
		row.set_unavailable(details)
	if MobileUI.is_wanted():
		row.set_ui_scale(TOUCH_ROW_SCALE)
	row.set_selected(group.get_pressed_button() == null and list_container.get_child_count() == 1)
	row.pressed.connect(
		func() -> void:
			AudioManager.play_button_press()
			_select(entry),
	)
	list_container.add_child(row)


func _state_title(state: AbilityCatalog.State) -> String:
	match state:
		AbilityCatalog.State.KNOWN:
			return "LEARNED"
		AbilityCatalog.State.READY:
			return "CAN LEARN NOW"
		_:
			return "LATER"


func _state_color(state: AbilityCatalog.State) -> Color:
	match state:
		AbilityCatalog.State.KNOWN:
			return COLOR_KNOWN
		AbilityCatalog.State.READY:
			return COLOR_READY
		_:
			return COLOR_LATER


func _add_label(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ShardsMenuStyle.style_title(label, 14)
	label.add_theme_color_override("font_color", color)
	list_container.add_child(label)


# ------------------------------------------------------------------------------
# Detail (same facts as Ask Nine) + cast button
# ------------------------------------------------------------------------------
func _select(entry: AbilityCatalog.Entry) -> void:
	selected = entry
	detail_content.visible = entry != null
	cast_button.visible = entry != null
	_clear(detail_facts)
	if entry == null:
		return
	var page: NineCodexEntry = NineCodex.entry_for(entry.ability)
	detail_scroll.scroll_vertical = 0
	detail_icon.texture = page.icon
	detail_title.text = page.title
	detail_requirement.text = entry.requirement.to_upper()
	detail_requirement.add_theme_color_override("font_color", _state_color(entry.state))
	detail_body.text = page.body
	for fact: Dictionary in page.facts:
		detail_facts.add_child(ShardsMenuStyle.fact_row(str(fact["label"]), str(fact["value"])))
	if MobileUI.is_wanted():
		MobileUI.scale_fonts(detail_facts, TOUCH_FONT_SCALE)
	_refresh_cast_button()


## "" when the selected ability can be used right now, else the reason shown on the button.
func cast_blocker() -> String:
	if selected == null:
		return "NOTHING SELECTED"
	if selected.state != AbilityCatalog.State.KNOWN:
		return "NOT LEARNED YET"
	var ability: Resource = selected.ability
	if ability is SkillData and (ability as SkillData).skill_type == SkillData.SkillType.PASSIVE:
		return "PASSIVE, ALWAYS ON"
	if not AbilityRules.can_use(current_cat, ability):
		return "LEVEL TOO LOW"
	if not AbilityRules.is_field_usable(ability):
		return "COMBAT ONLY"
	if current_cat.current_hp <= 0:
		return "INCAPACITATED"
	var cost: int = AbilityRow.cost_of(ability)
	if current_cat.current_energy < cost:
		return "NOT ENOUGH MANA (%d / %d)" % [current_cat.current_energy, cost]
	return ""


func _refresh_cast_button() -> void:
	if selected == null:
		return
	var blocker: String = cast_blocker()
	cast_button.disabled = not blocker.is_empty()
	if not blocker.is_empty():
		cast_button.text = blocker
	else:
		cast_button.text = "CAST" if selected.ability is SpellData else "USE"


## Opens the same cast menu as clicking the ability on the character sheet.
func _on_cast_pressed() -> void:
	if not cast_blocker().is_empty():
		return
	AudioManager.play_button_press()
	SignalBus.popup_requested.emit(&"ABILITY_INFO", { "resource": selected.ability, "character": current_cat })


func _on_mana_changed(_slot: int, _current: int, _maximum: int) -> void:
	_refresh_cast_button()


func _clear(parent: Node) -> void:
	for child: Node in parent.get_children():
		child.free()
