## Answers (or choices) of the question editor. A row box on desktop; on phones a column with
## an "Add answer" row under the answers.
extends BoxContainer

signal row_count_changed

@export var row_scene: PackedScene
@export var start_with_row_included:= true
@export var choice_mode:= false
@export var true_veracity:= false
var is_order_enabled:= false

func _ready() -> void:
	if start_with_row_included: _on_add_answer_pressed()
	$Rows.child_order_changed.connect(func ():
		if !is_inside_tree(): return
		row_count_changed.emit()
		refresh_rows.call_deferred())

## A lone answer can't be removed: its minus goes away until there's a second one.
func refresh_rows() -> void:
	for row in $Rows.get_children():
		if row.has_method("should_delete_hide"): row.should_delete_hide()

func row_count() -> int:
	return $Rows.get_children().filter(func (row): return !row.is_queued_for_deletion()).size()

func _on_row_delete_pressed() -> void:
	row_count_changed.emit()

func _on_add_answer_pressed() -> void:
	var new_row = row_scene.instantiate()
	if !true_veracity && choice_mode: new_row.to_decoy()
	if is_order_enabled: new_row.show_order()
	$Rows.add_child(new_row)
	if UI.IOS && is_visible_in_tree(): Motion.pop_in(new_row, 0.0, 0.96)
	new_row.get_focus()

func show_orders() -> void:
	$Rows.get_children().map(func (row): row.show_order())

func hide_orders() -> void:
	$Rows.get_children().map(func (row): row.hide_order())

func fetch(as_choices:= choice_mode, veracity:= true_veracity) -> Array:
	if as_choices:
		return $Rows.get_children().map(func (row): return row.fetch_entry(veracity))
	else:
		return $Rows.get_children().map(func (row): return row.fetch())

func reset(full:= false):
	$Rows.get_children().map(func (row):
		if row.get_index() != 0: row.queue_free()
		row.reset(full)
	)

func replicate(array: Array) -> void:
	if array.is_empty():
		reset(true)
		return
	var difference = array.size() - $Rows.get_child_count()
	if difference > 0:
		for i in range(difference):
			_on_add_answer_pressed()
	elif difference < 0:
		for i in range((difference) * -1):
			$Rows.get_child((i * -1) -1).queue_free()
	for i in range(array.size()):
		if array[i] is Dictionary: $Rows.get_child(i).replicate_entry(array[i])
		else: $Rows.get_child(i).replicate(Array(array[i]))
