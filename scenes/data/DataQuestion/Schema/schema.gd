class_name SchemaBoard
extends Control

## Mindmap canvas. Never empty: it starts with one node. Every node has a "+" on each corner
## that adds a node linked from it (placed near that corner, wherever there's room), and a
## delete button while it isn't the only node. Drag a node by its frame to move it.
## Links are drawn from center to center, with the arrow ending on the linked node's edge.
## Used by the question editor (allow_alts: each node can hold alternative texts) and the quiz.

signal changed

@export var allow_alts:= false
@export var editable:= true:
	set(value):
		editable = value
		for node in nodes: node.refresh_controls()
@export var hand_font:= false
@export var min_height:= 360.0

enum Status { NONE, RIGHT, WRONG, GHOST }
const CORNERS = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
const MARGIN = 12.0
const NODE_GUESS_SIZE = Vector2(190, 56)
## Phones get finger-sized handles and fields (1 on PC).
static var K:= UI.TYPE_SCALE

var nodes: Array = []
## Correction-only nodes: [{"node": SchemaNode, "from": SchemaNode or null}]
var ghosts: Array = []
var _root_placed:= false

class SchemaNode extends Control:
	var board
	var parent_node: SchemaNode
	var center:= Vector2.ZERO:
		set(value):
			center = value
			position = (center - size / 2.0).round()
	var status:= 0
	var body: PanelContainer
	var main_edit: LineEdit
	var alts_box: VBoxContainer
	var alt_button: Button
	var delete_button: Button
	var corner_buttons: Array = []
	var dragging:= false

	func _init(owner_board, texts: Array) -> void:
		board = owner_board
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		body = PanelContainer.new()
		body.mouse_default_cursor_shape = Control.CURSOR_MOVE
		body.gui_input.connect(_on_body_input)
		add_child(body)
		var column = VBoxContainer.new()
		body.add_child(column)
		var top = HBoxContainer.new()
		column.add_child(top)
		main_edit = board.make_edit("Node")
		main_edit.text = str(texts[0]) if !texts.is_empty() else ""
		top.add_child(main_edit)
		alt_button = AnswerCheck.make_button("Alt", "Another accepted way to write it.")
		alt_button.pressed.connect(func (): add_alt(""))
		top.add_child(alt_button)
		delete_button = AnswerCheck.make_button("✕", "Delete this node (its links move to its parent).")
		delete_button.pressed.connect(func (): board.delete_node(self))
		top.add_child(delete_button)
		alts_box = VBoxContainer.new()
		column.add_child(alts_box)
		for i in range(1, texts.size()): add_alt(str(texts[i]))
		for corner in 4:
			var plus = AnswerCheck.make_button("+", "Add a linked node")
			plus.custom_minimum_size = Vector2(22, 22) * SchemaBoard.K
			plus.add_theme_font_size_override("font_size", int(12 * SchemaBoard.K))
			plus.pressed.connect(func (): board.add_linked(self, corner))
			add_child(plus)
			corner_buttons.push_back(plus)
		body.minimum_size_changed.connect(_fit)
		_fit()
		set_status(0)

	func add_alt(text: String) -> void:
		var row = HBoxContainer.new()
		var edit = board.make_edit("Alt")
		edit.text = text
		row.add_child(edit)
		var remove = AnswerCheck.make_button("−")
		remove.pressed.connect(func ():
			row.queue_free()
			_fit.call_deferred())
		row.add_child(remove)
		alts_box.add_child(row)
		edit.text_changed.connect(func (_t): board.changed.emit())
		_fit.call_deferred()

	func get_texts() -> Array:
		var texts = [main_edit.text]
		for row in alts_box.get_children():
			if !row.is_queued_for_deletion(): texts.push_back(row.get_child(0).text)
		return texts

	func _fit() -> void:
		if !is_instance_valid(body): return
		body.reset_size()
		size = body.size
		var corner_size = Vector2(22, 22) * SchemaBoard.K
		var h = 11.0 * SchemaBoard.K
		var spots = [Vector2(-h, -h), Vector2(size.x - h, -h), Vector2(-h, size.y - h), Vector2(size.x - h, size.y - h)]
		for i in 4:
			corner_buttons[i].size = corner_size
			corner_buttons[i].position = spots[i]
		center = center
		board.queue_redraw()

	func refresh_controls() -> void:
		var can_edit = board.editable && status != SchemaBoard.Status.GHOST
		main_edit.editable = can_edit
		alt_button.visible = can_edit && board.allow_alts
		delete_button.visible = can_edit && board.nodes.size() > 1
		for plus in corner_buttons: plus.visible = can_edit
		for row in alts_box.get_children():
			row.get_child(0).editable = can_edit
			row.get_child(1).visible = can_edit
		body.mouse_default_cursor_shape = Control.CURSOR_MOVE if can_edit else Control.CURSOR_ARROW

	func set_status(to: int) -> void:
		status = to
		var colors = {
			SchemaBoard.Status.NONE: [Color(1, 0.97, 0.85, 1), Color(0.45, 0.35, 0.1)],
			SchemaBoard.Status.RIGHT: [Color(0.88, 1, 0.88, 1), AnswerCheck.RIGHT],
			SchemaBoard.Status.WRONG: [Color(1, 0.88, 0.88, 1), AnswerCheck.WRONG],
			SchemaBoard.Status.GHOST: [Color(1, 1, 1, 0.92), AnswerCheck.WRONG],
		}
		body.add_theme_stylebox_override("panel", AnswerCheck.box(colors[to][0], colors[to][1], 3 if to != SchemaBoard.Status.GHOST else 2, 10))
		refresh_controls()

	func _on_body_input(event: InputEvent) -> void:
		if !board.editable || status == SchemaBoard.Status.GHOST: return
		if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
			body.accept_event()
		elif event is InputEventMouseMotion && dragging:
			center = board.clamp_center(center + event.relative, size)
			board.grow_to_fit()
			board.queue_redraw()

