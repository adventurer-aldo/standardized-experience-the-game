class_name Handwriting
extends Control

## Writes a TextEdit's text by hand. The TextEdit still does the typing (caret, keys, paste,
## undo, selection) but draws nothing; this overlay lays the text out in single-stroke cursive
## (Hershey) and a pen inks each letter stroke by stroke, travelling between strokes and over
## spaces with the nib lifted. Letters typed in the middle make the pen go back for them.
## Erased letters get a quick strikethrough and fade out.
##   var hand = Handwriting.attach($Attempt/Text)
## Selection is the TextEdit's own (mouse here, Shift+arrows, Ctrl+A...), drawn as a highlight
## behind the strokes. Corrections can be drawn on top through `marks` (a PenMarks).

const BASE_PX = 1.5
## The TextEdit font size BASE_PX matches; bigger or smaller fonts scale the writing.
const BASE_FONT_SIZE = 33.0
## Slowest the pen goes (px of stroke per second), and how hard it chases a backlog.
const MIN_SPEED = 380.0
const CATCH_UP = 9.0
## Lifted travel counts this fraction of its distance in time.
const LIFT_COST = 0.35
const STRIKE_TIME = 0.16
const ERASE_TIME = 0.4
const SELECTION = Color(0.33, 0.48, 0.82, 0.3)
const HINT_ALPHA = 0.28
## The pen is see-through so it never hides the text behind it.
const PEN_OPACITY = 0.35
## false hides the 2D pen, for when something else shows it (the 3D desk's pen).
var show_pen:= true
## TextEdit colors made invisible: the overlay draws instead.
const HIDDEN_COLORS = ["font_color", "font_readonly_color", "font_selected_color", "caret_color",
	"selection_color", "current_line_color", "word_highlighted_color", "font_placeholder_color",
	"search_result_color", "search_result_border_color", "caret_background_color"]

var text_edit: TextEdit
var px:= BASE_PX
var line_width:= 2.2
var ink_color:= Color(0.06, 0.1, 0.36)
## Per-letter tilt/size/height wobble; 0 writes every letter identically.
var jitter:= 1.0

## One entry per character of the text, "\n" included: {ch, id, line, col, row, x, adv,
## items: [{p, cum, len, ink}], first, static_len, started, travel_from, travel_len, done, complete}.
var chars: Array = []
var previous:= ""
var next_id:= 1
var rows:= 1
## (line, col) -> Vector2(x, row) for every caret position.
var spots:= {}
## row -> [[x, line, col], ...] caret boundaries on that row (for clicks).
var boundaries:= {}
var pen_pos:= Vector2.ZERO
var pen_down:= false
var pen_alpha:= 0.0
var time:= 0.0
## Seconds the pen has rested; after IDLE_BOB it bobs gently while it waits.
var idle:= 0.0
const IDLE_BOB = 2.0
## Erased letters fading out: {"chars": Array, "strikes": [[from, to]], "age": float}.
var ghosts: Array = []
var hint_text:= ""
## Rows reserved under the text (for corrections).
var extra_rows:= 0
## Rows handed out by reserve_rows so far.
var reserved:= 0
## Each row's writing centred in the box (fill-in-the-blank lines).
var align_center:= false
## The box widens to fit what's written instead of wrapping (up to its container's width),
## never narrower than base_width.
var grow_width:= false
var base_width:= 0.0
var drag_anchor:= Vector2i(-1, -1)
var sound: PenSound
var marks: PenMarks

static func attach(to: TextEdit) -> Handwriting:
	var hand = Handwriting.new()
	hand.text_edit = to
	to.set_meta("handwriting", hand)
	to.add_child(hand)
	return hand

static func of(text_edit: Control) -> Handwriting:
	return text_edit.get_meta("handwriting") if text_edit != null && text_edit.has_meta("handwriting") else null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_IBEAM
	px = BASE_PX * text_edit.get_theme_font_size("font_size") / BASE_FONT_SIZE
	line_width = maxf(1.4, 2.2 * px / BASE_PX)
	ink_color = Main.data.get_pen_color()
	for color_name in HIDDEN_COLORS:
		text_edit.add_theme_color_override(color_name, Color.TRANSPARENT)
	text_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	text_edit.scroll_fit_content_height = false
	for bar in [text_edit.get_h_scroll_bar(), text_edit.get_v_scroll_bar()]:
		bar.modulate = Color.TRANSPARENT
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_edit.text_changed.connect(sync_text)
	text_edit.text_set.connect(sync_text)
	text_edit.caret_changed.connect(wake)
	text_edit.focus_entered.connect(wake)
	text_edit.focus_exited.connect(wake)
	resized.connect(relayout)
	sound = PenSound.make()
	add_child(sound)
	marks = PenMarks.attach(self)
	# Whatever is already there counts as written.
	previous = text_edit.text
	for i in previous.length(): chars.append(new_char(previous[i]))
	relayout()
	finish_writing()
	pen_pos = spot_position(end_spot_key())

