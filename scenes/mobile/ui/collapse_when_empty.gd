extends Node

## Hides its parent while it has nothing in it (besides this helper), and pops it in when
## something arrives. For slots a screen fills only sometimes, like the pop quiz.
## An optional placeholder shows in its place while it's empty.

@export var placeholder_path: NodePath

func _ready() -> void:
	var slot = get_parent() as Control
	if slot == null: return
	slot.child_entered_tree.connect(func (_c): refresh.call_deferred())
	slot.child_exiting_tree.connect(func (_c): refresh.call_deferred())
	refresh.call_deferred()

func refresh() -> void:
	var slot = get_parent() as Control
	if slot == null: return
	var filled = slot.get_children().any(func (c): return c is Control)
	var placeholder = get_node_or_null(placeholder_path) as CanvasItem
	if placeholder != null: placeholder.visible = !filled
	if filled && !slot.visible:
		slot.show()
		Motion.pop_in(slot, 0.25, 0.94)
	elif !filled:
		slot.hide()
