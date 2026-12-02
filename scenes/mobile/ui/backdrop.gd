extends Panel

## A card behind the rest of its container's children, for containers that can't draw one
## themselves (a VBoxContainer row). It covers the whole container, grown by `grow` on each side
## (left, top, right, bottom), and stays first so it's drawn behind.

@export var grow:= Vector4(22, 6, 22, 18)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	var box = get_parent() as Container
	if box == null: return
	box.sort_children.connect(cover)
	cover.call_deferred()

func cover() -> void:
	var box = get_parent() as Control
	position = Vector2(-grow.x, -grow.y)
	size = box.size + Vector2(grow.x + grow.z, grow.y + grow.w)