func _ready() -> void:
	min_height *= K
	custom_minimum_size.y = maxf(custom_minimum_size.y, min_height)
	clip_contents = false
	if nodes.is_empty(): set_data([])
	resized.connect(_on_resized)

func _on_resized() -> void:
	if !_root_placed && nodes.size() == 1 && size.x > 0:
		nodes[0].center = Vector2(size.x / 2.0, 50 * K)
		_root_placed = true
	queue_redraw()

func make_edit(placeholder: String) -> LineEdit:
	var edit: LineEdit
	if hand_font:
		edit = AnswerCheck.make_line_edit(placeholder)
		edit.add_theme_font_size_override("font_size", 26)
	else:
		edit = LineEdit.new()
		edit.placeholder_text = placeholder
		edit.add_theme_color_override("font_color", Color.BLACK)
		edit.add_theme_color_override("font_uneditable_color", Color.BLACK)
		edit.add_theme_color_override("font_placeholder_color", Color(0.3, 0.3, 0.4, 0.6))
		edit.add_theme_stylebox_override("normal", AnswerCheck.box(Color(1, 1, 1, 0.6), Color(0, 0, 0, 0.2), 1, 4))
	edit.custom_minimum_size.x = 120 * K
	edit.expand_to_text_length = true
	edit.text_changed.connect(func (_t): changed.emit())
	return edit

# ------------------------------------------------------------------------------
# Building
# ------------------------------------------------------------------------------
func make_node(texts: Array, parent: SchemaNode, at: Vector2) -> SchemaNode:
	var node = SchemaNode.new(self, texts)
	node.parent_node = parent
	add_child(node)
	nodes.push_back(node)
	node.center = at
	refresh_all()
	return node

func add_linked(from: SchemaNode, corner: int) -> SchemaNode:
	var direction: Vector2 = CORNERS[corner]
	var desired = from.center + direction * Vector2(from.size.x / 2.0 + 70 * K, from.size.y / 2.0 + 45 * K)
	var node = make_node([""], from, find_free_center(desired, NODE_GUESS_SIZE * K))
	node.main_edit.call_deferred("grab_focus")
	changed.emit()
	return node

func delete_node(node: SchemaNode) -> void:
	if nodes.size() <= 1: return
	var children = children_of(node)
	var heir: SchemaNode = node.parent_node
	if heir == null:
		if children.is_empty(): return
		heir = children.pop_front()
		heir.parent_node = null
	for child in children: child.parent_node = heir
	nodes.erase(node)
	node.queue_free()
	refresh_all()
	changed.emit()

func children_of(node: SchemaNode) -> Array:
	return nodes.filter(func (other): return other.parent_node == node)

func get_root() -> SchemaNode:
	for node in nodes:
		if node.parent_node == null: return node
	return null

func refresh_all() -> void:
	for node in nodes: node.refresh_controls()
	grow_to_fit()
	queue_redraw()

func clamp_center(at: Vector2, node_size: Vector2) -> Vector2:
	var half = node_size / 2.0 + Vector2.ONE * MARGIN
	var width = maxf(size.x, half.x * 2.0 + 1.0)
	return Vector2(clampf(at.x, half.x, width - half.x), maxf(at.y, half.y))

func node_rects(except: Variant = null) -> Array:
	var rects = []
	for node in nodes:
		if node != except: rects.push_back(Rect2(node.position, node.size).grow(MARGIN))
	for ghost in ghosts:
		rects.push_back(Rect2(ghost["node"].position, ghost["node"].size).grow(MARGIN))
	return rects