func new_char(ch: String) -> Dictionary:
	next_id += 1
	return {"ch": ch, "id": next_id, "line": 0, "col": 0, "row": 0, "x": 0.0, "adv": 0.0,
		"items": [], "first": Vector2.ZERO, "static_len": 0.0, "started": false,
		"travel_from": Vector2.ZERO, "travel_len": 0.0, "done": 0.0, "complete": false}

## Everything written so far appears at once (no pen).
func finish_writing() -> void:
	for c in chars:
		c["started"] = true
		c["travel_len"] = 0.0
		c["done"] = c["static_len"]
		c["complete"] = true
	queue_redraw()

# ==============================================================================
# LAYOUT
# ==============================================================================
func row_height() -> float:
	return Hershey.ROW_UNITS * px

func margin(side: Side) -> float:
	return text_edit.get_theme_stylebox("normal").get_margin(side)

func baseline(row: int) -> float:
	return margin(SIDE_TOP) + row * row_height() + Hershey.BASELINE_FROM_TOP * px

func right_edge() -> float:
	return size.x - margin(SIDE_RIGHT) - 4.0

## Word-wraps the text into rows and rebuilds every letter's strokes there.
func relayout() -> void:
	if text_edit == null: return
	if grow_width: fit_width()
	var left = margin(SIDE_LEFT)
	var edge = right_edge()
	var row = 0
	var x = left
	var line = 0
	var col = 0
	spots = {}
	boundaries = {}
	var i = 0
	while i < chars.size():
		var c: Dictionary = chars[i]
		if c["ch"] == "\n":
			place(c, row, x, line, col, 0.0)
			row += 1
			x = left
			line += 1
			col = 0
			i += 1
			continue
		if c["ch"] == " ":
			var space = Hershey.advance(" ", px)
			place(c, row, x, line, col, space)
			x += space
			col += 1
			i += 1
			continue
		# A word goes to the next row whole if it doesn't fit (or letter by letter if it never would).
		var j = i
		var width = 0.0
		while j < chars.size() && chars[j]["ch"] != " " && chars[j]["ch"] != "\n":
			width += Hershey.advance(chars[j]["ch"], px)
			j += 1
		if x + width > edge && x > left:
			row += 1
			x = left
		for k in range(i, j):
			var advance = Hershey.advance(chars[k]["ch"], px)
			if x + advance > edge && x > left:
				row += 1
				x = left
			place(chars[k], row, x, line, col, advance)
			x += advance
			col += 1
		i = j
	spots[Vector2i(line, col)] = Vector2(x, row)
	add_boundary(row, x, line, col)
	rows = row + 1
	if align_center: center_rows(left, edge)
	for c in chars: build_items(c)
	update_height()
	queue_redraw()

## Widens (or narrows back) the TextEdit to what's written, between base_width and its parent.
func fit_width() -> void:
	var needed = margin(SIDE_LEFT) + margin(SIDE_RIGHT) + 12.0
	for c in chars: needed += c["adv"] if c["adv"] > 0.0 else Hershey.advance(c["ch"], px)
	var limit = INF
	var holder = text_edit.get_parent() as Control
	if holder != null && holder.size.x > 0.0: limit = holder.size.x
	var width = maxf(base_width, minf(needed, limit))
	if !is_equal_approx(text_edit.custom_minimum_size.x, width):
		text_edit.custom_minimum_size.x = width

## Shifts each row so its writing sits in the middle (letters, caret spots, click targets).
func center_rows(left: float, edge: float) -> void:
	var ends = {}
	for row in boundaries:
		var widest = left
		for entry in boundaries[row]: widest = maxf(widest, entry[0])
		ends[row] = widest
	var shift = {}
	for row in ends: shift[row] = maxf((edge - ends[row]) / 2.0, 0.0)
	for c in chars: c["x"] += shift.get(c["row"], 0.0)
	for key in spots:
		var spot: Vector2 = spots[key]
		spots[key] = Vector2(spot.x + shift.get(int(spot.y), 0.0), spot.y)
	for row in boundaries:
		for entry in boundaries[row]: entry[0] += shift[row]

