class_name PaperSchema
extends Control

## The quiz's schema, done on paper: every box is drawn by the student's pen and written in by
## hand, and links are pen lines with an arrowhead. It starts with one box. Tap a box to write
## in it (Enter, or a tap elsewhere, is done). The box picked shows two "+": drag one out and
## the pen draws the line as you go; let go on empty paper for a new box there, or on another
## box to link to it (on a box it already links to: the link is taken back). Links go one way,
## and two boxes may link to each other. Its ✕ erases the box and its links. Drag a box to move
## it; its lines follow, keeping their hand-drawn shape.
## The editor's SchemaBoard is the typed counterpart; this one is only for answering.

signal changed

const TAP_SLOP = 14.0
const MARGIN = 14.0
## Pixels of pen per second when a box or line is drawn in.
const DRAW_SPEED = 900.0
const INK_WIDTH = 2.4
## Where the two "+" sit: bottom-left and bottom-right corners.
const CORNERS = [Vector2(-1, 1), Vector2(1, 1)]
## Phones get finger-sized boxes and handles.
static var K:= UI.TYPE_SCALE
static var FONT_SIZE:= 34 if UI.IOS else 24

var nodes: Array = []
var editable:= true:
	set(value):
		editable = value
		if !editable:
			select(null)
			cancel_link()
		for node in nodes: node.refresh()
## Starts small and grows as boxes need the room.
var min_height:= 180.0
var selected: PaperNode
var ink_color:= Color(0.06, 0.1, 0.36)
## Spots taken by the teacher's writing (Rect2s), kept clear when placing more.
var reserved: Array = []
var press_at:= Vector2.INF
## A line being drawn out of a "+": the box it starts from and where the pen is.
var link_from: PaperNode
var link_to:= Vector2.INF
var sound: PenSound
var _root_placed:= false

## The pen "+" dragged out of a box to draw a link.
class LinkDot extends Control:
	var node
	var pressed_at:= Vector2.INF

	func _init(owner_node) -> void:
		node = owner_node
		# PASS and accepting its own events: phone sheets only replay taps on STOP controls.
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_CLICK
		mouse_default_cursor_shape = Control.CURSOR_DRAG
		tooltip_text = "Drag out to link: to empty paper for a new box, or onto a box."

	func _draw() -> void:
		var ink: Color = node.board.ink_color
		var c = size / 2.0
		var r = size.x / 2.0
		draw_circle(c, r, Color(1, 1, 1, 0.95))
		draw_arc(c, r - 1.5, 0, TAU, 28, Color(ink, 0.75), 2.0, true)
		var arm = r * 0.5
		draw_line(c - Vector2(arm, 0), c + Vector2(arm, 0), ink, 2.4, true)
		draw_line(c - Vector2(0, arm), c + Vector2(0, arm), ink, 2.4, true)

	func _gui_input(event: InputEvent) -> void:
		var board = node.board
		if !board.editable: return
		if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if event.pressed:
				pressed_at = event.global_position
			else:
				if board.link_from == node: board.end_link(board.to_board(event.global_position))
				board.cancel_link()
				pressed_at = Vector2.INF
		elif event is InputEventMouseMotion && pressed_at != Vector2.INF && event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			accept_event()
			if board.link_from == node || pressed_at.distance_to(event.global_position) > PaperSchema.TAP_SLOP:
				board.link_from = node
				board.link_to = board.to_board(event.global_position)
				board.grow_to_fit()
				board.queue_redraw()

