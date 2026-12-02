extends Node

## Child of any Control: it sinks while pressed and springs back on release, with a haptic tick,
## like UIKit buttons and cards. Works for Buttons (button_down/up) and plain Controls (input).

@export var pressed_scale:= Motion.PRESS_SCALE
@export var haptics:= true
## Where touches come from, when not the parent itself (a card that lets a TapCatcher take them).
@export var input_path: NodePath

var target: Control
var down:= false
var tween: Tween

func _ready() -> void:
	target = get_parent() as Control
	if target == null: return
	var source = get_node_or_null(input_path) as Control if !input_path.is_empty() else target
	if source is BaseButton:
		source.button_down.connect(set_down.bind(true))
		source.button_up.connect(set_down.bind(false))
	elif source != null:
		source.gui_input.connect(on_input)
	if source != null: source.mouse_exited.connect(func (): if down: set_down(false))

func on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		set_down(event.pressed)
	elif event is InputEventScreenTouch:
		set_down(event.pressed)
	elif event is InputEventMouseMotion && down && event.relative.length() > 10.0:
		# A drag (scrolling a list) isn't a press.
		set_down(false)

func set_down(on: bool) -> void:
	if on == down: return
	down = on
	if tween != null: tween.kill()
	tween = Motion.press(target, on, pressed_scale)
	if on && haptics: Motion.haptic()