func place(c: Dictionary, row: int, x: float, line: int, col: int, advance: float) -> void:
	c["row"] = row
	c["x"] = x
	c["line"] = line
	c["col"] = col
	c["adv"] = advance
	spots[Vector2i(line, col)] = Vector2(x, row)
	add_boundary(row, x, line, col)

func add_boundary(row: int, x: float, line: int, col: int) -> void:
	if !boundaries.has(row): boundaries[row] = []
	boundaries[row].append([x, line, col])

func build_items(c: Dictionary) -> void:
	var strokes = Hershey.char_strokes(c["ch"], c["x"], baseline(c["row"]), px, c["id"] * 7919, jitter)
	var items: Array = []
	var total = 0.0
	var last = null
	for s: PackedVector2Array in strokes:
		if last != null && last.distance_to(s[0]) > 1.5:
			var lift = last.distance_to(s[0]) * LIFT_COST
			items.append({"p": PackedVector2Array([last, s[0]]), "len": lift, "ink": false})
			total += lift
		var cum = Hershey.lengths(s)
		var length = maxf(cum[cum.size() - 1], 1.0)
		items.append({"p": s, "cum": cum, "len": length, "ink": true})
		total += length
		last = s[s.size() - 1]
	c["items"] = items
	c["static_len"] = total
	# Letterless characters (spaces) still move the pen along.
	c["first"] = strokes[0][0] if !strokes.is_empty() else Vector2(c["x"] + c["adv"], baseline(c["row"]) - 2.0 * px)
	if c["complete"]: c["done"] = c["travel_len"] + total

func update_height() -> void:
	var hint_rows = 1 if hint_wraps() else 0
	var height = margin(SIDE_TOP) + margin(SIDE_BOTTOM) + (rows + hint_rows + extra_rows) * row_height()
	if !is_equal_approx(text_edit.custom_minimum_size.y, height):
		text_edit.custom_minimum_size.y = height

# ==============================================================================
# TYPING
# ==============================================================================
## Keeps the letters in step with the TextEdit: what stayed keeps its ink, what's new waits for
## the pen, what's gone is struck out.
func sync_text() -> void:
	var text = text_edit.text
	if text == previous: return
	var old = previous
	var limit = mini(old.length(), text.length())
	var p = 0
	while p < limit && old[p] == text[p]: p += 1
	var s = 0
	while s < limit - p && old[old.length() - 1 - s] == text[text.length() - 1 - s]: s += 1
	var removed = chars.slice(p, old.length() - s)
	var inserted: Array = []
	for i in range(p, text.length() - s): inserted.append(new_char(text[i]))
	chars = chars.slice(0, p) + inserted + chars.slice(old.length() - s)
	previous = text
	if !removed.is_empty(): erase(removed)
	relayout()
	wake()

## Starts updating again (it sleeps while nothing moves, so idle answers cost nothing).
func wake() -> void:
	set_process(true)
	queue_redraw()

func erase(removed: Array) -> void:
	var inked = removed.filter(func (c): return c["started"] && c["done"] > c["travel_len"])
	if inked.is_empty(): return
	var by_row = {}
	for c in inked:
		if c["ch"] == "\n": continue
		var span: Vector2 = by_row.get(c["row"], Vector2(INF, -INF))
		by_row[c["row"]] = Vector2(minf(span.x, c["x"]), maxf(span.y, c["x"] + c["adv"]))
	var strikes: Array = []
	for row in by_row:
		var y = baseline(row) - 4.5 * px
		strikes.append([Vector2(by_row[row].x - 2.0, y + randf_range(-1, 1)), Vector2(by_row[row].y + 2.0, y + randf_range(-2, 2))])
	ghosts.append({"chars": inked, "strikes": strikes, "age": 0.0})
	sound.erase()

