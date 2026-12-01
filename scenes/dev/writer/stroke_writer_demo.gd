extends Control
## Standalone showcase for the stroke-by-stroke handwriting field (run with F6).

func _ready() -> void:
	$Center/Box/Field.submitted.connect(_on_submitted)
	$Center/Box/Options/Sound.toggled.connect(func(on): $Center/Box/Field.scratch_sound = on)
	$Center/Box/Options/Wobble.toggled.connect(_on_wobble)
	$Center/Box/Options/Clear.pressed.connect(_on_clear)
	$Center/Box/Field.focus()

func _on_submitted(text: String) -> void:
	$Center/Box/Result.text = "Submitted: \"%s\"" % text

## Re-lays out what's written with or without the per-letter wobble.
func _on_wobble(on: bool) -> void:
	var field = $Center/Box/Field
	field.jitter = 1.0 if on else 0.0
	field.build(field.previous)
	field.focus()

func _on_clear() -> void:
	$Center/Box/Field.clear()
	$Center/Box/Result.text = ""
	$Center/Box/Field.focus()
