# res://world/clues/ClueText.gd
class_name ClueText
extends RefCounted
## Pure, static text generators for environmental clues. No scene or autoload access, so they are
## trivially unit-testable (tests/world/test_clue_text.gd). All randomness comes from a caller-supplied
## integer seed, so the same puzzle_id always yields the same wording.

const ORDINALS: PackedStringArray = [
	"first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth",
]

const SINGLE_TEMPLATES: PackedStringArray = [
	"The {ord} {noun} is {d}.",
	"Etched here: the {ord} {noun} reads {d}.",
	"Remember this. The {ord} {noun} is {d}.",
	"A faint carving says the {ord} {noun} is {d}.",
]

const MULTI_TEMPLATES: PackedStringArray = [
	"{list}.",
	"Etched here: {list}.",
	"Remember this. {list}.",
]

## Riddle tiers per dice kind, vague -> explicit. Each tier has interchangeable phrasings.
const DICE_TIERS: Dictionary = {
	&"petals_rose": [
		["The name of the game is important.", "Names are never idle. Heed the name of this game."],
		["Only what blooms around the heart of a flower counts.", "Count what surrounds, never what sits at the centre."],
		["A die with no centre pip has no petals to give.", "Only the odd faces keep a centre, and only they bear petals."],
		["A three has two petals about its centre, a five has four. The answer is always even.", "Around a lone centre pip, a three offers two petals and a five offers four."],
	],
	&"polar_bears": [
		["Bears only gather where there is a hole.", "A bear is never found far from a hole in the ice."],
		["Not every face welcomes a bear.", "Some faces are barren ice, and no bear walks there."],
		["Study the pips for the gaps they leave, not for the pips themselves.", "Look at the shape of each mark, and at what it encloses."],
	],
	&"opposite_sum": [
		["Turn the dice over in your mind. What lies beneath matters.", "The face you cannot see is the one that speaks."],
		["Opposite faces are partners, and partners are always balanced.", "Every face has a twin on the far side."],
		["On an honest die, the face and its twin together make seven.", "Seven is the sum of any face and the one opposite it."],
	],
}


static func ordinal(index: int) -> String:
	if index >= 0 and index < ORDINALS.size():
		return ORDINALS[index]
	return "%dth" % (index + 1)


