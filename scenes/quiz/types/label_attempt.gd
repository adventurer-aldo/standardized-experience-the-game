extends VBoxContainer

## Label attempt: tap the image where something is and the pen marks the spot, then a small
## bubble opens beside it to write what is there (by hand, like an open answer). Enter, or a tap
## anywhere else, closes it; a bubble closed empty goes away with its spot. Tap a bubble (or its
## spot) to write in it again; its ✕ erases it. Drag a bubble to move it: its line always runs
## back to the spot.
## Grading: each pointer is checked in order. An area takes one pointer and then goes away
## (unless its label accepts every pointer), so overlapping areas each need their own pointer.
## Corrections only touch what's wrong: a wrong label is struck out with the right one written
## under it, a spot on no area is crossed, and areas nobody labelled get the teacher's own red
## spot and bubble. Afterwards, tapping a spot flashes its whole area.

signal add_to_might(value: int)

const TAP_SLOP = 14.0
## How close a tap must be to a spot to pick it.
const SPOT_HIT = 26.0
## Bubbles keep this far off their spot.
const BUBBLE_GAP = Vector2(20, 12)
static var FONT_SIZE:= 30 if UI.IOS else 24

var question: Question
var labels: Array = []
var canvas: LabelCanvas
var ink: InkLayer
var teacher: PenMarks
## [{"point": Vector2 (normalized), "bubble": PanelContainer, "field": HandField, "close": Button,
##   "side": int, "spot_ink": int, "leader_ink": int, "leader": Array,
##   "area": int, "right": bool, "expected": String}]
var pointers: Array = []
## Areas nobody labelled right, once solved, with the teacher's spot: [{"area", "point"}].
var missed: Array = []
## The teacher's bubbles (same shape as `pointers`, without the student's ink).
var teacher_pointers: Array = []
var solved:= false
var press_at:= Vector2.INF
var was_open:= false

func setup(with_question: Question) -> void:
	question = with_question
	labels = question.labels.filter(func (entry): return entry is Dictionary)
	add_theme_constant_override("separation", 6)
	canvas = LabelCanvas.new()
	canvas.custom_minimum_size = Vector2(0, 320)
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.texture = question.get_label_texture()
	canvas.areas = labels.map(func (entry): return {
		"polygons": LabelCanvas.deserialize_polygons(entry.get("polygons", [])),
		"color": Color(0, 0, 0, 0), "visible": false
	})
	add_child(canvas)
	# Taps are caught on top of the image instead, so dragging over it still scrolls the sheet.
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var catcher = Control.new()
	catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.mouse_filter = Control.MOUSE_FILTER_PASS
	catcher.mouse_default_cursor_shape = Control.CURSOR_CROSS
	catcher.gui_input.connect(_on_canvas_input)
	canvas.add_child(catcher)
	ink = InkLayer.new()
	canvas.add_child(ink)
	canvas.resized.connect(relayout.call_deferred)

func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press_at = event.position
			# Seen now: the press itself moves the focus away and closes the bubble.
			was_open = any_open()
		elif press_at != Vector2.INF && press_at.distance_to(event.position) <= TAP_SLOP:
			press_at = Vector2.INF
			# Not accepted: the sheet saw the press, and must see the release too, or its mouse
			# drag never ends (the page would follow the mouse).
			tap(event.position)

func tap(at: Vector2) -> void:
	if solved:
		var area = area_at(at)
		if area >= 0: canvas.flash_area(area)
		return
	var near = pointer_at(at)
	if !near.is_empty():
		near["field"].grab_focus()
		return
	# With a bubble open (or just dragged), a tap elsewhere only puts it away: a new label
	# takes a tap of its own.
	if was_open:
		close_all()
		return
	if !canvas.image_rect().has_point(at):
		close_all()
		return
	add_pointer(canvas.to_norm(at))

func pointer_at(at: Vector2) -> Dictionary:
	for pointer in pointers:
		if canvas.from_norm(pointer["point"]).distance_to(at) <= SPOT_HIT: return pointer
	return {}

## After solving: the area of the spot tapped (the student's or the teacher's).
func area_at(at: Vector2) -> int:
	var pointer = pointer_at(at)
	if !pointer.is_empty(): return pointer["area"]
	for entry in missed:
		if entry["point"] != Vector2.INF && canvas.from_norm(entry["point"]).distance_to(at) <= SPOT_HIT: return entry["area"]
	return -1

## A bubble is being written in, or holds the focus after being dragged.
func any_open() -> bool:
	var owner = get_viewport().gui_get_focus_owner()
	if owner == null: return false
	return pointers.any(func (pointer): return owner == pointer["bubble"] || pointer["bubble"].is_ancestor_of(owner))