class PaperNode extends Control:
	var board
	## Boxes this one points to, and per link {"seed", "done"} (how much of its line is drawn).
	var links: Array = []
	var link_info:= {}
	var field: HandField
	var box: PanelContainer
	var handles: Array = []
	var delete_button: Button
	## Fixed per box, so its outline keeps its shape when redrawn.
	var seed:= 0
	var outline:= PackedVector2Array()
	var outline_cum:= PackedFloat32Array()
	var outline_done:= 0.0
	var press_at:= Vector2.INF
	var dragging:= false
	var center:= Vector2.ZERO:
		set(value):
			center = value
			position = (center - size / 2.0).round()

	func _init(owner_board, text: String) -> void:
		board = owner_board
		seed = randi()
		# PASS, not STOP: the phone sheet holds STOP presses back and only replays taps, so a box
		# couldn't be dragged. Its presses and drags are accepted here, so the sheet stays put.
		mouse_filter = Control.MOUSE_FILTER_PASS
		# A press focuses the box itself, not the question around it (which would scroll the
		# sheet to the question's top and eat the next tap as a stop).
		focus_mode = Control.FOCUS_CLICK
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		box = PanelContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style = StyleBoxEmpty.new()
		style.content_margin_left = 8 * PaperSchema.K
		style.content_margin_right = 8 * PaperSchema.K
		style.content_margin_top = 6 * PaperSchema.K
		style.content_margin_bottom = 4 * PaperSchema.K
		box.add_theme_stylebox_override("panel", style)
		add_child(box)
		field = HandField.make(PaperSchema.FONT_SIZE)
		field.min_width = 70.0 * PaperSchema.K
		field.max_width = 250.0 * PaperSchema.K
		field.text = text
		field.mouse_filter = Control.MOUSE_FILTER_IGNORE
		field.fit()
		box.add_child(field)
		for corner in 2:
			var dot = LinkDot.new(self)
			add_child(dot)
			handles.push_back(dot)
		delete_button = board.make_delete_button()
		delete_button.pressed.connect(func (): board.delete_node(self))
		add_child(delete_button)
		box.minimum_size_changed.connect(fit)
		field.text_changed.connect(func (): board.changed.emit())
		field.submitted.connect(field.release_focus)
		field.focus_exited.connect(_on_field_focus_exited)
		fit()
		refresh()

	func _ready() -> void:
		# The box takes every tap and drag itself (Handwriting sets its own filter when ready).
		field.hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(true)

	## Done writing once the focus leaves the box (to its own "+" doesn't count).
	func _on_field_focus_exited() -> void:
		await get_tree().process_frame
		if !is_instance_valid(self) || board.selected != self: return
		var owner = get_viewport().gui_get_focus_owner()
		if owner == null || (owner != self && !is_ancestor_of(owner)): board.select(null)

	func fit() -> void:
		if !is_instance_valid(box): return
		box.reset_size()
		size = box.size
		var complete = outline_done >= total_outline() - 0.01 && !outline.is_empty()
		outline = PaperSchema.rough_box(Rect2(Vector2.ZERO, size).grow(-2.0), seed)
		outline_cum = Hershey.lengths(outline)
		if complete: outline_done = total_outline()
		var h = handle_size() / 2.0
		var spots = [Vector2(-h, size.y - h), Vector2(size.x - h, size.y - h)]
		for i in 2:
			handles[i].size = Vector2.ONE * handle_size()
			handles[i].position = spots[i] + CORNERS[i] * 4.0
		var d = delete_button.get_combined_minimum_size()
		delete_button.size = d
		delete_button.position = Vector2(size.x - d.x * 0.6, -d.y * 0.6)
		center = center
		queue_redraw()
		board.queue_redraw()

	func handle_size() -> float:
		return 30.0 * PaperSchema.K

	func total_outline() -> float:
		return outline_cum[outline_cum.size() - 1] if !outline_cum.is_empty() else 0.0

	func refresh() -> void:
		var picked = board.editable && board.selected == self
		for dot in handles: dot.visible = picked
		delete_button.visible = picked && board.nodes.size() > 1
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if board.editable else Control.CURSOR_ARROW
		queue_redraw()

	## Draws the box in, then sleeps.
	func _process(delta: float) -> void:
		outline_done = minf(total_outline(), outline_done + PaperSchema.DRAW_SPEED * 1.6 * delta)
		queue_redraw()
		if outline_done >= total_outline(): set_process(false)

	func _draw() -> void:
		if board.editable && board.selected == self:
			var fill = StyleBoxFlat.new()
			fill.bg_color = Color(board.ink_color, 0.06)
			fill.set_corner_radius_all(int(10 * PaperSchema.K))
			draw_style_box(fill, Rect2(Vector2.ZERO, size).grow(-3.0))
		Hershey.draw_partial(self, outline, outline_cum, outline_done, board.ink_color, PaperSchema.INK_WIDTH)

	func _gui_input(event: InputEvent) -> void:
		if !board.editable: return
		if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if event.pressed:
				press_at = event.global_position
				dragging = false
			else:
				if !dragging && press_at != Vector2.INF: board.select(self)
				press_at = Vector2.INF
				dragging = false
		elif event is InputEventMouseMotion && press_at != Vector2.INF && event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			accept_event()
			if !dragging && press_at.distance_to(event.global_position) > PaperSchema.TAP_SLOP:
				dragging = true
			if dragging:
				center = board.clamp_center(center + event.relative, size)
				board.grow_to_fit()
				board.queue_redraw()

