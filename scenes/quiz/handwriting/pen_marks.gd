class_name PenMarks
extends Control

## A teacher's pen: ticks, crosses, strikethroughs, circles and handwritten text, drawn stroke by
## stroke on top of whatever it's added to. Each call waits until its mark is drawn:
##   await marks.tick(Vector2(400, 20))
##   await marks.write("+1,0", Vector2(420, 30))
## Marks stay once drawn. Shapes vary a little every time, so no two ticks are the same.

const RED = Color(0.82, 0.07, 0.07)
const GREEN = Color(0.05, 0.5, 0.15)
## Pixels of stroke per second at correction speed 1 (User screen setting).
const SPEED = 1800.0
## Lifted travel between strokes costs this fraction of its distance.
const LIFT_COST = 0.3

## On top of the User's correction speed: the quiz hurries it when you press Enter.
static var speed_scale:= 1.0

static func speed() -> float:
	var setting = Main.data.correction_speed if Main != null && Main.data != null else 1.0
	return SPEED * setting * speed_scale

## Each job: {"strokes", "cums", "lens", "color", "width", "done", "total", "finished"}.
var jobs: Array = []
var pen_tip:= Vector2.ZERO
var pen_down:= false
var pen_visible:= false
var sound: PenSound

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sound = PenSound.make()
	add_child(sound)

## Marks over the whole of `parent` (which must not be a Container).
static func attach(parent: Control) -> PenMarks:
	var marks = PenMarks.new()
	parent.add_child(marks)
	marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return marks

func _process(delta: float) -> void:
	var active = jobs.filter(func (job): return !job["finished"])
	pen_visible = !active.is_empty()
	pen_down = false
	if active.is_empty():
		sound.scratch(false)
		set_process(false)
		queue_redraw()
		return
	var job: Dictionary = active[0]
	job["done"] = minf(job["total"], job["done"] + speed() * delta)
	locate(job)
	if job["done"] >= job["total"]: job["finished"] = true
	sound.scratch(pen_down, str(job["strokes"].size()) + str(int(job["done"] / 40.0)))
	queue_redraw()

## Where the pen is in a job: on a stroke, or lifted between two.
func locate(job: Dictionary) -> void:
	var along: float = job["done"]
	var strokes: Array = job["strokes"]
	for k in strokes.size():
		var lift: float = job["lifts"][k]
		if along < lift:
			var from: Vector2 = strokes[k - 1][strokes[k - 1].size() - 1] if k > 0 else strokes[0][0]
			pen_tip = from.lerp(strokes[k][0], along / lift if lift > 0.0 else 1.0)
			return
		along -= lift
		if along < job["lens"][k]:
			pen_tip = Hershey.point_along(strokes[k], job["cums"][k], along)
			pen_down = true
			return
		along -= job["lens"][k]
	var last: PackedVector2Array = strokes[strokes.size() - 1]
	pen_tip = last[last.size() - 1]

func _draw() -> void:
	for job in jobs:
		var along: float = job["done"]
		var strokes: Array = job["strokes"]
		for k in strokes.size():
			along -= job["lifts"][k]
			if along <= 0.0: break
			Hershey.draw_partial(self, strokes[k], job["cums"][k], along, job["color"], job["width"])
			along -= job["lens"][k]
	if pen_visible:
		Hershey.draw_pen(self, pen_tip - (Vector2.ZERO if pen_down else Vector2(0, 6)),
			Color(0.55, 0.06, 0.06), Color(0.85, 0.75, 0.6), 0.8)

## Draws `strokes` (pixel polylines) and returns once they're done.
func play(strokes: Array, color:= RED, width:= 3.0) -> void:
	strokes = strokes.filter(func (s): return !s.is_empty())
	if strokes.is_empty(): return
	var job = {"strokes": strokes, "cums": [], "lens": [], "lifts": [], "color": color, "width": width,
		"done": 0.0, "total": 0.0, "finished": false}
	var last_end = null
	for s in strokes:
		var cum:= Hershey.lengths(s)
		var lift = 0.0 if last_end == null else last_end.distance_to(s[0]) * LIFT_COST
		job["cums"].append(cum)
		job["lens"].append(maxf(cum[cum.size() - 1], 1.0))
		job["lifts"].append(lift)
		job["total"] += lift + maxf(cum[cum.size() - 1], 1.0)
		last_end = s[s.size() - 1]
	jobs.append(job)
	set_process(true)
	while !job["finished"] && is_inside_tree():
		await get_tree().process_frame

