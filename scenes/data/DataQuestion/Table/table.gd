extends VBoxContainer

## Two mirrored grids: "Writable" holds the cell texts, "Editable" has a toggle per cell
## marking it open (the quiz asks for it). Data is columns of {"text", "is_open"}.

@export var cell_scene: PackedScene
@export var button_scene: PackedScene

func text_columns() -> Array:
	return $Writable/Table/Base/Rows.get_children().filter(func (column): return !column.is_queued_for_deletion())

func button_columns() -> Array:
	return $Editable/Table/Base/Rows.get_children().filter(func (column): return !column.is_queued_for_deletion())

func live(column: Node) -> Array:
	return column.get_children().filter(func (cell): return !cell.is_queued_for_deletion())

func column_count() -> int:
	return text_columns().size()

func row_count() -> int:
	return live(text_columns()[0]).size()

func _ready() -> void:
	for column in button_columns():
		for button in live(column): hook_button(button)

func hook_button(button: Button) -> void:
	if !button.pressed_cell.is_connected(flip_openness):
		button.pressed_cell.connect(flip_openness)

func make_column(template: Node) -> Node:
	var column = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	column.name = template.name
	return column

func _on_add_column_pressed() -> void:
	var rows = row_count()
	var text_column = make_column(text_columns()[0])
	$Writable/Table/Base/Rows.add_child(text_column, true)
	var button_column = make_column(button_columns()[0])
	$Editable/Table/Base/Rows.add_child(button_column, true)
	for r in rows:
		text_column.add_child(cell_scene.instantiate())
		var button = button_scene.instantiate()
		button_column.add_child(button)
		hook_button(button)

func _on_delete_column_pressed() -> void:
	if column_count() > 1:
		text_columns()[-1].queue_free()
		button_columns()[-1].queue_free()

func _on_add_row_pressed() -> void:
	for column in text_columns():
		column.add_child(cell_scene.instantiate())
	for column in button_columns():
		var button = button_scene.instantiate()
		column.add_child(button)
		hook_button(button)

func _on_delete_row_pressed() -> void:
	if row_count() > 1:
		for column in text_columns(): live(column)[-1].queue_free()
		for column in button_columns(): live(column)[-1].queue_free()

func flip_openness(x: int, y: int) -> void:
	$Writable/Table/Base/Rows.get_child(x).get_child(y).flip_open()

func fetch():
	return text_columns().map(func (column):
		return live(column).map(func (cell): return {"text": cell.text, "is_open": cell.is_open})
	)

func reset() -> void:
	replicate([[{"text": "", "is_open": false}]])

func replicate(columns: Array) -> void:
	if columns.is_empty() || Array(columns[0]).is_empty():
		columns = [[{"text": "", "is_open": false}]]
	# Drop everything but the first column's first cell, then grow to size.
	for holder in [$Writable/Table/Base/Rows, $Editable/Table/Base/Rows]:
		for c in range(holder.get_child_count() - 1, 0, -1):
			var column = holder.get_child(c)
			holder.remove_child(column)
			column.queue_free()
		var first = holder.get_child(0)
		for r in range(first.get_child_count() - 1, 0, -1):
			var cell = first.get_child(r)
			first.remove_child(cell)
			cell.queue_free()
	for c in range(1, columns.size()): _on_add_column_pressed()
	for r in range(1, Array(columns[0]).size()): _on_add_row_pressed()
	var texts = text_columns()
	var buttons = button_columns()
	for c in columns.size():
		for r in Array(columns[c]).size():
			var data = columns[c][r]
			var cell = texts[c].get_child(r)
			cell.text = str(data.get("text", ""))
			cell.set_openness(data.get("is_open", false))
			buttons[c].get_child(r).set_pressed_no_signal(data.get("is_open", false))
