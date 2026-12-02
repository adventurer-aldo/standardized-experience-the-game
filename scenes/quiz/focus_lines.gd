extends ColorRect

## Might: manga focus lines rushing toward the center while the might track plays.
##   $FocusLines.set_shown(true)

const FADE = 0.35
var shown:= false
var tween: Tween

func _ready() -> void:
	set_intensity(0.0)
	hide()

func set_shown(on: bool) -> void:
	if on == shown: return
	shown = on
	if tween != null: tween.kill()
	if on: show()
	tween = create_tween()
	tween.tween_method(set_intensity, get_intensity(), 1.0 if on else 0.0, FADE)
	if !on: tween.tween_callback(hide)

## Straight to hidden, no fade.
func reset() -> void:
	if tween != null: tween.kill()
	shown = false
	set_intensity(0.0)
	hide()

func set_intensity(value: float) -> void:
	(material as ShaderMaterial).set_shader_parameter("intensity", value)

func get_intensity() -> float:
	return (material as ShaderMaterial).get_shader_parameter("intensity")