func close_all() -> void:
	var owner = get_viewport().gui_get_focus_owner()
	for pointer in pointers:
		if owner != null && owner == pointer["bubble"]: owner.release_focus()
	for pointer in pointers:
		if pointer["field"].has_focus(): pointer["field"].release_focus()

# ------------------------------------------------------------------------------
# Pointers and their bubbles
# ------------------------------------------------------------------------------
func add_pointer(point: Vector2) -> void:
	close_all()
	var pointer = {"point": point, "side": -1, "spot_ink": -1, "leader_ink": -1, "leader": [],
		"area": -1, "right": false, "expected": "", "seed": randi()}
	make_bubble(pointer, ink.color)
	pointers.push_back(pointer)
	pointer["spot_ink"] = ink.add(spot_strokes(canvas.from_norm(point)), null, 2.4)
	var field: HandField = pointer["field"]
	field.text_changed.connect(func (): add_to_might.emit(1))
	field.submitted.connect(field.release_focus)
	field.focus_entered.connect(open_bubble.bind(pointer))
	field.focus_exited.connect(close_bubble.bind(pointer))
	field.hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pointer["bubble"].gui_input.connect(_on_bubble_input.bind(pointer))
	pointer["bubble"].focus_exited.connect(close_bubble.bind(pointer))
	pointer["close"].pressed.connect(remove_pointer.bind(pointer))
	layout_bubble.call_deferred(pointer, true)
	field.grab_focus.call_deferred()
	add_to_might.emit(2)

## A rounded bubble with a handwritten field in it (and a ✕ to erase it while it's open).
func make_bubble(pointer: Dictionary, border: Color) -> void:
	var bubble = PanelContainer.new()
	# Taken and dragged by the bubble itself (PASS: the phone sheet only replays taps on STOP).
	bubble.mouse_filter = Control.MOUSE_FILTER_PASS
	bubble.focus_mode = Control.FOCUS_CLICK
	bubble.mouse_default_cursor_shape = Control.CURSOR_MOVE
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	bubble.add_child(row)
	var field = HandField.make(FONT_SIZE)
	field.max_width = maxf(canvas.size.x * 0.6, 160.0)
	field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(field)
	var close = Button.new()
	close.text = "✕"
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Erase this label."
	close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close.add_theme_font_size_override("font_size", int(FONT_SIZE * 0.95))
	close.custom_minimum_size = Vector2.ONE * FONT_SIZE * 1.5
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		close.add_theme_color_override(state, Color(border, 0.7))
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.hide()
	row.add_child(close)
	canvas.add_child(bubble)
	pointer["bubble"] = bubble
	pointer["field"] = field
	pointer["close"] = close
	pointer["border"] = border
	style_bubble(pointer, false)
	bubble.minimum_size_changed.connect(func ():
		if !is_instance_valid(bubble) || pointer["side"] < 0: return
		if pointer.get("teacher", false): place_teacher_bubble(pointer)
		else: layout_bubble(pointer, false))

func style_bubble(pointer: Dictionary, open: bool) -> void:
	var border: Color = pointer["border"]
	var style = AnswerCheck.box(Color(1, 1, 1, 0.94 if open else 0.82), Color(border, 0.85 if open else 0.45), 2, 16)
	style.set_content_margin_all(2)
	style.content_margin_left = 6
	if open:
		style.shadow_color = Color(0, 0, 0, 0.18)
		style.shadow_size = 6
		style.shadow_offset = Vector2(0, 2)
	pointer["bubble"].add_theme_stylebox_override("panel", style)

func open_bubble(pointer: Dictionary) -> void:
	if solved: return
	style_bubble(pointer, true)
	pointer["close"].show()
	pointer["bubble"].move_to_front()

## Closing an empty bubble takes its spot back too. Pressing the bubble itself (to drag it)
## doesn't close it.
func close_bubble(pointer: Dictionary) -> void:
	await get_tree().process_frame
	if !pointers.has(pointer) || pointer["field"].has_focus(): return
	var owner = get_viewport().gui_get_focus_owner()
	if !solved && owner != null && (owner == pointer["bubble"] || pointer["bubble"].is_ancestor_of(owner)): return
	if pointer["field"].text.strip_edges().is_empty():
		remove_pointer(pointer)
		return
	style_bubble(pointer, false)
	pointer["close"].hide()

