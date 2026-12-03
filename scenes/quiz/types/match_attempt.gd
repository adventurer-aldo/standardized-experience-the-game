extends VBoxContainer

## Match attempt, as on paper: column A on the left, column B (shuffled) on the right, a dot by
## each. Tap one, then the one it goes with on the other side (or drag from one to the other)
## and the pen draws a line between them. Tapping two already joined, or the line's middle,
## takes the line back.
## An item may join as many on the other side as it likes.
## Rows whose texts are the same (any accepted text in common) are one item: a "C" written
## in two pairs shows once in A, joined to both their B's (B's alike the same way).
## Right when exactly the lines that should be there are drawn. Corrections: a wrong line is
## crossed, and the teacher draws in red each line that is missing.

signal add_to_might(value: int)

const TAP_SLOP = 14.0
## Room between the columns for the lines.
const GUTTER = 96.0
const DOT_RADIUS = 5.0
static var TEXT_SIZE:= 26 if UI.IOS else 20

var question: Question
var pairs: Array = []
## b_order[slot] = index into `pairs` of the B text shown in that slot.
var b_order: Array = []
var a_items: Array[Control] = []
var b_items: Array[Control] = []
## Each bundle of alike A's: {"text": shown text}. Same for B, in the shuffled order.
var a_groups: Array = []
var b_groups: Array = []
## The lines that should be drawn: Vector2i(A item, B slot) -> true.
var edges:= {}
## The lines drawn: Vector2i(A item, B slot) -> its id in `ink`.
var links:= {}
var solved:= false
var board: PanelContainer
var overlay: Overlay
var ink: InkLayer
var teacher: PenMarks
## The item picked first: [side ("a"/"b"), index], or [] for none.
var armed: Array = []
var press_item: Array = []
var press_at:= Vector2.INF
var drag_to:= Vector2.INF
## A press that began on (or near) a dot: it draws a line, the sheet doesn't scroll.
var dot_hold:= false
## How near a dot a press must be to take it.
static var DOT_GRAB:= 22.0 * UI.TYPE_SCALE
## How near a line's middle a tap must be to erase it.
static var LINE_GRAB:= 16.0 * UI.TYPE_SCALE
var columns: HBoxContainer

## Dots, the picked item's ring and the line following a drag.
class Overlay extends Control:
	var widget
	func _draw() -> void:
		var dot_color = Color(0.1, 0.1, 0.2, 0.75)
		for i in widget.a_items.size():
			draw_circle(widget.dot("a", i), DOT_RADIUS, dot_color)
		for slot in widget.b_items.size():
			draw_circle(widget.dot("b", slot), DOT_RADIUS, dot_color)
		if widget.armed.is_empty(): return
		var at: Vector2 = widget.dot(widget.armed[0], widget.armed[1])
		var ink_color: Color = widget.ink.color
		draw_arc(at, DOT_RADIUS + 5.0, 0.0, TAU, 24, Color(ink_color, 0.6), 2.0, true)
		if widget.drag_to != Vector2.INF:
			draw_line(at, widget.drag_to, Color(ink_color, 0.45), 2.4, true)

func setup(with_question: Question) -> void:
	question = with_question
	var layout: Dictionary = {}
	for entry in question.formulated_variables:
		if entry is Dictionary && entry.has("pairs"): layout = entry
	if layout.is_empty(): layout = question.build_match_layout()
	pairs = layout["pairs"]
	b_order = Array(layout["b_order"]).map(func (i): return int(i))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	board = PanelContainer.new()
	board.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	# Presses go on up too, so the sheet still scrolls when dragged up or down over the columns.
	board.mouse_filter = Control.MOUSE_FILTER_PASS
	board.gui_input.connect(_on_board_input)
	add_child(board)
	columns = HBoxContainer.new()
	columns.add_theme_constant_override("separation", int(GUTTER))
	# The two columns are as wide as their texts need (up to half the room each), side by side
	# from the left: short items (numbers...) don't spread across the whole sheet.
	columns.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(columns)
	var a_column = make_column(columns)
	var b_column = make_column(columns)
	build_groups()
	for group in a_groups:
		a_items.push_back(make_item(a_column, group["text"], HORIZONTAL_ALIGNMENT_RIGHT))
	for group in b_groups:
		b_items.push_back(make_item(b_column, group["text"], HORIZONTAL_ALIGNMENT_LEFT))
	overlay = Overlay.new()
	overlay.widget = self
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(overlay)
	ink = InkLayer.new()
	board.add_child(ink)
	board.resized.connect(overlay.queue_redraw)
	board.resized.connect(fit_columns)
	fit_columns.call_deferred()