func _process(delta: float) -> void:
	time += delta
	if text_edit.text != previous: sync_text()
	var backlog = 0.0
	for c in chars:
		if c["complete"]: continue
		backlog += (c["travel_len"] + c["static_len"] - c["done"]) if c["started"] \
			else pen_pos.distance_to(c["first"]) * LIFT_COST + c["static_len"]
	var writing = backlog > 0.01
	pen_down = false
	var key = ""
	# A fresh strikethrough is drawn by the pen first; writing waits for it.
	var striking = ghosts.filter(func (ghost): return ghost["age"] < STRIKE_TIME && !ghost["strikes"].is_empty())
	if !striking.is_empty():
		var ghost: Dictionary = striking.back()
		var line: Array = ghost["strikes"][0]
		pen_pos = line[0].lerp(line[1], clampf(ghost["age"] / STRIKE_TIME, 0.0, 1.0))
		pen_down = true
		key = "strike"
		writing = false
	elif writing:
		var budget = maxf(MIN_SPEED, backlog * CATCH_UP) * delta
		for c in chars:
			if c["complete"]: continue
			if !c["started"]: start(c)
			var step = minf(budget, c["travel_len"] + c["static_len"] - c["done"])
			c["done"] += step
			budget -= step
			locate(c)
			key = c["ch"]
			if c["done"] >= c["travel_len"] + c["static_len"] - 0.001: c["complete"] = true
			if budget <= 0.0: break
	if striking.is_empty() && !writing:
		# Resting: the pen waits by the caret, wherever it goes.
		var rest = spot_position(caret_key())
		pen_pos = pen_pos.lerp(rest, 1.0 - exp(-14.0 * delta))
		idle += delta
	else:
		idle = 0.0
	sound.scratch(pen_down && (writing || !striking.is_empty()), key, minf(backlog / 200.0, 1.0))
	for ghost in ghosts: ghost["age"] += delta
	ghosts = ghosts.filter(func (ghost): return ghost["age"] < ERASE_TIME)
	var focused = text_edit.has_focus()
	var shown = writing || (focused && text_edit.editable)
	pen_alpha = move_toward(pen_alpha, 1.0 if shown else 0.0, delta * 4.0)
	queue_redraw()
	if !writing && ghosts.is_empty() && !focused && pen_alpha <= 0.0:
		set_process(false)

func start(c: Dictionary) -> void:
	c["started"] = true
	c["travel_from"] = pen_pos
	var distance = pen_pos.distance_to(c["first"])
	c["travel_len"] = distance * LIFT_COST if distance > 1.5 else 0.0
	c["done"] = 0.0

## Puts the pen where letter `c` has got to.
func locate(c: Dictionary) -> void:
	var along: float = c["done"]
	if along < c["travel_len"]:
		pen_pos = c["travel_from"].lerp(c["first"], along / c["travel_len"])
		return
	along -= c["travel_len"]
	for item in c["items"]:
		if along < item["len"]:
			if item["ink"]:
				pen_pos = Hershey.point_along(item["p"], item["cum"], along)
				pen_down = true
			else:
				pen_pos = item["p"][0].lerp(item["p"][1], along / item["len"])
			return
		along -= item["len"]
	if c["items"].is_empty(): pen_pos = c["first"]
	else:
		var last: PackedVector2Array = c["items"].back()["p"]
		pen_pos = last[last.size() - 1]

# ==============================================================================
# DRAWING
# ==============================================================================
func _draw() -> void:
	draw_selection()
	draw_hint()
	for c in chars: draw_char_ink(c, INF if c["complete"] else c["done"] - c["travel_len"], ink_color)
	for ghost in ghosts: draw_ghost(ghost)
	draw_caret()
	if show_pen && pen_alpha > 0.01:
		var tip = pen_pos - (Vector2.ZERO if pen_down else Vector2(0, 5.0 * px))
		if idle > IDLE_BOB:
			# Starts from rest and eases in, so the bob has no jump.
			var ease_in = clampf((idle - IDLE_BOB) / 0.6, 0.0, 1.0)
			tip.y -= (1.0 - cos((idle - IDLE_BOB) * 2.4)) * 2.5 * px * ease_in
		var a = pen_alpha * PEN_OPACITY
		Hershey.draw_pen(self, tip, Color(0.12, 0.12, 0.16, a), Color(0.78, 0.62, 0.25, a), px / BASE_PX)

func draw_char_ink(c: Dictionary, along: float, color: Color) -> void:
	if !c["started"] && along != INF: return
	for item in c["items"]:
		if along <= 0.0: return
		if item["ink"]: Hershey.draw_partial(self, item["p"], item["cum"], along, color, line_width)
		along -= item["len"]

