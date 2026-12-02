extends HBoxContainer

## Editor / Questions switch of the phone question editor: the editor and the saved questions
## list share the screen, one at a time, and slide across when switching. Choosing a saved
## question to edit brings the editor back.

@export var editor_path: NodePath
@export var list_paths: Array[NodePath] = []
@export var container_path: NodePath
## Clicking a parent chip shows the list (where that question gets revealed).
@export var parents_flow_path: NodePath

var showing_editor:= true

func _ready() -> void:
	$Editor.pressed.connect(show_editor.bind(true))
	$Questions.pressed.connect(show_editor.bind(false))
	var container = get_node_or_null(container_path)
	if container != null:
		container.child_entered_tree.connect(func (row: Node):
			if row.has_signal("edit_pressed"): row.edit_pressed.connect(func (_id): show_editor(true)))
	var parents = get_node_or_null(parents_flow_path)
	if parents != null && parents.has_signal("parent_selected"):
		parents.parent_selected.connect(func (_id): show_editor(false))
	for path in list_paths:
		var node = get_node_or_null(path) as CanvasItem
		if node != null: node.hide()

func show_editor(on: bool) -> void:
	$Editor.set_pressed_no_signal(on)
	$Questions.set_pressed_no_signal(!on)
	$Editor.toggled.emit(on)
	$Questions.toggled.emit(!on)
	if on == showing_editor: return
	showing_editor = on
	var incoming: Array[Control] = []
	var outgoing: Array[Control] = []
	var editor = get_node_or_null(editor_path) as Control
	var lists: Array[Control] = []
	for path in list_paths:
		var node = get_node_or_null(path) as Control
		if node != null: lists.push_back(node)
	if on:
		incoming.push_back(editor)
		outgoing.append_array(lists)
	else:
		incoming.append_array(lists)
		outgoing.push_back(editor)
	var direction = -1.0 if on else 1.0
	for node in outgoing:
		node.hide()
	for node in incoming:
		if node == null: continue
		node.show()
		node.modulate.a = 0.0
		var home = node.position.x
		node.position.x = home + 80.0 * direction
		var tween = node.create_tween().set_parallel()
		tween.tween_property(node, "modulate:a", 1.0, 0.22).set_trans(Motion.QUICK).set_ease(Tween.EASE_OUT)
		tween.tween_property(node, "position:x", home, 0.5).set_trans(Motion.SPRING).set_ease(Tween.EASE_OUT)