func _ready() -> void:
	min_height *= K
	custom_minimum_size.y = maxf(custom_minimum_size.y, min_height)
	mouse_filter = Control.MOUSE_FILTER_PASS
	if Main.data != null: ink_color = Main.data.get_pen_color()
	sound = PenSound.make()
	add_child(sound)
	gui_input.connect(_on_input)
	resized.connect(_on_resized)
	if nodes.is_empty(): make_node("", Vector2(maxf(size.x, 400.0) / 2.0, 50 * K))
	set_process(false)

func _on_resized() -> void:
	if !_root_placed && nodes.size() == 1 && size.x > 0:
		nodes[0].center = Vector2(size.x / 2.0, 24 * K + nodes[0].size.y / 2.0)
		_root_placed = true
	queue_redraw()

func to_board(global_point: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * global_point

## A tap on the paper between boxes puts the pen down (done writing).
func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed: press_at = event.position
		elif press_at != Vector2.INF && press_at.distance_to(event.position) <= TAP_SLOP:
			press_at = Vector2.INF
			select(null)

func make_delete_button() -> Button:
	var button = Button.new()
	button.text = "✕"
	button.tooltip_text = "Erase this box and its links."
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2.ONE * 34.0 * K
	button.add_theme_font_size_override("font_size", int(20 * K))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, ink_color)
	for state in ["normal", "hover", "pressed", "focus"]:
		var style = AnswerCheck.box(Color(1, 1, 1, 0.95 if state != "pressed" else 0.8), Color(ink_color, 0.7), 2, 99)
		style.set_content_margin_all(0)
		button.add_theme_stylebox_override(state, style)
	return button

# ------------------------------------------------------------------------------
# Building
# ------------------------------------------------------------------------------
func make_node(text: String, at: Vector2) -> PaperNode:
	var node = PaperNode.new(self, text)
	add_child(node)
	nodes.push_back(node)
	node.center = clamp_center(at, node.size)
	refresh_all()
	return node

func select(node: PaperNode) -> void:
	var before = selected
	selected = node
	if before != null && is_instance_valid(before):
		before.refresh()
		if before != node && before.field.has_focus(): before.field.release_focus()
	if node != null:
		node.refresh()
		node.move_to_front()
		if !node.field.has_focus():
			node.field.grab_focus()
			node.field.set_caret_column(node.field.text.length())

## Letting go of a line drawn out of `link_from`: onto a box links to it (or takes the link
## back), onto empty paper makes a new box there, linked.
func end_link(at: Vector2) -> void:
	var from: PaperNode = link_from
	if from == null || !is_instance_valid(from): return
	var target = node_at(at)
	if target == from: return
	if target != null:
		if from.links.has(target): unlink(from, target)
		else: link(from, target)
	else:
		var guess = Vector2(100, 50) * K
		var node = make_node("", find_free_center(at, guess))
		link(from, node)
		select(node)
	changed.emit()

func cancel_link() -> void:
	link_from = null
	link_to = Vector2.INF
	grow_to_fit()
	queue_redraw()

func link(from: PaperNode, to: PaperNode) -> void:
	from.links.push_back(to)
	from.link_info[to] = {"seed": randi(), "done": 0.0}
	set_process(true)
	refresh_all()

func unlink(from: PaperNode, to: PaperNode) -> void:
	from.links.erase(to)
	from.link_info.erase(to)
	if sound != null: sound.erase()
	refresh_all()

func node_at(at: Vector2) -> PaperNode:
	for i in range(nodes.size() - 1, -1, -1):
		if Rect2(nodes[i].position, nodes[i].size).grow(8).has_point(at): return nodes[i]
	return null