func remove_pointer(pointer: Dictionary) -> void:
	if !pointers.has(pointer): return
	pointers.erase(pointer)
	ink.fade(pointer["spot_ink"])
	ink.fade(pointer["leader_ink"])
	var bubble: Control = pointer["bubble"]
	var tween = bubble.create_tween()
	tween.tween_property(bubble, "modulate:a", 0.0, InkLayer.FADE_TIME)
	tween.tween_callback(bubble.queue_free)
	if !solved: add_to_might.emit(1)

## A small pen ring around the spot, with a dot in it.
func spot_strokes(at: Vector2) -> Array:
	var strokes = InkLayer.loop(Rect2(at - Vector2(4, 4), Vector2(8, 8)), Vector2(3, 3))
	strokes.append(PackedVector2Array([at, at + Vector2(0.6, 0.4)]))
	return strokes

## Puts a bubble beside its spot (on whichever side has room, chosen once so it doesn't jump
## around while it grows) and draws the line from the spot to it.
func layout_bubble(pointer: Dictionary, choose_side: bool) -> void:
	var bubble: Control = pointer["bubble"]
	if !is_instance_valid(bubble) || canvas.size.x <= 0.0: return
	bubble.reset_size()
	var spot = canvas.from_norm(pointer["point"])
	if pointer.has("offset"):
		# Moved by hand: it stays where it was put (kept on the image).
		var limit = canvas.size - bubble.size
		var at: Vector2 = spot + pointer["offset"]
		bubble.position = Vector2(clampf(at.x, 0.0, maxf(limit.x, 0.0)), clampf(at.y, 0.0, maxf(limit.y, 0.0))).round()
		update_leader(pointer, false)
		return
	if choose_side || pointer["side"] < 0:
		var taken = bubble_rects(pointer)
		pointer["side"] = 0
		for side in 4:
			var rect = Rect2(side_position(spot, bubble.size, side), bubble.size)
			if taken.all(func (other: Rect2): return !other.intersects(rect.grow(4))) && Rect2(Vector2.ZERO, canvas.size).encloses(rect):
				pointer["side"] = side
				break
	bubble.position = side_position(spot, bubble.size, pointer["side"])
	update_leader(pointer, choose_side)

## Top-left corner of a bubble on side 0 (up-right), 1 (down-right), 2 (up-left), 3 (down-left).
func side_position(spot: Vector2, bubble_size: Vector2, side: int) -> Vector2:
	var x = spot.x + BUBBLE_GAP.x if side < 2 else spot.x - BUBBLE_GAP.x - bubble_size.x
	var y = spot.y - BUBBLE_GAP.y - bubble_size.y if side % 2 == 0 else spot.y + BUBBLE_GAP.y
	var limit = canvas.size - bubble_size
	return Vector2(clampf(x, 0.0, maxf(limit.x, 0.0)), clampf(y, 0.0, maxf(limit.y, 0.0))).round()

func bubble_rects(except: Dictionary) -> Array:
	var rects = []
	for pointer in pointers + teacher_pointers:
		if pointer == except || !is_instance_valid(pointer["bubble"]): continue
		rects.push_back(Rect2(pointer["bubble"].position, pointer["bubble"].size))
	for pointer in pointers: rects.push_back(Rect2(canvas.from_norm(pointer["point"]) - Vector2(8, 8), Vector2(16, 16)))
	return rects

## The pen line from the spot to the bubble's nearest edge, redrawn when either moves.
func update_leader(pointer: Dictionary, animate: bool) -> void:
	var key = leader_of(pointer)
	if key == pointer["leader"]: return
	pointer["leader"] = key
	ink.marks.erase(pointer["leader_ink"])
	pointer["leader_ink"] = -1
	if key.is_empty(): return
	pointer["leader_ink"] = ink.add(steady_line(key[0], key[1], pointer.get("seed", 0)))
	if !animate: ink.finish(pointer["leader_ink"])

## [from, to] of the line from a spot to its bubble ([] when the bubble is right on it): it
## heads for the bubble's middle and stops at its edge, so it swings round as the bubble moves.
func leader_of(pointer: Dictionary) -> Array:
	var bubble: Control = pointer["bubble"]
	var spot = canvas.from_norm(pointer["point"])
	var rect = Rect2(bubble.position, bubble.size).grow(-6)
	if rect.has_point(spot): return []
	var toward = rect.get_center() - spot
	# Where the way to the middle enters the rect (slab test on each axis).
	var enter = 0.0
	for axis in 2:
		if is_zero_approx(toward[axis]): continue
		var edge = rect.position[axis] if toward[axis] > 0.0 else rect.end[axis]
		enter = maxf(enter, (edge - spot[axis]) / toward[axis])
	var end = spot + toward * clampf(enter, 0.0, 1.0)
	if spot.distance_to(end) < 15.0: return []
	return [(spot + (end - spot).normalized() * 9.0).round(), end.round()]

