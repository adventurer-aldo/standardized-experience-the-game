extends Control
## Standalone showcase for the handwriting field (run this scene with F6).

func _ready() -> void:
	$Center/Box/Field.submitted.connect(_on_submitted)
	$Center/Box/Options/Raw.toggled.connect(func(on): $Center/Box/Field.show_raw = on)
	$Center/Box/Options/Sound.toggled.connect(func(on): $Center/Box/Field.scratch_sound = on)
	$Center/Box/Options/Clear.pressed.connect(_on_clear)
	$Center/Box/Field.focus()

func _on_submitted(text: String) -> void:
	$Center/Box/Result.text = "Submitted: \"%s\"" % text

func _on_clear() -> void:
	$Center/Box/Field.clear()
	$Center/Box/Result.text = ""
	$Center/Box/Field.focus()