## Bundles alike items of each side and lists the lines that should be drawn between them.
func build_groups() -> void:
	var a_label = bundle_labels(pairs.map(func (pair): return Array(pair["a"])))
	var b_label = bundle_labels(pairs.map(func (pair): return Array(pair["b"])))
	var a_of:= {} # bundle label -> A item
	var a_group:= [] # pair -> A item
	for i in pairs.size():
		if !a_of.has(a_label[i]):
			a_of[a_label[i]] = a_groups.size()
			a_groups.push_back({"text": pairs[i]["a_text"]})
		a_group.push_back(a_of[a_label[i]])
	var b_of:= {}
	var b_group:= {} # pair -> B slot
	for p in b_order:
		if !b_of.has(b_label[p]):
			b_of[b_label[p]] = b_groups.size()
			b_groups.push_back({"text": pairs[p]["b_text"]})
		b_group[p] = b_of[b_label[p]]
	for i in pairs.size():
		edges[Vector2i(a_group[i], b_group[i])] = true

## Same label for items sharing any accepted text (chains too: x~y and y~z bundle x, y and z).
func bundle_labels(alt_lists: Array) -> Array:
	var sets = alt_lists.map(func (alts: Array):
		return alts.map(func (alt): return AnswerCheck.comparable(str(alt), question.is_strict)) \
			.filter(func (text: String): return !text.is_empty()))
	var label = range(sets.size())
	for i in sets.size():
		for j in range(i):
			if label[i] == label[j] || !sets[i].any(func (text): return text in sets[j]): continue
			var old = label[i]
			for k in label.size():
				if label[k] == old: label[k] = label[j]
	return label

func make_column(parent: Control) -> VBoxContainer:
	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(column)
	return column

func make_item(column: Control, text: String, align: HorizontalAlignment) -> Control:
	var label = AnswerCheck.make_label(text, false, TEXT_SIZE)
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size.y = 44
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(label)
	return label

## Each column as wide as its widest text, but no more than half the room.
func fit_columns() -> void:
	if !is_instance_valid(board) || board.size.x <= 0.0: return
	var most = maxf((board.size.x - GUTTER) / 2.0, 60.0)
	for items in [a_items, b_items]:
		var widest = 0.0
		for label in items:
			widest = maxf(widest, label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x + 4.0)
		var width = minf(widest, most)
		for label in items:
			if !is_equal_approx(label.custom_minimum_size.x, width): label.custom_minimum_size.x = width

## The item whose dot is nearest `point`, if within reach of it; else [].
func dot_near(point: Vector2) -> Array:
	var best: Array = []
	var best_distance = DOT_GRAB
	for side in ["a", "b"]:
		for i in (a_items if side == "a" else b_items).size():
			var distance = dot(side, i).distance_to(point)
			if distance <= best_distance:
				best_distance = distance
				best = [side, i]
	return best

## Where an item's dot is, in the board's coordinates: right of A's, left of B's.
func dot(side: String, index: int) -> Vector2:
	var item: Control = a_items[index] if side == "a" else b_items[index]
	var rect = Rect2(item.global_position - board.global_position, item.size)
	var y = rect.get_center().y
	return Vector2(rect.end.x + 14.0, y) if side == "a" else Vector2(rect.position.x - 14.0, y)

## The item under a point of the board (its row, either side of the gutter), or [].
func item_at(point: Vector2) -> Array:
	for side in ["a", "b"]:
		var items = a_items if side == "a" else b_items
		for i in items.size():
			var rect = Rect2(items[i].global_position - board.global_position, items[i].size).grow_individual(
				0, 8, 0 if side == "b" else GUTTER / 2.0, 8)
			if side == "b": rect = rect.grow_individual(GUTTER / 2.0, 0, 0, 0)
			if rect.has_point(point): return [side, i]
	return []