## A freehand line whose wobble comes from `seed`: redrawn as the bubble moves, it keeps its shape.
static func steady_line(from: Vector2, to: Vector2, seed: int) -> Array:
	var rng = RandomNumberGenerator.new()
	rng.seed = seed
	var points = PackedVector2Array()
	var steps = maxi(int(from.distance_to(to) / 24.0), 3)
	var bow = rng.randf_range(-6.0, 6.0) * clampf(from.distance_to(to) / 300.0, 0.3, 1.0)
	var normal = (to - from).orthogonal().normalized()
	for k in steps + 1:
		var t = k / float(steps)
		points.append(from.lerp(to, t) + normal * (sin(t * PI) * bow + (rng.randf_range(-0.7, 0.7) if k > 0 && k < steps else 0.0)))
	return [Hershey.smooth(points)]

## Tap a bubble to write in it; drag it to move it.
func _on_bubble_input(event: InputEvent, pointer: Dictionary) -> void:
	if solved || !pointers.has(pointer): return
	var bubble: Control = pointer["bubble"]
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		bubble.accept_event()
		if event.pressed:
			pointer["press"] = event.global_position
			pointer["dragging"] = false
		else:
			if !pointer.get("dragging", false) && pointer.get("press", Vector2.INF) != Vector2.INF:
				pointer["field"].grab_focus()
			pointer["press"] = Vector2.INF
			pointer["dragging"] = false
	elif event is InputEventMouseMotion && pointer.get("press", Vector2.INF) != Vector2.INF && event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		bubble.accept_event()
		if !pointer["dragging"] && pointer["press"].distance_to(event.global_position) > TAP_SLOP:
			pointer["dragging"] = true
			bubble.move_to_front()
		if pointer["dragging"]:
			pointer["offset"] = bubble.position + event.relative - canvas.from_norm(pointer["point"])
			layout_bubble(pointer, false)

## Lays everything out again for the canvas's new size (the pen's marks redrawn, not re-inked).
func relayout() -> void:
	if !is_instance_valid(canvas) || canvas.size.x <= 0.0: return
	for pointer in pointers:
		pointer["field"].max_width = maxf(canvas.size.x * 0.6, 160.0)
		ink.marks.erase(pointer["spot_ink"])
		pointer["spot_ink"] = ink.add(spot_strokes(canvas.from_norm(pointer["point"])), null, 2.4)
		ink.finish(pointer["spot_ink"])
		pointer["leader"] = []
		layout_bubble(pointer, false)

# ------------------------------------------------------------------------------
# Correction
# ------------------------------------------------------------------------------
func written(pointer: Dictionary) -> String:
	return pointer["field"].text.strip_edges()

## Worth: the length of the labels' shortest texts (see AnswerCheck.text_weight).
func weight() -> float:
	return AnswerCheck.text_weight(labels.map(func (entry): return AnswerCheck.shortest(Array(entry.get("texts", [])))))

## No pointer, or none with anything written.
func is_blank() -> bool:
	return pointers.all(func (pointer): return written(pointer).is_empty())

func get_attempt() -> Array:
	return pointers.map(written).filter(func (text): return !text.is_empty())

func solve() -> bool:
	solved = true
	for pointer in pointers.duplicate():
		if written(pointer).is_empty(): remove_pointer(pointer)
	for pointer in pointers:
		var field: HandField = pointer["field"]
		field.release_focus()
		field.editable = false
		field.mouse_filter = Control.MOUSE_FILTER_IGNORE
		field.hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pointer["close"].hide()
		pointer["bubble"].mouse_filter = Control.MOUSE_FILTER_IGNORE
		style_bubble(pointer, false)
	var consumed = {}
	var answered = {}
	var all_right = true
	for pointer in pointers:
		var text = written(pointer)
		var candidates = range(labels.size()).filter(func (i):
			return canvas.area_has_point(i, pointer["point"]) && (labels[i].get("repeatable", false) || !consumed.has(i)))
		var right = false
		var expected = ""
		if !candidates.is_empty():
			var fitting = candidates.filter(func (i): return AnswerCheck.is_match(text, Array(labels[i].get("texts", [])), question.is_strict))
			# Overlaps: prefer the area this answer fits, else the one drawn last (on top).
			var chosen: int = fitting[0] if !fitting.is_empty() else candidates.back()
			if !labels[chosen].get("repeatable", false): consumed[chosen] = true
			pointer["area"] = chosen
			right = !fitting.is_empty()
			if right: answered[chosen] = true
			expected = AnswerCheck.closest_alt(text, Array(labels[chosen].get("texts", [""])))
		pointer["right"] = right
		pointer["expected"] = expected
		if !right: all_right = false

	missed = range(labels.size()).filter(func (i): return !answered.has(i)).map(func (i): return {"area": i, "point": Vector2.INF})
	if !missed.is_empty(): all_right = false
	return all_right