## Which PIN positions (0-based) each of `parts` fragments carries. Every position appears exactly once;
## the shuffle is seeded. `parts` is clamped to 1..digit_count. Each inner array is sorted ascending.
static func assign_positions(digit_count: int, parts: int, seed_value: int) -> Array[PackedInt32Array]:
	var result: Array[PackedInt32Array] = []
	if digit_count <= 0:
		return result
	var n: int = clampi(parts, 1, digit_count)
	for i: int in n:
		result.append(PackedInt32Array())
	var order: Array[int] = []
	for p: int in digit_count:
		order.append(p)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# Fisher-Yates with our own rng so the result does not depend on Array.shuffle's global rng.
	for i: int in range(order.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp
	for k: int in order.size():
		result[k % n].append(order[k])
	for part: PackedInt32Array in result:
		part.sort()
	return result


## Splits a PIN into `parts` clue sentences ("The second rune is 7."). Returns one string per fragment
## (fewer than `parts` when the PIN has fewer digits).
static func fragment_pin(digits: Array, parts: int, seed_value: int, noun: String = "rune") -> Array[String]:
	var out: Array[String] = []
	var groups: Array[PackedInt32Array] = assign_positions(digits.size(), parts, seed_value)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x5F3759DF
	for group: PackedInt32Array in groups:
		if group.size() == 1:
			var tpl: String = SINGLE_TEMPLATES[rng.randi_range(0, SINGLE_TEMPLATES.size() - 1)]
			out.append(tpl.format({"ord": ordinal(group[0]), "noun": noun, "d": str(digits[group[0]])}))
		else:
			var bits: PackedStringArray = []
			for idx: int in group:
				bits.append("the %s %s is %s" % [ordinal(idx), noun, str(digits[idx])])
			var list_text: String = _join_and(bits)
			list_text = list_text.substr(0, 1).to_upper() + list_text.substr(1)
			var mtpl: String = MULTI_TEMPLATES[rng.randi_range(0, MULTI_TEMPLATES.size() - 1)]
			out.append(mtpl.format({"list": list_text}))
	return out


## Convenience: the digits of a PIN string ("4172" -> [4,1,7,2]); non-digits are ignored.
static func digits_from_string(code: String) -> Array[int]:
	var out: Array[int] = []
	for i: int in code.length():
		var c: String = code.substr(i, 1)
		if c.is_valid_int():
			out.append(c.to_int())
	return out


## Riddle-style hints for a dice puzzle, ordered vague -> explicit. Template tiers for `kind` are mixed
## with the puzzle's own `base_hints` (the first half of the template tiers, then the puzzle hints, then
## the remaining tiers). Duplicates are dropped. `count` <= 0 returns everything, otherwise at most
## `count` entries. Kinds without templates (e.g. &"pin") return only base_hints.
static func dice_hints(kind: StringName, facts: Dictionary, base_hints: Array, seed_value: int, count: int = 0) -> Array[String]:
	var tiers: Array = DICE_TIERS.get(kind, []) as Array
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var chosen: Array[String] = []
	for tier: Variant in tiers:
		var options: Array = tier as Array
		chosen.append(str(options[rng.randi_range(0, options.size() - 1)]))
	var dice: Array = facts.get("dice", []) as Array
	if kind == &"opposite_sum" and not dice.is_empty():
		chosen.insert(0, "%d dice lie before you, and each hides a face." % dice.size())
	var half: int = ceili(chosen.size() / 2.0)
	var merged: Array[String] = []
	for i: int in half:
		_add_unique(merged, chosen[i])
	for h: Variant in base_hints:
		_add_unique(merged, str(h))
	for i: int in range(half, chosen.size()):
		_add_unique(merged, chosen[i])
	if count > 0 and merged.size() > count:
		merged.resize(count)
	return merged


const NUMBER_WORDS: PackedStringArray = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

## Wordplay answers per digit (cat / dungeon flavoured). Each reads "<phrase>" and means the digit.
const DIGIT_WORDPLAY: Array = [
	["the hollow inside a ring", "what a bottomless pit holds of floor"],
	["the sun in the sky, or the moon", "the number of tails on a cat"],
	["a cat's ears", "the eyes of a cat"],
	["the sides of a triangle", "the blind mice"],
	["a cat's paws", "the legs of a chair"],
	["the toes on a cat's forepaw", "the points of a star"],
	["the faces of a die", "the legs of an insect"],
	["the days of the week", "the seas of the old maps"],
	["the legs of a spider", "a die's corners"],
	["the lives of a cat", "a cat's lives, all told"],
]

const RUIN_ALIASES: Dictionary = {
	"block": &"cube", "cube": &"cube", "column": &"column", "pillar": &"column",
	"obelisk": &"obelisk", "ring": &"ring",
}


## "block" / "cube" -> &"cube", "pillar" -> &"column"... Returns &"" for unknown names.
static func normalize_ruin_kind(kind_name: String) -> StringName:
	return RUIN_ALIASES.get(kind_name.strip_edges().to_lower(), &"") as StringName


## How many stones of each kind a PIN asks for: digit i applies to kind_order[i]; digit 0 = none.
## Returns {StringName kind: int count}. Unknown kind names are skipped.
static func ruin_counts(digits: Array, kind_order: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for i: int in mini(digits.size(), kind_order.size()):
		var kind: StringName = normalize_ruin_kind(kind_order[i])
		if kind != &"":
			out[kind] = int(digits[i])
	return out


## Inscription for the counting plaque.
static func ruin_inscription(kind_order: PackedStringArray) -> String:
	var plural: PackedStringArray = []
	for k: String in kind_order:
		var kind: StringName = normalize_ruin_kind(k)
		plural.append(String(kind) + "s")
	return "Count what remains in stone.\nSet them down in this order: %s." % ", ".join(plural)


## Splits `count` items into `parts` consecutive chunks (sizes differ by at most one, larger first).
static func split_contiguous(count: int, parts: int) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	if count <= 0:
		return out
	var n: int = clampi(parts, 1, count)
	var base: int = floori(float(count) / n)
	var extra: int = count % n
	var cursor: int = 0
	for i: int in n:
		var size: int = base + (1 if i < extra else 0)
		var chunk := PackedInt32Array()
		for j: int in size:
			chunk.append(cursor + j)
		cursor += size
		out.append(chunk)
	return out


## Carved-stone phrasing: consecutive digits per stone, e.g. "Carved into the stone: the first two runes: 42."
static func fragment_pin_carved(digits: Array, parts: int, seed_value: int, noun: String = "rune") -> Array[String]:
	var out: Array[String] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x1234ABCD
	var prefixes: PackedStringArray = ["Carved into the stone:", "Scratched on the underside:", "Worn letters read:"]
	for chunk: PackedInt32Array in split_contiguous(digits.size(), parts):
		var prefix: String = prefixes[rng.randi_range(0, prefixes.size() - 1)]
		var shown: String = ""
		for idx: int in chunk:
			shown += str(digits[idx])
		var what: String
		if chunk.size() == 1:
			what = "the %s %s" % [ordinal(chunk[0]), noun]
		elif chunk[0] == 0:
			what = "the first %s %ss" % [NUMBER_WORDS[chunk.size()] if chunk.size() < NUMBER_WORDS.size() else str(chunk.size()), noun]
		else:
			what = "the %s through %s %ss" % [ordinal(chunk[0]), ordinal(chunk[chunk.size() - 1]), noun]
		out.append("%s %s: %s" % [prefix, what, shown])
	return out


## One riddle whose answer is `digit`. Returns {"text": String, "value": int, "kind": "arithmetic"|"wordplay"}.
## For arithmetic riddles "operands" ([a, b]) and "op" ("+", "-", "*") are included so callers can verify.
static func digit_riddle(digit: int, seed_value: int) -> Dictionary:
	var d: int = clampi(digit, 0, 9)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if rng.randi_range(0, 2) == 0:
		var options: Array = DIGIT_WORDPLAY[d] as Array
		var phrase: String = str(options[rng.randi_range(0, options.size() - 1)])
		return {"text": "Count %s." % phrase, "value": d, "kind": "wordplay"}
	var ops: Array[String] = ["+", "-"]
	if d > 0:
		ops.append("*")
	var op: String = ops[rng.randi_range(0, ops.size() - 1)]
	var a: int
	var b: int
	var text: String
	match op:
		"+":
			a = rng.randi_range(0, d)
			b = d - a
			text = "%s and %s together" % [NUMBER_WORDS[a], NUMBER_WORDS[b]]
		"-":
			b = rng.randi_range(1, 9)
			a = d + b
			text = "%s, with %s taken away" % [NUMBER_WORDS[a] if a < NUMBER_WORDS.size() else str(a), NUMBER_WORDS[b]]
		_:
			var factors: Array[int] = []
			for f: int in range(1, d + 1):
				if d % f == 0:
					factors.append(f)
			a = factors[rng.randi_range(0, factors.size() - 1)]
			b = floori(float(d) / a)
			text = "%s times %s" % [NUMBER_WORDS[a], NUMBER_WORDS[b]]
	return {"text": "What is %s?" % text, "value": d, "kind": "arithmetic", "operands": [a, b], "op": op}


## Riddle block for a whole PIN: one line per digit, in order, seeded. The answers read out the PIN.
static func pin_riddle(digits: Array, seed_value: int, noun: String = "rune") -> String:
	var lines: PackedStringArray = ["Speak the answers in order, and the door will hear you."]
	for i: int in digits.size():
		var r: Dictionary = digit_riddle(int(digits[i]), seed_value + i * 7919)
		lines.append("The %s %s: %s" % [ordinal(i), noun, str(r["text"])])
	return "\n".join(lines)


## Stable per-puzzle seed. String.hash() is deterministic across runs and platforms.
static func seed_for(puzzle_id: String, salt: String = "") -> int:
	return ("%s|%s" % [salt, puzzle_id]).hash()


static func _add_unique(list: Array[String], text: String) -> void:
	if not text.is_empty() and not list.has(text):
		list.append(text)


static func _join_and(bits: PackedStringArray) -> String:
	if bits.size() <= 1:
		return "".join(bits)
	if bits.size() == 2:
		return "%s, and %s" % [bits[0], bits[1]]
	return "%s, and %s" % [", ".join(bits.slice(0, bits.size() - 1)), bits[bits.size() - 1]]
