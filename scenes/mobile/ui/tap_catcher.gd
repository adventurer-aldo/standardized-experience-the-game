extends Control

## A see-through layer over a card that turns a tap (finger down and up without dragging) into a
## call on the card, while letting drags fall through to the scroll list underneath, the way
## UITableView cells behave. The card itself should ignore the mouse so drags reach the list.
##   target: the card (default: parent). method: what a tap calls on it.

@export var target_path: NodePath = ^".."
@export var method: StringName = &"_on_pressed"
## Give the card keyboard focus first (its focus visuals and focus signals run).
@export var focus_first:= true
## Stop the tap here (for small controls inside a card, like a bookmark).
@export var swallow:= false
@export var slop:= 18.0

var start:= Vector2.ZERO
var tracking:= false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			tracking = true
			start = event.global_position
		elif tracking:
			tracking = false
			if event.global_position.distance_to(start) <= slop: tap()
		if swallow: accept_event()
	elif event is InputEventMouseMotion && tracking && event.global_position.distance_to(start) > slop:
		tracking = false

func tap() -> void:
	var target = get_node_or_null(target_path)
	if target == null: return
	Motion.haptic(6)
	if focus_first && target is Control && target.focus_mode != Control.FOCUS_NONE:
		target.grab_focus()
	if target.has_method(method): target.call(method)