## The teacher's pen: wrong labels struck and rewritten, spots on nothing crossed, and the
## areas nobody labelled get a red spot and bubble of their own.
func play_marks() -> void:
	if teacher == null: teacher = PenMarks.attach(canvas)
	for pointer in pointers:
		if pointer["right"]: continue
		var field: HandField = pointer["field"]
		var hand: Handwriting = field.hand
		var lift = Vector2(0, -4.5 * hand.px)
		for segment in hand.line_segments(0):
			await hand.marks.strike(segment[0] + lift - Vector2(3, 0), segment[1] + lift + Vector2(3, 0))
		if pointer["area"] < 0:
			teacher.move_to_front()
			await teacher.cross(canvas.from_norm(pointer["point"]), 22.0)
			continue
		var expected: String = pointer["expected"]
		if expected.is_empty(): continue
		var write_px = hand.px * 0.9
		field.make_room_for(expected, write_px)
		var spots = hand.reserve_rows(1)
		await get_tree().process_frame
		await hand.marks.write(expected, spots[0] + Vector2(2, 0), write_px, PenMarks.RED)

	var taken: Array = pointers.map(func (pointer): return canvas.from_norm(pointer["point"]))
	# An area whose label was just rewritten in the student's own bubble needs no second one.
	var rewritten = pointers.filter(func (pointer): return !pointer["right"] && pointer["area"] >= 0 && !pointer["expected"].is_empty()) \
		.map(func (pointer): return pointer["area"])
	for entry in missed:
		if rewritten.has(entry["area"]):
			entry["point"] = Vector2.INF
			continue
		var texts = Array(labels[entry["area"]].get("texts", [""]))
		var text = str(texts[0]) if !texts.is_empty() else ""
		var spot = canvas.random_point_in_area(entry["area"], taken)
		taken.append(spot)
		entry["point"] = canvas.to_norm(spot)
		await teacher_bubble(entry["point"], text)

## The teacher's own spot, line and bubble, in red, for an area nobody labelled.
func teacher_bubble(point: Vector2, text: String) -> void:
	var pointer = {"point": point, "side": -1, "leader": [], "teacher": true}
	make_bubble(pointer, PenMarks.RED)
	teacher_pointers.append(pointer)
	var field: HandField = pointer["field"]
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pointer["bubble"].mouse_filter = Control.MOUSE_FILTER_IGNORE
	var write_px = field.hand.px * 0.9
	field.min_width = Hershey.text_width(text, write_px) + HandField.MARGIN_X * 2.0 + 16.0
	field.fit()
	pointer["bubble"].modulate.a = 0.0
	await get_tree().process_frame
	place_teacher_bubble(pointer)
	teacher.move_to_front()
	await teacher.play(spot_strokes(canvas.from_norm(point)), PenMarks.RED, 2.4)
	var key: Array = pointer["leader"]
	if !key.is_empty(): await teacher.play(InkLayer.line(key[0], key[1]), PenMarks.RED, 2.2)
	var tween = pointer["bubble"].create_tween()
	tween.tween_property(pointer["bubble"], "modulate:a", 1.0, 0.15)
	await tween.finished
	var spots = field.hand.reserve_rows(1)
	await field.hand.marks.write(text, spots[0] + Vector2(2, 0), write_px, PenMarks.RED)

## Like layout_bubble, but the line is left for the teacher's pen to draw (and stays put).
func place_teacher_bubble(pointer: Dictionary) -> void:
	var bubble: Control = pointer["bubble"]
	bubble.reset_size()
	var spot = canvas.from_norm(pointer["point"])
	if pointer["side"] < 0:
		var taken = bubble_rects(pointer)
		pointer["side"] = 0
		for side in 4:
			var rect = Rect2(side_position(spot, bubble.size, side), bubble.size)
			if taken.all(func (other: Rect2): return !other.intersects(rect.grow(4))) && Rect2(Vector2.ZERO, canvas.size).encloses(rect):
				pointer["side"] = side
				break
	bubble.position = side_position(spot, bubble.size, pointer["side"])
	if pointer["leader"].is_empty(): pointer["leader"] = leader_of(pointer)
