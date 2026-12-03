class_name SchemaBoard
extends Control

## Schema canvas for the question editor. Never empty: it starts with one box. Each box has
## two "+" handles: drag one out and let go on empty paper for a new box linked from it, or on
## another box to link to that one (letting go on a box it already links to takes the link
## back). Links go one way, with an arrow, and two boxes may link to each other. A box has a
## delete button while it isn't the only one. Drag a box by its frame to move it.
## allow_alts: each box can hold alternative texts. The quiz answers on PaperSchema instead.
##
## Stored as [{"texts": [...], "links": [indices it points to], "parent": index or -1,
## "position": [x, y]}]: "parent" (the first box linking to it) keeps older readers working;
## edges_of() reads both.

signal changed

@export var allow_alts:= false
@export var editable:= true:
	set(value):
		editable = value
		for node in nodes: node.refresh_controls()
@export var hand_font:= false
@export var min_height:= 360.0

const CORNERS = [Vector2(-1, 1), Vector2(1, 1)]
const MARGIN = 12.0
const NODE_GUESS_SIZE = Vector2(190, 56)
const DRAG_SLOP = 12.0
const LINE_COLOR = Color(0.15, 0.15, 0.2, 0.9)
## Phones get finger-sized handles and fields (1 on PC).
static var K:= UI.TYPE_SCALE

var nodes: Array = []
var _root_placed:= false
## Linking in progress: the box dragged from and where the line's end is (board coordinates).
var link_from: SchemaNode
var link_to:= Vector2.INF

## The "+" dragged out of a box to link it.
class LinkHandle extends Control:
	var node
	var pressed_at:= Vector2.INF

	func _init(owner_node) -> void:
		node = owner_node
		# PASS and accepting its own events: phone sheets only replay taps on STOP controls.
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_CLICK
		mouse_default_cursor_shape = Control.CURSOR_DRAG
		tooltip_text = "Drag to empty space for a new linked box, or onto a box to link it."

	func _draw() -> void:
		var r = size.x / 2.0
		var c = size / 2.0
		draw_circle(c, r, Color(1, 1, 1, 0.95))
		draw_arc(c, r - 1.0, 0, TAU, 24, Color(0.2, 0.3, 0.6, 0.8), 2.0, true)
		var arm = r * 0.45
		draw_line(c - Vector2(arm, 0), c + Vector2(arm, 0), Color(0.15, 0.2, 0.45), 2.0, true)
		draw_line(c - Vector2(0, arm), c + Vector2(0, arm), Color(0.15, 0.2, 0.45), 2.0, true)

	func _gui_input(event: InputEvent) -> void:
		var board = node.board
		if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if event.pressed:
				pressed_at = event.global_position
			else:
				if pressed_at != Vector2.INF && pressed_at.distance_to(event.global_position) > SchemaBoard.DRAG_SLOP:
					board.end_link(board.get_global_transform().affine_inverse() * event.global_position)
				board.cancel_link()
				pressed_at = Vector2.INF
		elif event is InputEventMouseMotion && pressed_at != Vector2.INF && event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			accept_event()
			if pressed_at.distance_to(event.global_position) > SchemaBoard.DRAG_SLOP:
				board.link_from = node
				board.link_to = board.get_global_transform().affine_inverse() * event.global_position
				board.queue_redraw()