func draw_ghost(ghost: Dictionary) -> void:
	var age: float = ghost["age"]
	var fade = 1.0 - clampf((age - STRIKE_TIME) / (ERASE_TIME - STRIKE_TIME), 0.0, 1.0)
	var color = Color(ink_color, ink_color.a * fade)
	for c in ghost["chars"]:
		draw_char_ink(c, INF if c["complete"] else c["done"] - c["travel_len"], color)
	var strike = clampf(age / STRIKE_TIME, 0.0, 1.0)
	for line in ghost["strikes"]:
		draw_line(line[0], line[0].lerp(line[1], strike), color, line_width, true)

func draw_selection() -> void:
	if !text_edit.has_selection(): return
	var from = Vector2i(text_edit.get_selection_from_line(), text_edit.get_selection_from_column())
	var to = Vector2i(text_edit.get_selection_to_line(), text_edit.get_selection_to_column())
	for c in chars:
		var at = Vector2i(c["line"], c["col"])
		if at < from || at >= to: continue
		var width = c["adv"] if c["ch"] != "\n" else 6.0 * px
		var top = margin(SIDE_TOP) + c["row"] * row_height() + 2.0 * px
		draw_rect(Rect2(c["x"], top, width, row_height() - 4.0 * px), SELECTION)

func caret_key() -> Vector2i:
	return Vector2i(text_edit.get_caret_line(), text_edit.get_caret_column())

func end_spot_key() -> Vector2i:
	var best = Vector2i.ZERO
	for key in spots:
		if key > best: best = key
	return best

## Baseline position of a caret spot.
func spot_position(key: Vector2i) -> Vector2:
	var spot: Vector2 = spots.get(key, spots.get(end_spot_key(), Vector2(margin(SIDE_LEFT), 0)))
	return Vector2(spot.x, baseline(int(spot.y)))

func draw_caret() -> void:
	if !text_edit.has_focus() || !text_edit.editable || fmod(time, 1.0) > 0.6: return
	var at = spot_position(caret_key())
	draw_line(at + Vector2(0, -19.0 * px), at + Vector2(0, 3.0 * px), Color(ink_color, 0.45), maxf(1.5, px))

# ==============================================================================
# HINT — faint next word after the caret (Practice); NextWordHint decides what it says.
# ==============================================================================
func set_hint(text: String) -> void:
	if text == hint_text: return
	hint_text = text
	update_height()
	queue_redraw()

func hint_start() -> Vector2:
	var at = spot_position(caret_key())
	if hint_wraps():
		var spot: Vector2 = spots.get(caret_key(), Vector2(0, rows - 1))
		return Vector2(margin(SIDE_LEFT), baseline(int(spot.y) + 1))
	return at

func hint_wraps() -> bool:
	if hint_text.is_empty() || text_edit == null: return false
	return spot_position(caret_key()).x + Hershey.text_width(hint_text, px) > right_edge()

func draw_hint() -> void:
	if hint_text.is_empty(): return
	var text = hint_text.strip_edges(true, false) if hint_wraps() else hint_text
	var color = Color(ink_color, HINT_ALPHA)
	for s in Hershey.text_strokes(text, hint_start(), px, 3, 0.0):
		if s.size() == 1: draw_circle(s[0], line_width * 0.5, color)
		else: draw_polyline(s, color, line_width * 0.8, true)

# ==============================================================================
# MOUSE — clicks and drags set the TextEdit's caret and selection on these letters.
# ==============================================================================
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			# The caret moves before focusing: focusing shows the on-screen keyboard with the caret
			# where it is at that moment.
			var at = spot_at(event.position)
			if event.double_click:
				select_word(at)
			elif event.shift_pressed:
				var origin = Vector2i(text_edit.get_selection_origin_line(), text_edit.get_selection_origin_column()) \
					if text_edit.has_selection() else caret_key()
				text_edit.select(origin.x, origin.y, at.x, at.y)
			else:
				text_edit.deselect()
				text_edit.set_caret_line(at.x)
				text_edit.set_caret_column(at.y)
				drag_anchor = at
			text_edit.grab_focus()
			show_keyboard()
		else:
			if drag_anchor.x >= 0 && text_edit.has_selection(): show_keyboard()
			drag_anchor = Vector2i(-1, -1)
		accept_event()
	elif event is InputEventMouseMotion && drag_anchor.x >= 0 && event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var at = spot_at(event.position)
		if at == drag_anchor:
			text_edit.deselect()
			text_edit.set_caret_line(at.x)
			text_edit.set_caret_column(at.y)
		else:
			text_edit.select(drag_anchor.x, drag_anchor.y, at.x, at.y)
		accept_event()

