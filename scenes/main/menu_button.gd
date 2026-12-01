extends MarginContainer

signal pressed

## One click acts. Moving the mouse over it focuses it (so does the keyboard); the mouse only
## takes focus when it actually moves, so typing elsewhere isn't interrupted by a still cursor.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion && event.relative != Vector2.ZERO && !has_focus():
		grab_focus()
	elif event is InputEventMouseButton && event.pressed && event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		grab_focus()
		pressed.emit()
	elif event.is_action_pressed("ui_accept") && has_focus():
		accept_event()
		pressed.emit()

func _on_mouse_entered() -> void:
	pass

func _on_focus_entered() -> void:
	$Anims.play("focused")
	$Texts/Label/Icon.show()
	$Texts/MDesc.show()

func _on_focus_exited() -> void:
	$Anims.play("RESET")
	$Texts/Label/Icon.hide()
	$Texts/MDesc.hide()

func _on_anims_animation_finished(anim_name: StringName) -> void:
	if anim_name == "focused":
		$Anims.play("focused")
