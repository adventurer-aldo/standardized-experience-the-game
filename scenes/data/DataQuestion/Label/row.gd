extends HBoxContainer

signal delete_pressed(index)
signal select_pressed(index)

@export var alt_scene: PackedScene

func _on_delete_pressed() -> void:
	delete_pressed.emit(get_index())
	queue_free()

func _on_select_pressed() -> void:
	select_pressed.emit(get_index())

func _on_add_alt_pressed() -> void:
	add_alt("")

func add_alt(text: String) -> void:
	var alt = alt_scene.instantiate()
	$Texts/Alts.add_child(alt)
	alt.get_node("MainText").text = text

func fetch() -> Array:
	var alts = $Texts/Alts.get_children().map(func (child): return child.fetch())
	return [$Texts/MainText.text] + alts

func replicate(array) -> void:
	$Texts/MainText.text = str(array[0]) if array.size() > 0 else ""
	for alt in $Texts/Alts.get_children(): alt.queue_free()
	for i in range(1, array.size()): add_alt(str(array[i]))

func get_focus() -> void:
	(func (): if is_inside_tree(): $Texts/MainText.grab_focus()).call_deferred()

func set_repeatable(on: bool) -> void:
	$EveryClick.button_pressed = on

func is_repeatable() -> bool:
	return $EveryClick.button_pressed

## Number badge in the area's color; outlined while it is the one being drawn.
func set_number(number: int, color: Color, selected: bool) -> void:
	$Select.text = str(number)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(color, 0.9)
	style.set_corner_radius_all(8)
	style.border_color = Color.BLACK
	style.set_border_width_all(3 if selected else 0)
	for state in ["normal", "hover", "pressed", "focus"]:
		$Select.add_theme_stylebox_override(state, style)