## Shows the on-screen keyboard (again) with the TextEdit's current text and caret. The phone's
## keyboard keeps its own copy of both and edits by them: when this overlay moves the caret and
## the keyboard isn't told, erasing mid-text deletes at the old spot and the text gets garbled.
## Calling it on every tap also brings the keyboard back after it was closed with the field
## still focused.
func show_keyboard() -> void:
	if !text_edit.editable || !text_edit.virtual_keyboard_enabled: return
	if !DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): return
	var start = -1
	var end = text_index(caret_key())
	if text_edit.has_selection():
		start = text_index(Vector2i(text_edit.get_selection_from_line(), text_edit.get_selection_from_column()))
		end = text_index(Vector2i(text_edit.get_selection_to_line(), text_edit.get_selection_to_column()))
	DisplayServer.virtual_keyboard_show(text_edit.text, text_edit.get_global_rect(),
		DisplayServer.KEYBOARD_TYPE_MULTILINE, -1, start, end)

## Character index in the whole text of a (line, column) spot.
func text_index(at: Vector2i) -> int:
	var index = 0
	for line in mini(at.x, text_edit.get_line_count()):
		index += text_edit.get_line(line).length() + 1
	return index + at.y

## The caret spot (line, column) nearest to a point.
func spot_at(point: Vector2) -> Vector2i:
	var row = clampi(int((point.y - margin(SIDE_TOP)) / row_height()), 0, rows - 1)
	while row > 0 && !boundaries.has(row): row -= 1
	var best = Vector2i.ZERO
	var best_distance = INF
	for entry in boundaries.get(row, []):
		var distance = absf(entry[0] - point.x)
		if distance < best_distance:
			best_distance = distance
			best = Vector2i(entry[1], entry[2])
	return best

func select_word(at: Vector2i) -> void:
	var text = text_edit.get_line(at.x)
	var from = at.y
	var to = at.y
	while from > 0 && text[from - 1] != " ": from -= 1
	while to < text.length() && text[to] != " ": to += 1
	if from == to: return
	text_edit.select(at.x, from, at.x, to)

# ==============================================================================
# CORRECTION HELPERS — where things are, in this overlay's coordinates.
# ==============================================================================
## [[from, to], ...] baseline segments a line of the answer covers (one per row it spans),
## from column `from_col` on.
func line_segments(line: int, from_col:= 0) -> Array:
	var spans = {}
	for c in chars:
		if c["line"] != line || c["ch"] == "\n" || c["col"] < from_col: continue
		var span: Vector2 = spans.get(c["row"], Vector2(INF, -INF))
		spans[c["row"]] = Vector2(minf(span.x, c["x"]), maxf(span.y, c["x"] + c["adv"]))
	var out: Array = []
	for row in spans:
		out.append([Vector2(spans[row].x, baseline(row)), Vector2(spans[row].y, baseline(row))])
	return out

## Baseline position right after the end of a line.
func line_end(line: int) -> Vector2:
	var length = text_edit.get_line(line).length() if line < text_edit.get_line_count() else 0
	return spot_position(Vector2i(line, length))

## Reserves `count` empty rows under the text and returns their baselines' left ends.
## They start right under the last written row (on the first one when nothing was written).
func reserve_rows(count: int) -> Array:
	var used = 0
	for c in chars:
		if c["ch"].strip_edges() != "": used = maxi(used, c["row"] + 1)
	var first = used + reserved
	reserved += count
	extra_rows = maxi(0, used + reserved - rows)
	update_height()
	return range(first, first + count).map(func (row): return Vector2(margin(SIDE_LEFT), baseline(row)))

## Centre y of a line's rows (for the order badges).
func line_center_y(line: int) -> float:
	var first = INF
	var last = -INF
	for c in chars:
		if c["line"] != line: continue
		first = minf(first, c["row"])
		last = maxf(last, c["row"])
	if first == INF:
		var spot: Vector2 = spots.get(Vector2i(line, 0), Vector2(0, line))
		first = spot.y
		last = spot.y
	return margin(SIDE_TOP) + (first + last + 1) * row_height() / 2.0