class SchemaNode extends Control:
	var board
	## Boxes this one points to.
	var links: Array = []
	var center:= Vector2.ZERO:
		set(value):
			center = value
			position = (center - size / 2.0).round()
	var body: PanelContainer
	var main_edit: LineEdit
	var alts_box: VBoxContainer
	var alt_button: Button
	var delete_button: Button
	var handles: Array = []
	var dragging:= false

	func _init(owner_board, texts: Array) -> void:
		board = owner_board
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		body = PanelContainer.new()
		body.mouse_default_cursor_shape = Control.CURSOR_MOVE
		body.mouse_filter = Control.MOUSE_FILTER_PASS
		body.gui_input.connect(_on_body_input)
		add_child(body)
		var column = VBoxContainer.new()
		body.add_child(column)
		var top = HBoxContainer.new()
		column.add_child(top)
		main_edit = board.make_edit("Box")
		main_edit.text = str(texts[0]) if !texts.is_empty() else ""
		top.add_child(main_edit)
		alt_button = AnswerCheck.make_button("Alt", "Another accepted way to write it.")
		alt_button.pressed.connect(func (): add_alt(""))
		top.add_child(alt_button)
		delete_button = AnswerCheck.make_button("✕", "Delete this box and its links.")
		delete_button.pressed.connect(func (): board.delete_node(self))
		top.add_child(delete_button)
		alts_box = VBoxContainer.new()
		column.add_child(alts_box)
		for i in range(1, texts.size()): add_alt(str(texts[i]))
		for corner in 2:
			var plus = LinkHandle.new(self)
			add_child(plus)
			handles.push_back(plus)
		body.minimum_size_changed.connect(_fit)
		body.add_theme_stylebox_override("panel", AnswerCheck.box(Color(1, 0.97, 0.85, 1), Color(0.45, 0.35, 0.1), 3, 10))
		_fit()
		refresh_controls()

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
		var handle_size = 24.0 * SchemaBoard.K
		var h = handle_size / 2.0
		var spots = [Vector2(-h, size.y - h), Vector2(size.x - h, size.y - h)]
		for i in 2:
			handles[i].size = Vector2.ONE * handle_size
			handles[i].position = spots[i]
		center = center
		board.queue_redraw()

	func refresh_controls() -> void:
		var can_edit = board.editable
		main_edit.editable = can_edit
		alt_button.visible = can_edit && board.allow_alts
		delete_button.visible = can_edit && board.nodes.size() > 1
		for plus in handles: plus.visible = can_edit
		for row in alts_box.get_children():
			row.get_child(0).editable = can_edit
			row.get_child(1).visible = can_edit
		body.mouse_default_cursor_shape = Control.CURSOR_MOVE if can_edit else Control.CURSOR_ARROW

	func _on_body_input(event: InputEvent) -> void:
		if !board.editable: return
		if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
			body.accept_event()
		elif event is InputEventMouseMotion && dragging:
			body.accept_event()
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
func make_node(texts: Array, at: Vector2) -> SchemaNode:
	var node = SchemaNode.new(self, texts)
	add_child(node)
	nodes.push_back(node)
	node.center = at
	refresh_all()
	return node

## Letting go of a "+" dragged out of `link_from`: onto a box links to it (or unlinks), onto
## empty paper makes a new box there, linked.
func end_link(at: Vector2) -> void:
	var from: SchemaNode = link_from
	if from == null || !is_instance_valid(from): return
	var target = node_at(at)
	if target == from: return
	if target != null:
		if from.links.has(target): from.links.erase(target)
		else: from.links.push_back(target)
	else:
		var node = make_node([""], find_free_center(at, NODE_GUESS_SIZE * K))
		from.links.push_back(node)
		node.main_edit.call_deferred("grab_focus")
	refresh_all()
	changed.emit()

func cancel_link() -> void:
	link_from = null
	link_to = Vector2.INF
	queue_redraw()

func node_at(at: Vector2) -> SchemaNode:
	for i in range(nodes.size() - 1, -1, -1):
		if Rect2(nodes[i].position, nodes[i].size).grow(6).has_point(at): return nodes[i]
	return null

func delete_node(node: SchemaNode) -> void:
	if nodes.size() <= 1: return
	nodes.erase(node)
	for other in nodes: other.links.erase(node)
	node.queue_free()
	refresh_all()
	changed.emit()

## The boxes `node` links to.
func children_of(node: SchemaNode) -> Array:
	return node.links.filter(func (other): return is_instance_valid(other) && nodes.has(other))

## The first box (where the schema started).
func get_root() -> SchemaNode:
	return nodes[0] if !nodes.is_empty() else null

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
	if absf(custom_minimum_size.y - bottom) > 1.0: custom_minimum_size.y = bottom