## Nearest center to `desired` where a node of `node_size` overlaps nothing.
func find_free_center(desired: Vector2, node_size: Vector2) -> Vector2:
	var taken = node_rects()
	var fits = func (at: Vector2) -> bool:
		var rect = Rect2(at - node_size / 2.0, node_size)
		return taken.all(func (other: Rect2): return !other.intersects(rect))
	desired = clamp_center(desired, node_size)
	if fits.call(desired): return desired
	for ring in range(1, 40):
		var distance = ring * 30.0
		var steps = 8 + ring * 2
		for step in steps:
			var candidate = clamp_center(desired + Vector2.from_angle(TAU * step / steps) * distance, node_size)
			if fits.call(candidate): return candidate
	return desired

func grow_to_fit() -> void:
	var bottom = min_height
	for node in nodes: bottom = maxf(bottom, node.position.y + node.size.y + 40)
	for ghost in ghosts: bottom = maxf(bottom, ghost["node"].position.y + ghost["node"].size.y + 40)
	if absf(custom_minimum_size.y - bottom) > 1.0: custom_minimum_size.y = bottom

# ------------------------------------------------------------------------------
# Correction helpers (quiz)
# ------------------------------------------------------------------------------
## A read-only node showing what should be there. Linked from `from` when it's a missing
## node, or set beside `beside` when it's the fix for a wrong one.
func add_ghost(text: String, beside: SchemaNode, from: SchemaNode) -> SchemaNode:
	var ghost = SchemaNode.new(self, [text])
	add_child(ghost)
	ghost.set_status(Status.GHOST as int)
	ghost.main_edit.add_theme_color_override("font_uneditable_color", AnswerCheck.WRONG)
	var anchor: SchemaNode = beside if beside != null else from
	var desired = anchor.center + (Vector2(anchor.size.x / 2.0 + ghost.size.x / 2.0 + 16, 0) if beside != null
		else Vector2(0, anchor.size.y + 50))
	ghost.center = find_free_center(desired, ghost.size)
	ghosts.push_back({"node": ghost, "from": from})
	grow_to_fit()
	queue_redraw()
	return ghost

# ------------------------------------------------------------------------------
# Drawing
# ------------------------------------------------------------------------------
func _draw() -> void:
	for node in nodes:
		if node.parent_node != null && is_instance_valid(node.parent_node):
			_draw_link(node.parent_node, node, Color(0.15, 0.15, 0.2, 0.9))
	for ghost in ghosts:
		if ghost["from"] != null:
			_draw_link(ghost["from"], ghost["node"], AnswerCheck.WRONG, true)

func _draw_link(from: SchemaNode, to: SchemaNode, color: Color, dashed:= false) -> void:
	var start = from.center
	var target = to.center
	var tip = _edge_point(Rect2(to.position, to.size).grow(3), start, target)
	if dashed: draw_dashed_line(start, tip, color, 2.0, 8.0)
	else: draw_line(start, tip, color, 2.0, true)
	var back = (start - tip).normalized() * 12.0
	draw_colored_polygon(PackedVector2Array([tip, tip + back.rotated(0.45), tip + back.rotated(-0.45)]), color)

## Where the segment from `outside` to the rect's center crosses the rect's border.
func _edge_point(rect: Rect2, outside: Vector2, center: Vector2) -> Vector2:
	var direction = outside - center
	if direction.is_zero_approx(): return center
	var half = rect.size / 2.0
	var scale_x = half.x / absf(direction.x) if direction.x != 0 else INF
	var scale_y = half.y / absf(direction.y) if direction.y != 0 else INF
	return center + direction * minf(minf(scale_x, scale_y), 1.0)

# ------------------------------------------------------------------------------
# Data
# ------------------------------------------------------------------------------
## [{"texts": [...], "parent": index or -1, "position": [x, y]}], root first, parents before children.
func get_data() -> Array:
	var ordered = []
	var queue = [get_root()]
	while !queue.is_empty():
		var node = queue.pop_front()
		if node == null: continue
		ordered.push_back(node)
		queue.append_array(children_of(node))
	return ordered.map(func (node): return {
		"texts": node.get_texts(),
		"parent": ordered.find(node.parent_node),
		"position": [node.center.x, node.center.y],
	})

func clear() -> void:
	for node in nodes: node.queue_free()
	for ghost in ghosts: ghost["node"].queue_free()
	nodes.clear()
	ghosts.clear()

func set_data(data: Array) -> void:
	clear()
	for entry in data:
		if !(entry is Dictionary): continue
		var parent_index = int(entry.get("parent", -1))
		var parent = nodes[parent_index] if parent_index >= 0 && parent_index < nodes.size() else null
		var at = entry.get("position", [0, 0])
		make_node(Array(entry.get("texts", [""])), parent, Vector2(float(at[0]), float(at[1])))
	if nodes.is_empty():
		_root_placed = false
		make_node([""], null, Vector2(maxf(size.x, 400.0) / 2.0, 50))
		if size.x > 0: _root_placed = true
	else:
		_root_placed = true
	refresh_all()
