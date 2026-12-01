extends HBoxContainer

func _on_delete_row_pressed() -> void:
	if get_parent().get_children().filter(func (row): return !row.is_queued_for_deletion()).size() > 1:
		queue_free()

func fetch() -> Dictionary:
	return {"a": $Cell.fetch(), "b": $Cell2.fetch(), "order": get_index()}

func set_texts(a: Array, b: Array) -> void:
	$Cell.set_texts(a)
	$Cell2.set_texts(b)