func delete_node(node: PaperNode) -> void:
	if nodes.size() <= 1: return
	nodes.erase(node)
	for other in nodes:
		other.links.erase(node)
		other.link_info.erase(node)
	if selected == node: selected = null
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.field.release_focus()
	var tween = node.create_tween()
	tween.tween_property(node, "modulate:a", 0.0, InkLayer.FADE_TIME)
	tween.tween_callback(node.queue_free)
	if sound != null: sound.erase()
	refresh_all()
	changed.emit()

## The boxes `node` links to.
func children_of(node: PaperNode) -> Array:
	return node.links.filter(func (other): return is_instance_valid(other) && nodes.has(other))

## The first box (where the schema started).
func get_root() -> PaperNode:
	return nodes[0] if !nodes.is_empty() else null

func refresh_all() -> void:
	for node in nodes: node.refresh()
	grow_to_fit()
	queue_redraw()

func clamp_center(at: Vector2, node_size: Vector2) -> Vector2:
	var half = node_size / 2.0 + Vector2.ONE * MARGIN
	var width = maxf(size.x, half.x * 2.0 + 1.0)
	return Vector2(clampf(at.x, half.x, width - half.x), maxf(at.y, half.y + 8.0 * K))

func taken_rects() -> Array:
	var rects = reserved.duplicate()
	for node in nodes: rects.push_back(Rect2(node.position, node.size).grow(MARGIN))
	return rects

## Nearest center to `desired` where something of `node_size` overlaps nothing.
func find_free_center(desired: Vector2, node_size: Vector2) -> Vector2:
	var taken = taken_rects()
	var fits = func (at: Vector2) -> bool:
		var rect = Rect2(at - node_size / 2.0, node_size)
		return taken.all(func (other: Rect2): return !other.intersects(rect))
	desired = clamp_center(desired, node_size)
	if fits.call(desired): return desired
	for ring in range(1, 40):
		var distance = ring * 24.0
		var steps = 8 + ring * 2
		for step in steps:
			var candidate = clamp_center(desired + Vector2.from_angle(TAU * step / steps) * distance, node_size)
			if fits.call(candidate): return candidate
	return desired

## The paper grows down as boxes need the room (and room under the lowest for a new one).
func grow_to_fit() -> void:
	var bottom = min_height
	for rect in taken_rects(): bottom = maxf(bottom, rect.end.y + 30 * K)
	if link_to != Vector2.INF: bottom = maxf(bottom, link_to.y + 30 * K)
	if absf(custom_minimum_size.y - bottom) > 1.0: custom_minimum_size.y = bottom

# ------------------------------------------------------------------------------
# Drawing: the pen lines between boxes, drawn in stroke by stroke.
# ------------------------------------------------------------------------------
func strokes_between(from: PaperNode, to: PaperNode) -> Array:
	var info: Dictionary = from.link_info.get(to, {"seed": 0})
	return link_strokes(Rect2(from.position, from.size), Rect2(to.position, to.size), info["seed"], to.links.has(from))

func _process(delta: float) -> void:
	var drawing = false
	for node in nodes:
		for target in children_of(node):
			var info: Dictionary = node.link_info.get(target, {})
			if info.is_empty() || info["done"] >= INF: continue
			var total = 0.0
			for stroke in strokes_between(node, target): total += Hershey.lengths(stroke)[stroke.size() - 1]
			info["done"] += DRAW_SPEED * delta
			if info["done"] >= total: info["done"] = INF
			else: drawing = true
	if sound != null: sound.scratch(drawing, str(int(Time.get_ticks_msec() / 60)))
	queue_redraw()
	if !drawing:
		if sound != null: sound.scratch(false)
		set_process(false)

func _draw() -> void:
	for node in nodes:
		for target in children_of(node):
			var along: float = node.link_info.get(target, {"done": INF})["done"]
			for stroke in strokes_between(node, target):
				if along <= 0.0: break
				var cum = Hershey.lengths(stroke)
				Hershey.draw_partial(self, stroke, cum, along, ink_color, INK_WIDTH)
				along -= cum[cum.size() - 1]
	if link_from != null && is_instance_valid(link_from) && link_to != Vector2.INF:
		# The line follows the pen while it's drawn out; a box under the pen is lit up.
		var hover = node_at(link_to)
		if hover != null && hover != link_from:
			var fill = StyleBoxFlat.new()
			fill.bg_color = Color(ink_color, 0.1)
			fill.set_corner_radius_all(int(10 * K))
			draw_style_box(fill, Rect2(hover.position, hover.size).grow(-3.0))
		var start = SchemaBoard._edge_point(Rect2(link_from.position, link_from.size).grow(4), link_to, link_from.center)
		draw_polyline(PackedVector2Array([start, link_to]), Color(ink_color, 0.7), INK_WIDTH, true)
		draw_circle(link_to, INK_WIDTH, Color(ink_color, 0.7))

