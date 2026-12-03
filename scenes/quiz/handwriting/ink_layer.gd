class_name InkLayer
extends Control

## The student's own pen marks on an answer (circled choices, V/F letters, matching lines):
## each mark is drawn in quickly, stroke by stroke, and can be taken back, fading out like
## erased ink. Unlike PenMarks (the teacher's, which stay and are awaited), marks here come and go
## with every tap.
##   var ink = InkLayer.new(); some_non_container.add_child(ink)
##   var id = ink.add(InkLayer.loop(rect))
##   ink.fade(id)

## Pixels of stroke per second.
const SPEED = 1500.0
## Short marks (a V, an F) still take this long per stroke, or they'd just pop in.
const MIN_STROKE_TIME = 0.14
const FADE_TIME = 0.3
const LIFT_COST = 0.3

var color:= Color(0.06, 0.1, 0.36)
var width:= 2.6
## id -> {"strokes", "cums", "lens", "total", "done", "alpha", "fading", "color", "width"}
var marks:= {}
var next_id:= 1
var sound: PenSound
## The student's pen shows while a mark is drawn, then fades away.
var show_pen:= true
var pen_tip:= Vector2.ZERO
var pen_alpha:= 0.0
const PEN_OPACITY = 0.35

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if Main.data != null: color = Main.data.get_pen_color()
	sound = PenSound.make()
	add_child(sound)
	set_process(false)

## Starts drawing `strokes` (polylines in this layer's coordinates). Returns the mark's id.
func add(strokes: Array, with_color = null, with_width:= -1.0) -> int:
	strokes = strokes.filter(func (s): return !s.is_empty())
	var mark = {"strokes": strokes, "cums": [], "lens": [], "total": 0.0, "done": 0.0, "alpha": 1.0,
		"fading": false, "color": with_color if with_color != null else color,
		"width": with_width if with_width > 0.0 else width}
	for s in strokes:
		var cum = Hershey.lengths(s)
		mark["cums"].append(cum)
		mark["lens"].append(maxf(cum[cum.size() - 1], 1.0))
		mark["total"] += maxf(cum[cum.size() - 1], 1.0)
	mark["speed"] = minf(SPEED, mark["total"] / maxf(MIN_STROKE_TIME * strokes.size(), 0.001))
	var id = next_id
	next_id += 1
	marks[id] = mark
	set_process(true)
	return id

## Shows a mark whole at once (no drawing).
func finish(id: int) -> void:
	if marks.has(id): marks[id]["done"] = marks[id]["total"]
	queue_redraw()

## Takes a mark back: it fades out, then it's gone.
func fade(id: int) -> void:
	if !marks.has(id): return
	marks[id]["fading"] = true
	if sound != null: sound.erase()
	set_process(true)

func clear() -> void:
	marks.clear()
	queue_redraw()

func _process(delta: float) -> void:
	var drawing = false
	for id in marks.keys():
		var mark: Dictionary = marks[id]
		if mark["fading"]:
			mark["alpha"] -= delta / FADE_TIME
			if mark["alpha"] <= 0.0: marks.erase(id)
		elif mark["done"] < mark["total"]:
			mark["done"] = minf(mark["total"], mark["done"] + mark.get("speed", SPEED) * delta)
			pen_tip = tip_of(mark)
			drawing = true
	if sound != null: sound.scratch(drawing, str(next_id))
	pen_alpha = move_toward(pen_alpha, 1.0 if drawing else 0.0, delta * (8.0 if drawing else 3.0))
	queue_redraw()
	if !drawing && pen_alpha <= 0.0 && !marks.values().any(func (m): return m["fading"]):
		if sound != null: sound.scratch(false)
		set_process(false)

## Where the pen is on a mark being drawn.
func tip_of(mark: Dictionary) -> Vector2:
	var along: float = mark["done"]
	for k in mark["strokes"].size():
		if along <= mark["lens"][k]: return Hershey.point_along(mark["strokes"][k], mark["cums"][k], along)
		along -= mark["lens"][k]
	var last: PackedVector2Array = mark["strokes"].back()
	return last[last.size() - 1]

