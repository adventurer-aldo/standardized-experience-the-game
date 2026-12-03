class_name JourneyProgress
extends Control

## The journey's progress: one segment per stage it goes through. Stages already behind are
## full, the current one fills with its own progress (time used when Timed, evaluations done when
## Automatic: see Journey.get_stage_progress), and a small glowing bead rides the end of the fill,
## shedding a spark now and then.

var track_color:= Color(0.5, 0.5, 0.55, 0.18)
var fill_color:= UI.PRIMARY
var gap:= 6.0
## Stages shown, in order (Journey.Stage values).
var stages: Array = []
var current:= -1
var progress:= 0.0
var finished:= false
var shown_progress:= 0.0
var time:= 0.0
## {"at": Vector2, "velocity": Vector2, "age": float, "life": float}
var sparks: Array = []
var spark_timer:= 0.0

func _init() -> void:
	custom_minimum_size.y = 26.0 if UI.IOS else 16.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Shows `journey` (null: an empty track).
func show_journey(journey: Journey) -> void:
	stages = []
	finished = journey != null && journey.is_finished()
	if journey == null:
		current = -1
		progress = 0.0
	else:
		for stage in range(Journey.Stage.TEST_1, Journey.Stage.FINISHED):
			if journey.mode == Journey.Mode.AUTOMATIC && stage == Journey.Stage.REPOSITION: continue
			stages.append(stage)
		current = journey.stage
		progress = journey.get_stage_progress()
	set_process(true)
	queue_redraw()

func bar_height() -> float:
	return 10.0 if UI.IOS else 8.0

func segment_rects() -> Array:
	var rects: Array = []
	if stages.is_empty():
		rects.append(Rect2(0, (size.y - bar_height()) / 2.0, size.x, bar_height()))
		return rects
	var width = (size.x - gap * (stages.size() - 1)) / stages.size()
	for i in stages.size():
		rects.append(Rect2(i * (width + gap), (size.y - bar_height()) / 2.0, width, bar_height()))
	return rects

## 0..1 of segment i that is filled.
func segment_fill(i: int) -> float:
	if finished: return 1.0
	if stages.is_empty() || current < 0: return 0.0
	if stages[i] < current: return 1.0
	if stages[i] == current: return shown_progress
	return 0.0

func _process(delta: float) -> void:
	time += delta
	shown_progress = lerpf(shown_progress, progress, 1.0 - exp(-6.0 * delta))
	var tip = tip_position()
	if tip != null:
		spark_timer -= delta
		if spark_timer <= 0.0:
			spark_timer = randf_range(0.35, 0.9)
			sparks.append({"at": tip, "velocity": Vector2(randf_range(-28, -8), randf_range(-22, 22)),
				"age": 0.0, "life": randf_range(0.5, 0.9)})
	for spark in sparks:
		spark["age"] += delta
		spark["at"] += spark["velocity"] * delta
	sparks = sparks.filter(func (spark): return spark["age"] < spark["life"])
	queue_redraw()

## Where the bead sits (the end of the fill), or null when there's nothing moving.
func tip_position():
	if finished || current < 0 || stages.is_empty(): return null
	var index = stages.find(current)
	if index < 0: return null
	var rect: Rect2 = segment_rects()[index]
	return Vector2(rect.position.x + rect.size.x * clampf(shown_progress, 0.0, 1.0), rect.get_center().y)

func _draw() -> void:
	var rects = segment_rects()
	var radius = bar_height() / 2.0
	for i in rects.size():
		var rect: Rect2 = rects[i]
		draw_pill(rect, track_color, radius)
		var fill = segment_fill(i)
		if fill > 0.0:
			draw_pill(Rect2(rect.position, Vector2(maxf(rect.size.x * fill, bar_height()), rect.size.y)), fill_color, radius)
	for spark in sparks:
		var t = spark["age"] / spark["life"]
		draw_circle(spark["at"], lerpf(2.2, 0.4, t), Color(fill_color.lightened(0.5), 0.8 * (1.0 - t)))
	var tip = tip_position()
	if tip != null:
		var pulse = 0.5 + 0.5 * sin(time * 3.2)
		for k in 4:
			var r = radius * (1.4 + k * 0.7 + pulse * 0.4)
			draw_circle(tip, r, Color(fill_color.lightened(0.35), 0.16 - k * 0.035))
		draw_circle(tip, radius * 0.95, Color.WHITE)
		draw_circle(tip, radius * 0.55, fill_color.lightened(0.2))

func draw_pill(rect: Rect2, color: Color, radius: float) -> void:
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(radius))
	style.anti_aliasing = true
	draw_style_box(style, rect)
