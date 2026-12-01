extends Panel

var subject_id:= 6

signal pressed(id: int)
signal focused(id: int)
signal hovered(id: int)
signal unhovered

func _ready() -> void:
	set_title(Main.data.get_subject(subject_id).title)
	mouse_exited.connect(func (): unhovered.emit())

## First click selects (focus), a click on the selected one starts it. Arrows move the
## selection, Enter starts it. Hovering only previews the title.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton && event.pressed && event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if has_focus(): _on_pressed()
		else: grab_focus()
	elif event.is_action_pressed("ui_accept") && has_focus():
		accept_event()
		_on_pressed()


func _on_focus_entered() -> void:
	$Focus.show()
	focused.emit(subject_id)

func _on_focus_exited() -> void:
	$Focus.hide()

func _on_mouse_entered() -> void:
	hovered.emit(subject_id)

func _on_pressed() -> void:
	pressed.emit(subject_id)

func set_title(from: String) -> void:
	Array(from.split(" ")).map(func (part: String): 
		$Label.text += part[0]
	)