func _draw() -> void:
	for mark in marks.values():
		var along: float = mark["done"]
		var ink = Color(mark["color"], mark["color"].a * clampf(mark["alpha"], 0.0, 1.0))
		for k in mark["strokes"].size():
			if along <= 0.0: break
			Hershey.draw_partial(self, mark["strokes"][k], mark["cums"][k], along, ink, mark["width"])
			along -= mark["lens"][k]
	if show_pen && pen_alpha > 0.01:
		var a = pen_alpha * PEN_OPACITY
		Hershey.draw_pen(self, pen_tip, Color(0.12, 0.12, 0.16, a), Color(0.78, 0.62, 0.25, a), 0.8)

# ==============================================================================
# SHAPES — hand-made, never twice the same.
# ==============================================================================
## A loop drawn around `rect` the way a pen circles something: it starts somewhere up-left,
## isn't quite round, leans a little and overshoots where it began.
static func loop(rect: Rect2, margin:= Vector2(10, 6)) -> Array:
	var center = rect.get_center() + Vector2(randf_range(-2.5, 2.5), randf_range(-1.5, 1.5))
	# Never quite the shape asked for: a little wider or taller, and leaning.
	var radius = (rect.size / 2.0 + margin) * Vector2(randf_range(0.92, 1.12), randf_range(0.88, 1.15))
	var start = randf_range(-2.8, -1.2)
	var sweep = TAU * randf_range(1.05, 1.22)
	var tilt = randf_range(-0.22, 0.22)
	# The hand drifts in and out (two slow waves), the curve flattens in places, and the end
	# runs past the start, a bit inside or outside it.
	var wobble = [randf_range(0.04, 0.1), randf() * TAU, randf_range(0.02, 0.06), randf() * TAU]
	var drift = randf_range(-0.14, 0.1)
	var points = PackedVector2Array()
	var steps = 30
	for k in steps + 1:
		var t = k / float(steps)
		var a = start + sweep * t
		var scale = 1.0 + wobble[0] * sin(a * 2.0 + wobble[1]) + wobble[2] * sin(a * 3.0 + wobble[3]) + drift * t
		var p = Vector2(cos(a) * radius.x, sin(a) * radius.y) * scale
		p += Vector2(randf_range(-0.8, 0.8), randf_range(-0.8, 0.8))
		points.append(center + p.rotated(tilt))
	return [Hershey.smooth(points)]

## A capital letter printed with a pen, the way one writes to look typed (not cursive): plain
## strokes, a touch unsteady. V and F so far (anything else falls back to cursive). `box` is
## the letter's cell: it fills most of its height.
static func print_letter(letter: String, box: Rect2) -> Array:
	var h = box.size.y * 0.78
	var w = h * 0.62
	var origin = box.get_center() - Vector2(w, h) / 2.0 + Vector2(randf_range(-1, 1), randf_range(-1, 1))
	var slant = randf_range(-0.05, 0.1)
	var at = func (x: float, y: float) -> Vector2:
		return origin + Vector2(x * w + (1.0 - y) * h * slant, y * h) + Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6))
	var shape: Array
	match letter.to_upper():
		"V": shape = [[[0.0, 0.0], [0.27, 0.55], [0.5, 1.0], [0.75, 0.48], [1.0, 0.0]]]
		"F": shape = [[[0.08, 1.0], [0.06, 0.5], [0.05, 0.0]], [[0.05, 0.0], [0.55, 0.0], [0.95, 0.01]],
			[[0.06, 0.48], [0.45, 0.47], [0.75, 0.47]]]
		_: return Hershey.text_strokes(letter, Vector2(origin.x, origin.y + h), h / 22.0, randi())
	var strokes = []
	for points in shape:
		var line = PackedVector2Array()
		for p in points: line.append(at.call(p[0], p[1]))
		strokes.append(line)
	return strokes

## A line from `from` to `to`, a little bowed and unsteady, as drawn freehand.
static func line(from: Vector2, to: Vector2) -> Array:
	var points = PackedVector2Array()
	var steps = maxi(int(from.distance_to(to) / 24.0), 3)
	var bow = randf_range(-6.0, 6.0) * clampf(from.distance_to(to) / 300.0, 0.3, 1.0)
	var normal = (to - from).orthogonal().normalized()
	for k in steps + 1:
		var t = k / float(steps)
		points.append(from.lerp(to, t) + normal * (sin(t * PI) * bow + randf_range(-0.7, 0.7)))
	return [Hershey.smooth(points)]

## Handwritten text with its baseline's left end at `at`.
static func writing(text: String, at: Vector2, px:= 1.3) -> Array:
	return Hershey.text_strokes(text, at, px, randi())