# ------------------------------------------------------------------------------
# Drawing
# ------------------------------------------------------------------------------
func _draw() -> void:
	for node in nodes:
		for target in children_of(node):
			var both_ways = target.links.has(node)
			_draw_link(Rect2(node.position, node.size), Rect2(target.position, target.size), LINE_COLOR, both_ways)
	if link_from != null && is_instance_valid(link_from) && link_to != Vector2.INF:
		var start = _edge_point(Rect2(link_from.position, link_from.size).grow(3), link_to, link_from.center)
		draw_line(start, link_to, Color(LINE_COLOR, 0.5), 2.0, true)
		draw_circle(link_to, 4.0, Color(LINE_COLOR, 0.5))

func _draw_link(from: Rect2, to: Rect2, color: Color, shifted:= false) -> void:
	var ends = SchemaBoard.link_ends(from, to, shifted)
	if ends.is_empty(): return
	draw_line(ends[0], ends[1], color, 2.0, true)
	var back = (ends[0] - ends[1]).normalized() * 12.0
	draw_colored_polygon(PackedVector2Array([ends[1], ends[1] + back.rotated(0.45), ends[1] + back.rotated(-0.45)]), color)

## Where a link from box `from` to box `to` starts and ends (on their edges), or [] when they
## touch. `shifted`: the two boxes link both ways, so each line keeps to its own side.
static func link_ends(from: Rect2, to: Rect2, shifted:= false) -> Array:
	var a = from.get_center()
	var b = to.get_center()
	if shifted:
		var side = (b - a).orthogonal().normalized() * 7.0
		a += side
		b += side
	var start = _edge_point(from.grow(4), b, a)
	var tip = _edge_point(to.grow(4), a, b)
	if start.distance_to(tip) < 12.0 || from.grow(4).has_point(tip): return []
	return [start, tip]

## Where the segment from `outside` to `center` crosses the rect's border.
static func _edge_point(rect: Rect2, outside: Vector2, center: Vector2) -> Vector2:
	var direction = outside - center
	if direction.is_zero_approx(): return center
	var half = rect.size / 2.0
	var offset = center - rect.get_center()
	var scale_x = (half.x - signf(direction.x) * offset.x) / absf(direction.x) if direction.x != 0 else INF
	var scale_y = (half.y - signf(direction.y) * offset.y) / absf(direction.y) if direction.y != 0 else INF
	return center + direction * minf(minf(scale_x, scale_y), 1.0)

# ------------------------------------------------------------------------------
# Data
# ------------------------------------------------------------------------------
## [from, to] index pairs of every link in stored data (old "parent" ones and "links").
static func edges_of(data: Array) -> Array:
	var edges = []
	for i in data.size():
		if !(data[i] is Dictionary): continue
		var parent = int(data[i].get("parent", -1))
		if parent >= 0 && parent < data.size() && parent != i && !edges.has([parent, i]): edges.push_back([parent, i])
		for target in Array(data[i].get("links", [])):
			var t = int(target)
			if t >= 0 && t < data.size() && t != i && !edges.has([i, t]): edges.push_back([i, t])
	return edges

func get_data() -> Array:
	return nodes.map(func (node):
		var parent = -1
		for i in nodes.size():
			if nodes[i].links.has(node):
				parent = i
				break
		return {
			"texts": node.get_texts(),
			"links": children_of(node).map(func (target): return nodes.find(target)),
			"parent": parent,
			"position": [node.center.x, node.center.y],
		})

func clear() -> void:
	for node in nodes: node.queue_free()
	nodes.clear()

func set_data(data: Array) -> void:
	clear()
	var entries = data.filter(func (entry): return entry is Dictionary)
	for entry in entries:
		var at = entry.get("position", [0, 0])
		make_node(Array(entry.get("texts", [""])), Vector2(float(at[0]), float(at[1])))
	for edge in edges_of(entries):
		nodes[edge[0]].links.push_back(nodes[edge[1]])
	if nodes.is_empty():
		_root_placed = false
		make_node([""], Vector2(maxf(size.x, 400.0) / 2.0, 50))
		if size.x > 0: _root_placed = true
	else:
		_root_placed = true
	refresh_all()