## A pen line with an arrowhead from box `from` to box `to`, edge to edge ([] when they touch).
## Its wobble comes from `seed`, so it keeps its shape while the boxes move. `shifted`: the
## boxes link both ways, so each line keeps to its own side.
static func link_strokes(from: Rect2, to: Rect2, seed: int, shifted:= false) -> Array:
	var ends = SchemaBoard.link_ends(from.grow(1), to.grow(1), shifted)
	if ends.is_empty(): return []
	var start: Vector2 = ends[0]
	var tip: Vector2 = ends[1]
	var rng = RandomNumberGenerator.new()
	rng.seed = seed
	var length = start.distance_to(tip)
	var bow = rng.randf_range(-6.0, 6.0) * clampf(length / 300.0, 0.3, 1.0)
	var normal = (tip - start).orthogonal().normalized()
	var points = PackedVector2Array()
	var steps = maxi(int(length / 24.0), 3)
	for k in steps + 1:
		var t = k / float(steps)
		var shake = rng.randf_range(-0.7, 0.7) if k > 0 && k < steps else 0.0
		points.append(start.lerp(tip, t) + normal * (sin(t * PI) * bow + shake))
	var back = (points[points.size() - 2] - tip).normalized() * 11.0 * sqrt(K)
	var head = PackedVector2Array([tip + back.rotated(rng.randf_range(0.38, 0.5)), tip,
		tip + back.rotated(-rng.randf_range(0.38, 0.5))])
	return [Hershey.smooth(points), head]

## A box drawn freehand around `rect`: rounded corners, a wavering hand, and the end running
## a little past where it began. The same `seed` draws the same box (at any size).
static func rough_box(rect: Rect2, seed: int) -> PackedVector2Array:
	var rng = RandomNumberGenerator.new()
	rng.seed = seed
	var radius = clampf(minf(rect.size.x, rect.size.y) * 0.3, 4.0, 14.0 * K)
	var inner = rect.grow(-radius)
	# The rounded rectangle, clockwise from the top of the left side.
	var path = PackedVector2Array()
	var corners = [[inner.position, PI], [Vector2(inner.end.x, inner.position.y), -PI / 2.0],
		[inner.end, 0.0], [Vector2(inner.position.x, inner.end.y), PI / 2.0]]
	for corner in corners:
		for k in 7:
			var a = corner[1] + PI / 2.0 * k / 6.0
			path.append(corner[0] + Vector2(cos(a), sin(a)) * radius)
	path.append(path[0])
	var cum = Hershey.lengths(path)
	var perimeter = cum[cum.size() - 1]
	var begin = rng.randf_range(0.0, 0.06) * perimeter
	var span = perimeter * rng.randf_range(1.04, 1.1)
	var wobble = [rng.randf_range(0.6, 1.4), rng.randf_range(0.0, TAU), rng.randf_range(0.3, 0.8), rng.randf_range(0.0, TAU)]
	var drift = rng.randf_range(1.5, 3.5)
	var out = PackedVector2Array()
	var steps = maxi(int(span / 9.0), 12)
	for k in steps + 1:
		var t = k / float(steps)
		var at = fmod(begin + span * t, perimeter)
		var p = Hershey.point_along(path, cum, at)
		var normal = (p - p.clamp(inner.position, inner.end)).normalized()
		var off = wobble[0] * sin(t * TAU * 2.0 + wobble[1]) + wobble[2] * sin(t * TAU * 5.0 + wobble[3])
		# Starts a touch inside, ends a touch outside: the two ends don't quite meet.
		off += drift * (t - 0.5)
		out.append(p + normal * off)
	return Hershey.smooth(out)
