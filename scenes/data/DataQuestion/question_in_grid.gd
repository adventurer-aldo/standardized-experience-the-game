extends VBoxContainer

signal parent_pressed(id: int)
signal edit_pressed(id: int)
signal delete_pressed(id: int)
signal reset_pressed(id: int)

var id:= 0

func _ready() -> void:
	set_id(id)
	$Buttons/Parent.toggle_mode = true

## Pressed while this question is a parent of the one being created/edited.
func set_is_parent(on: bool) -> void:
	$Buttons/Parent.set_pressed_no_signal(on)
	$Buttons/Parent.text = "Parent ✓" if on else "Parent"

## Look of the question's level (see LevelStyle).
func set_difficulty(level: int) -> void:
	LevelStyle.apply(self, level)
	var regal = get_node_or_null("Regal")
	if regal != null: regal.tier = level

## Shown until the question file has loaded.
func set_placeholder() -> void:
	set_text("…")
	$Buttons/Level.text = "Lv. …"

func get_text() -> String:
	return $MainText.text

func set_text(to: String):
	$MainText.text = to

func set_id(to: int):
	id = to
	$Buttons/ID.text = str(to)

func set_level(to: int) -> void:
	$Buttons/Level.text = "Lv. " + str(to)
	# Its ornaments grow with its experience (see RegalFrame).
	var regal = get_node_or_null("Regal")
	if regal != null: regal.experience = to

func _on_parent_pressed() -> void:
	parent_pressed.emit(id)

func _on_delete_pressed() -> void:
	delete_pressed.emit(id)
	queue_free()

func _on_edit_pressed() -> void:
	edit_pressed.emit(id)

func _on_reset_pressed() -> void:
	reset_pressed.emit(id)
