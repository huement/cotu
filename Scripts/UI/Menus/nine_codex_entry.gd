# res://Scripts/UI/Menus/nine_codex_entry.gd
class_name NineCodexEntry
extends RefCounted
## One row in the Ask Nine codex. Every tab (spells, skills, stats, status, and later the bestiary)
## uses this same shape: a one-line list blurb plus the facts shown in the detail pane.

var id: String = ""
var title: String = ""
## Second line of the list row. Kept to one sentence; the row ellipsizes it.
var summary: String = ""
var icon: Texture2D = null
## Letters drawn in the icon slot when there is no texture (the stat abbreviations).
var mark: String = ""
## Full description under the title in the detail pane.
var body: String = ""
## Ordered "label" / "value" pairs. Label is a short heading, value may wrap.
var facts: Array[Dictionary] = []


static func make(entry_id: String, entry_title: String, entry_summary: String) -> NineCodexEntry:
	var entry := NineCodexEntry.new()
	entry.id = entry_id
	entry.title = entry_title
	entry.summary = entry_summary.strip_edges().replace("\n", " ")
	entry.body = entry.summary
	entry.facts = []
	return entry
