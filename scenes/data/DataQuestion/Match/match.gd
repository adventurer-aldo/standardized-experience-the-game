extends HBoxContainer

## Two columns: row by row, the A text matches the B text beside it.
## In a quiz, B is shuffled (and A too with the Shuffle parameter).

@export var match_row_scene: PackedScene

func rows() -> Array:
	return $Rows.get_children().filter(func (row): return !row.is_queued_for_deletion())

func _on_add_row_pressed() -> void:
	$Rows.add_child(match_row_scene.instantiate())

func fetch() -> Dictionary:
	var match_a = {}
	var match_b = {}
	var list = rows()
	for i in list.size():
		var fetched = list[i].fetch()
		match_a[i] = fetched["a"]
		match_b[i] = fetched["b"]
	return {"a": match_a, "b": match_b}

func reset() -> void:
	replicate({}, {})

func replicate(match_a: Dictionary, match_b: Dictionary) -> void:
	for row in $Rows.get_children():
		$Rows.remove_child(row)
		row.queue_free()
	var keys = match_a.keys()
	keys.sort_custom(func (x, y): return int(x) < int(y))
	for key in keys:
		var row = match_row_scene.instantiate()
		$Rows.add_child(row)
		var b = match_b.get(key, match_b.get(str(key), match_b.get(int(key), [""])))
		row.set_texts(Array(match_a[key]), Array(b))
	if keys.is_empty(): _on_add_row_pressed()
