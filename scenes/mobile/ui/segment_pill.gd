extends Panel

## The white thumb of an iOS segmented control. It sits behind a row of toggle buttons (one
## ButtonGroup) and springs over to whichever is pressed.

@export var buttons_path: NodePath
var buttons: Control
var tween: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons = get_node_or_null(buttons_path)
	if buttons == null: return
	for button in buttons.get_children():
		if button is BaseButton: button.toggled.connect(func (on: bool): if on: follow(true))
	buttons.resized.connect(func (): follow(false))
	await get_tree().process_frame
	await get_tree().process_frame
	follow(false)

func pressed_button() -> Control:
	for button in buttons.get_children():
		if button is BaseButton && button.button_pressed: return button
	return null

func follow(animated: bool) -> void:
	var button = pressed_button()
	if button == null:
		hide()
		return
	show()
	var parent_origin = (get_parent() as CanvasItem).get_global_transform().origin if get_parent() is CanvasItem else Vector2.ZERO
	var target_position = button.global_position - parent_origin
	if tween != null: tween.kill()
	if !animated:
		position = target_position
		size = button.size
		return
	Motion.haptic(5)
	tween = create_tween().set_parallel().set_trans(Motion.SPRING).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "position", target_position, 0.5)
	tween.tween_property(self, "size", button.size, 0.5)
