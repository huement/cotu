extends SceneTree

const Book = preload("res://Scripts/Resources/RecipeBook.gd")
const OUTPUT: String = "res://Data/Recipes.tres"

func _initialize() -> void:
	var book: Book = Book.new()
	var csv: FileAccess = FileAccess.open("res://Data/recipes.csv", FileAccess.READ)
	if csv == null:
		quit(1)
		return
	csv.get_csv_line()
	while not csv.eof_reached():
		var row: PackedStringArray = csv.get_csv_line()
		if row.size() == 1 and row[0].is_empty():
			continue
		if not _add_recipe(book, row):
			push_error("Invalid or duplicate recipe or item: " + str(row))
			quit(1)
			return
	if book.recipes.is_empty() or ResourceSaver.save(book, OUTPUT) != OK:
		quit(1)
		return
	print("Compiled %d recipes" % book.recipes.size())
	quit()

func _add_recipe(book: Book, row: PackedStringArray) -> bool:
	if row.size() != 9:
		return false
	var output: ItemData = _item(row[0])
	if output == null or book.recipes.has(output):
		return false
	var costs: Dictionary[ItemData, int] = {}
	for i: int in range(1, 9, 2):
		var count: String = row[i + 1].strip_edges()
		if row[i].strip_edges().is_empty() and count.is_empty():
			continue
		var input: ItemData = _item(row[i])
		if input == null or costs.has(input) or not count.is_valid_int() or int(count) <= 0:
			return false
		costs[input] = int(count)
	book.recipes[output] = costs
	return not costs.is_empty()

func _item(raw: String) -> ItemData:
	var id: String = raw.strip_edges()
	for folder: String in ["Loot", "Consumables", "Equipment", "Misc"]:
		var path: String = "res://Data/Items/%s/%s.tres" % [folder, id.to_pascal_case()]
		if ResourceLoader.exists(path):
			var item: ItemData = load(path) as ItemData
			if item != null and item.item_id == id and item.quantity == 1:
				return item
	return null
