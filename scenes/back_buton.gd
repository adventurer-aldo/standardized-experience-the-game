extends Button


func _on_mouse_entered() -> void:
	grab_focus()

func _on_pressed() -> void:
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("main")
