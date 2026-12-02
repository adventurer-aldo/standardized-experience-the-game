extends HBoxContainer

signal delete_pressed(id: int)
## The id was clicked: show that question in the list.
signal id_pressed(id: int)

var id: int

func _ready() -> void:
	$ID.text = str(id)

func _on_delete_pressed() -> void:
	delete_pressed.emit(id)
	queue_free()

func fetch() -> int:
	return int($ID.text)

func _on_id_pressed() -> void:
	id_pressed.emit(fetch())