## Wipes every mark.
func clear() -> void:
	jobs.clear()
	queue_redraw()

# ==============================================================================
# SHAPES — each a little different every time.
# ==============================================================================
static func wobble(points: PackedVector2Array, amount: float) -> PackedVector2Array:
	var out:= PackedVector2Array()
	for p in points: out.append(p + Vector2(randf_range(-amount, amount), randf_range(-amount, amount)))
	return Hershey.smooth(out)

static func placed(points: Array, at: Vector2, size: float, turn:= 0.0) -> PackedVector2Array:
	var xf:= Transform2D(turn, Vector2.ONE * size, 0.0, at)
	var out:= PackedVector2Array()
	for p in points: out.append(xf * Vector2(p[0], p[1]))
	return out

## A tick whose bottom sits near `at`. Three shapes: plain, hooked, long-tailed.
func tick(at: Vector2, size:= 28.0, color:= RED) -> void:
	var shapes = [
		[[-0.5, -0.15], [-0.2, 0.25], [0.0, 0.45], [0.35, -0.15], [0.75, -0.75]],
		[[-0.6, -0.3], [-0.45, -0.25], [-0.15, 0.2], [0.0, 0.45], [0.25, 0.0], [0.55, -0.5], [0.95, -0.9]],
		[[-0.45, 0.0], [-0.15, 0.3], [-0.05, 0.42], [0.2, 0.05], [0.5, -0.45], [0.7, -0.65], [1.1, -0.85]],
	]
	var size_now = size * randf_range(0.85, 1.15)
	var points = placed(shapes.pick_random(), at, size_now, randf_range(-0.15, 0.12))
	await play([wobble(points, size_now * 0.025)], color, 3.2)

## A cross centred on `at`, always an X (anything slash-like could pass for a tick): two
## strokes, one with a longer leg, or both legs in one looped stroke.
func cross(at: Vector2, size:= 26.0, color:= RED) -> void:
	var s = size * randf_range(0.85, 1.15)
	var turn = randf_range(-0.2, 0.2)
	var shapes = [
		[[[-0.5, -0.5], [0.0, 0.0], [0.5, 0.5]], [[0.5, -0.55], [0.0, 0.0], [-0.5, 0.5]]],
		[[[-0.45, -0.55], [0.0, 0.0], [0.6, 0.6]], [[0.45, -0.5], [0.0, 0.05], [-0.45, 0.45]]],
		[[[-0.5, -0.5], [0.0, 0.0], [0.45, 0.5], [0.6, 0.35], [0.5, -0.5], [0.0, 0.0], [-0.5, 0.5]]],
	]
	var strokes = shapes.pick_random().map(func (points): return wobble(placed(points, at, s, turn), s * 0.03))
	await play(strokes, color, 3.2)

## A line through something written, from `from` to `to`, slightly crooked.
func strike(from: Vector2, to: Vector2, color:= RED) -> void:
	var points:= PackedVector2Array()
	var steps = maxi(int(from.distance_to(to) / 30.0), 2)
	var bow = randf_range(-3.0, 3.0)
	for k in steps + 1:
		var t = float(k) / steps
		points.append(from.lerp(to, t) + Vector2(0, sin(t * PI) * bow + randf_range(-0.8, 0.8)))
	await play([points], color, 2.6)

## A loop around `rect` (for the grade).
func circle(rect: Rect2, color:= RED) -> void:
	var points:= PackedVector2Array()
	var start = randf_range(-2.4, -1.6)
	var radius = rect.size / 2.0 + Vector2(10, 8)
	for k in 26:
		var a = start + TAU * 1.08 * k / 25.0
		points.append(rect.get_center() + Vector2(cos(a), sin(a)) * radius * randf_range(0.97, 1.03))
	await play([Hershey.smooth(points)], color, 2.6)

## Handwritten text with its baseline starting at `at`.
func write(text: String, at: Vector2, px:= 1.4, color:= RED) -> void:
	await play(Hershey.text_strokes(text, at, px, randi()), color, maxf(1.6, px * 1.6))

## Points as the teacher writes them: "+1,33", "-0,5" or "0".
static func points_text(points: float) -> String:
	if is_zero_approx(points): return "0"
	return ("+" if points > 0 else "-") + ("%.2f" % absf(points)).rstrip("0").rstrip(".").replace(".", ",")

## Width `text` takes when written at `px`.
static func text_width(text: String, px:= 1.4) -> float:
	return Hershey.text_width(text, px)