func _on_board_input(event: InputEvent) -> void:
	if solved: return
	# Touches near a dot are kept from the sheet too (phones scroll on touch drags).
	if event is InputEventScreenTouch:
		if event.pressed: dot_hold = !dot_near(event.position).is_empty()
		if dot_hold: accept_event()
		return
	if event is InputEventScreenDrag:
		if dot_hold: accept_event()
		return
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press_at = event.position
			var near = dot_near(event.position)
			dot_hold = !near.is_empty()
			press_item = near if dot_hold else item_at(event.position)
			drag_to = Vector2.INF
			# Pressed on a dot: the sheet never sees this press, so it won't scroll.
			if dot_hold: accept_event()
		else:
			if dot_hold: accept_event()
			dot_hold = false
			var released = item_at(event.position)
			var tapped = press_at != Vector2.INF && press_at.distance_to(event.position) <= TAP_SLOP
			drag_to = Vector2.INF
			if !tapped && !press_item.is_empty() && !released.is_empty() && released[0] != press_item[0]:
				# Dragged from one side to the other.
				join(press_item, released)
				armed = []
			elif tapped && line_at(event.position) != null:
				# A tap on a line (around its middle) takes it back.
				var key: Vector2i = line_at(event.position)
				ink.fade(links[key])
				links.erase(key)
				armed = []
				add_to_might.emit(3)
			elif tapped && !released.is_empty():
				# Not accepted: the sheet saw the press, and must see the release too, or its mouse drag
				# never ends (the page would follow the mouse).
				tap(released)
			press_at = Vector2.INF
			press_item = []
			overlay.queue_redraw()
	elif event is InputEventMouseMotion && !press_item.is_empty() && event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var moved: Vector2 = event.position - press_at
		# Sideways is drawing a line; up and down is left to the sheet's scrolling.
		if drag_to != Vector2.INF || (moved.length() > TAP_SLOP && (dot_hold || absf(moved.x) > absf(moved.y))):
			armed = press_item
			drag_to = event.position
			accept_event()
			overlay.queue_redraw()
		elif moved.length() > TAP_SLOP:
			press_item = []

## The drawn line whose middle part is nearest `point`, if close enough; else null. Only the
## middle counts, so taps near the ends still pick the items there.
func line_at(point: Vector2):
	var best = null
	var best_distance = LINE_GRAB
	for key: Vector2i in links:
		var from = dot("a", key.x)
		var to = dot("b", key.y)
		var middle = from.lerp(to, 0.5)
		var near = Geometry2D.get_closest_point_to_segment(point, from.lerp(to, 0.3), from.lerp(to, 0.7))
		var distance = minf(point.distance_to(near), point.distance_to(middle) * 0.8)
		if distance <= best_distance:
			best_distance = distance
			best = key
	return best

## Tap one item, then one on the other side. Tapping the picked one again lets go of it.
func tap(item: Array) -> void:
	if armed.is_empty() || armed[0] == item[0]:
		armed = [] if armed == item else item
	else:
		join(armed, item)
		armed = []

## Joins an A and a B (in either order); joining two already joined takes their line back.
func join(one: Array, other: Array) -> void:
	var a: int = one[1] if one[0] == "a" else other[1]
	var b: int = other[1] if other[0] == "b" else one[1]
	var key = Vector2i(a, b)
	if links.has(key):
		ink.fade(links[key])
		links.erase(key)
	else:
		links[key] = ink.add(InkLayer.line(dot("a", a), dot("b", b)))
	add_to_might.emit(3)

## Worth one answer per line that should be drawn.
func weight() -> float:
	return maxf(edges.size(), 1.0)

## Nothing joined: the student didn't try this one.
func is_blank() -> bool:
	return links.is_empty()

func get_attempt() -> Array:
	var res = []
	for key in links: res.push_back("%s → %s" % [a_groups[key.x]["text"], b_groups[key.y]["text"]])
	return res

func solve() -> bool:
	solved = true
	armed = []
	overlay.queue_redraw()
	return links.size() == edges.size() && links.keys().all(func (key): return edges.has(key))

func play_marks() -> void:
	if teacher == null: teacher = PenMarks.attach(ink)
	for key in links:
		if !edges.has(key):
			await teacher.cross(dot("a", key.x).lerp(dot("b", key.y), 0.5), 22.0)
	for key in edges:
		if !links.has(key):
			await teacher.play(InkLayer.line(dot("a", key.x), dot("b", key.y)), PenMarks.RED, 2.6)
