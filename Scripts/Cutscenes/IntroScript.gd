class_name IntroScript
extends RefCounted
## Reads cutscenes/space/script.txt and works out when every line is typed.
##
## Format of the file:
##   plain text          a thought, shown as bare text over the stars
##   [NINE: TITLE]       everything below goes in the terminal, under that title ([ATTN: TITLE] works too)
##   blank line          next page
##   --------            closes the terminal
##   ---- START SCENE 2  a dashed line with the word SCENE in it cuts to the next scene

const TYPE_RATE: float = 30.0
## Extra time on each dot and line break, so "3 ... 2... 1..." counts down instead of rushing past.
const DOT_PAUSE: float = 0.14
const LINE_PAUSE: float = 0.45
const WORDS_PER_SECOND: float = 2.8
const SHORTEST_READ: float = 3.2
const BLOCK_GAP: float = 0.9


class Page:
	extends RefCounted
	var text: String = ""
	var start: float = 0.0
	## Last character is on screen.
	var typed: float = 0.0
	var end: float = 0.0
	## When each character appears, counted from `start`.
	var beats: PackedFloat32Array = []

	func characters_at(time: float) -> int:
		return beats.bsearch(time - start, false)


class Block:
	extends RefCounted
	## Terminal title; empty for a thought.
	var title: String = ""
	var pages: Array[Page] = []

	func is_terminal() -> bool:
		return not title.is_empty()

	func start() -> float:
		return pages[0].start

	func end() -> float:
		return pages[pages.size() - 1].end


## One Array[Block] per scene.
static func parse(source: String) -> Array[Array]:
	var scenes: Array[Array] = []
	var blocks: Array[Block] = []
	var block: Block = Block.new()
	var lines: PackedStringArray = []
	for raw: String in (source.replace("\r", "") + "\n--------SCENE").split("\n"):
		var line: String = raw.strip_edges()
		var is_header: bool = line.begins_with("[") and line.ends_with("]")
		var is_rule: bool = line.begins_with("----")
		if not (line.is_empty() or is_header or is_rule):
			lines.append(line)
			continue
		if not lines.is_empty():
			var page: Page = Page.new()
			page.text = "\n".join(lines)
			block.pages.append(page)
			lines.clear()
		if line.is_empty():
			continue
		if not block.pages.is_empty():
			blocks.append(block)
		block = Block.new()
		if is_header:
			block.title = _title(line)
		elif line.to_upper().contains("SCENE") and not blocks.is_empty():
			scenes.append(blocks)
			blocks = []
	return scenes


## "[NINE: SYSTEMS FAILING]" -> "SYSTEMS FAILING". Nine's portrait stands in for her name.
static func _title(line: String) -> String:
	var title: String = line.trim_prefix("[").trim_suffix("]").strip_edges()
	for speaker: String in ["NINE:", "ATTN:"]:
		if title.to_upper().begins_with(speaker):
			title = title.substr(speaker.length()).strip_edges()
	return title if not title.is_empty() else "NINE"


## Fills in the page times. Returns when the last page of the scene is done.
static func time_scene(blocks: Array[Block], first_page: float) -> float:
	var clock: float = first_page
	for block: Block in blocks:
		for page: Page in block.pages:
			page.beats.clear()
			var beat: float = 0.0
			for character: String in page.text:
				page.beats.append(beat)
				beat += 1.0 / TYPE_RATE
				if character == ".":
					beat += DOT_PAUSE
				elif character == "\n":
					beat += LINE_PAUSE
			page.start = clock
			page.typed = clock + beat
			var words: int = page.text.replace("\n", " ").split(" ", false).size()
			page.end = page.typed + maxf(SHORTEST_READ, words / WORDS_PER_SECOND)
			clock = page.end
		clock += BLOCK_GAP
	return clock - BLOCK_GAP
