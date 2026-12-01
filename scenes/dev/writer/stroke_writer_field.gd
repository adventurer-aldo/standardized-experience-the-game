extends Control
## Prototype "real handwriting" text field (option B).
## A hidden LineEdit still does the typing (caret movement, paste, the actual
## text), but nothing of it is drawn. Instead every letter is laid out from
## single-stroke Hershey cursive data, and the strokes are inked along their
## length by a pen that travels from one stroke to the next, lifted in between.

signal submitted(text: String)

const FONT_PATH = "res://scenes/dev/writer/hershey_cursive.json"
## Hershey units: x-height top at 0, baseline at 9, caps at -12, descenders to 21.
const BASELINE_UNITS = 9.0
const X_HEIGHT_UNITS = 9.0
## Each Hershey segment is split into this many Catmull-Rom pieces.
const SMOOTHING = 4
const MARGIN = 16.0

## Accent marks in Hershey units, centered on (0, 0) = just above the letter.
const MARKS = {
	"acute": [[[-1.0, 0.0], [2.0, -3.0]]],
	"grave": [[[1.0, 0.0], [-2.0, -3.0]]],
	"circumflex": [[[-2.5, 0.0], [0.0, -2.5], [2.5, 0.0]]],
	"tilde": [[[-3.5, -0.5], [-2.0, -2.0], [-0.5, -1.5], [0.5, -0.5], [2.0, -0.5], [3.5, -2.0]]],
	"diaeresis": [[[-2.0, -1.0]], [[2.0, -1.0]]],
}
const DECOMPOSE = {
	"á": ["a", "acute"], "é": ["e", "acute"], "í": ["i", "acute"], "ó": ["o", "acute"], "ú": ["u", "acute"],
	"à": ["a", "grave"], "è": ["e", "grave"], "ì": ["i", "grave"], "ò": ["o", "grave"], "ù": ["u", "grave"],
	"â": ["a", "circumflex"], "ê": ["e", "circumflex"], "î": ["i", "circumflex"], "ô": ["o", "circumflex"], "û": ["u", "circumflex"],
	"ä": ["a", "diaeresis"], "ë": ["e", "diaeresis"], "ï": ["i", "diaeresis"], "ö": ["o", "diaeresis"], "ü": ["u", "diaeresis"],
	"ñ": ["n", "tilde"], "ã": ["a", "tilde"], "õ": ["o", "tilde"],
	"Á": ["A", "acute"], "É": ["E", "acute"], "Í": ["I", "acute"], "Ó": ["O", "acute"], "Ú": ["U", "acute"],
	"Ñ": ["N", "tilde"], "Ü": ["U", "diaeresis"],
	"¿": ["?", "flip"], "¡": ["!", "flip"],
}

@export var units_px:= 2.1
@export var ink_color:= Color(0.1, 0.16, 0.45)
@export var rule_color:= Color(0.55, 0.7, 0.9, 0.7)
@export var line_width:= 2.6
## Slowest the pen moves along a stroke, in px/s.
@export var min_speed:= 450.0
## How hard the pen chases a backlog (per second).
@export var catch_up:= 9.0
## Lifted travel between strokes costs this fraction of its distance in time.
@export var lift_cost:= 0.35
## Per-letter tilt / size / baseline wobble, so repeats don't look stamped.
@export var jitter:= 1.0
@export var scratch_sound:= true

## char -> {l, r, s: Array[PackedVector2Array]} in Hershey units, smoothed.
static var glyphs:= {}

## Laid-out strokes: {p: PackedVector2Array px, cum: PackedFloat32Array,
## from: timeline position where ink starts, len, lift_from: Vector2 or null}.
var strokes: Array = []
## x of every caret column.
var advances:= PackedFloat32Array()
var total:= 0.0
var drawn:= 0.0
var previous:= ""
var pen_pos:= Vector2.ZERO
var pen_down:= false
var moving:= 0.0
var time:= 0.0
var playback: AudioStreamGeneratorPlayback
var fast_noise:= 0.0
var slow_noise:= 0.0

func _ready() -> void:
	if glyphs.is_empty():
		load_glyphs()
	$Input.text_changed.connect(_on_text_changed)
	$Input.text_submitted.connect(func(text): submitted.emit(text))
	$Ink.draw.connect(_draw_ink)
	$Pen.draw.connect(_draw_pen)
	resized.connect(func(): build(previous))
	gui_input.connect(_on_gui_input)
	build("")
	pen_pos = Vector2(MARGIN, baseline())
	var stream:= AudioStreamGenerator.new()
	stream.mix_rate = 22050
	stream.buffer_length = 0.1
	$Scratch.stream = stream
	$Scratch.play()
	playback = $Scratch.get_stream_playback()

static func load_glyphs() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FONT_PATH))
	for ch in data:
		var strokes_in: Array = []
		for raw in data[ch]["s"]:
			var points:= PackedVector2Array()
			for p in raw:
				points.append(Vector2(p[0], p[1]))
			strokes_in.append(smooth(points))
		# Hershey dots i/j first; people dot them after the body.
		if ch == "i" or ch == "j":
			strokes_in.push_back(strokes_in.pop_front())
		glyphs[ch] = {"l": float(data[ch]["l"]), "r": float(data[ch]["r"]), "s": strokes_in}

## Catmull-Rom through the Hershey points, which are otherwise visibly faceted.
static func smooth(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 3:
		return points
	var out:= PackedVector2Array([points[0]])
	var last:= points.size() - 1
	for i in last:
		var p0:= points[maxi(i - 1, 0)]
		var p1:= points[i]
		var p2:= points[i + 1]
		var p3:= points[mini(i + 2, last)]
		for k in range(1, SMOOTHING + 1):
			var t:= float(k) / SMOOTHING
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t
					+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
					+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	return out

func focus() -> void:
	$Input.grab_focus()

func get_text() -> String:
	return $Input.text

func clear() -> void:
	$Input.text = ""
	previous = ""
	build("")
	drawn = 0.0

func baseline() -> float:
	return size.y * 0.62

## Width the text would take, to refuse letters past the end of the line.
func text_width(text: String) -> float:
	var width:= 0.0
	for ch in text:
		var g: Dictionary = glyph_for(ch)
		width += (g.r - g.l) * units_px
	return width

func glyph_for(ch: String) -> Dictionary:
	var base: String = DECOMPOSE[ch][0] if DECOMPOSE.has(ch) else ch
	return glyphs.get(base, glyphs["?"])

## Lays out every stroke of the text and gives each its slot on the timeline.
func build(text: String) -> void:
	strokes.clear()
	advances = PackedFloat32Array([MARGIN])
	var x:= MARGIN
	var timeline:= 0.0
	var last_end = null
	for i in text.length():
		var ch:= text[i]
		var mark: String = DECOMPOSE[ch][1] if DECOMPOSE.has(ch) else ""
		var g: Dictionary = glyph_for(ch)
		var rng:= RandomNumberGenerator.new()
		rng.seed = hash(str(i) + ch)
		var tilt:= rng.randf_range(-0.03, 0.03) * jitter
		var grow:= 1.0 + rng.randf_range(-0.04, 0.04) * jitter
		var origin:= Vector2(x - g.l * units_px,
				baseline() - BASELINE_UNITS * units_px + rng.randf_range(-1.0, 1.0) * jitter)
		var to_px:= Transform2D(tilt, Vector2.ONE * units_px * grow, 0.0, origin)
		if mark == "flip":
			# ¿ ¡: the glyph turned around its middle, hanging below the line.
			to_px = to_px * Transform2D(PI, Vector2(0, 3.0))
		var glyph_strokes: Array = g.s
		if mark != "" and mark != "flip" and (ch == "í" or ch == "ì" or ch == "î" or ch == "ï"):
			glyph_strokes = glyph_strokes.slice(0, glyph_strokes.size() - 1) # Drop the dot.
		var all_strokes: Array = []
		for s in glyph_strokes:
			all_strokes.append(to_px * s)
		if MARKS.has(mark):
			var top:= 0.0 if ch == ch.to_lower() else -12.0
			var center:= Vector2((g.l + g.r) / 2.0 + 1.5, top - 3.0)
			for m in MARKS[mark]:
				var points:= PackedVector2Array()
				for p in m:
					points.append(Vector2(p[0], p[1]) + center)
				all_strokes.append(to_px * points)
		for points in all_strokes:
			var lift:= 0.0
			if last_end != null and last_end.distance_to(points[0]) > 1.5:
				lift = last_end.distance_to(points[0]) * lift_cost
			timeline += lift
			var cum:= PackedFloat32Array([0.0])
			for k in range(1, points.size()):
				cum.append(cum[k - 1] + points[k - 1].distance_to(points[k]))
			var length:= maxf(cum[cum.size() - 1], 1.0)
			strokes.append({"p": points, "cum": cum, "from": timeline, "len": length,
					"lift": lift, "lift_from": last_end})
			timeline += length
			last_end = points[points.size() - 1]
		x += (g.r - g.l) * units_px
		advances.append(x)
	total = timeline

func _on_text_changed(text: String) -> void:
	if text_width(text) > size.x - MARGIN * 2:
		var caret: int = $Input.caret_column - (text.length() - previous.length())
		$Input.text = previous
		$Input.caret_column = clampi(caret, 0, previous.length())
		return
	var appended:= text.begins_with(previous)
	var erased:= previous.begins_with(text)
	build(text)
	if appended:
		pass # The pen writes the new letters.
	elif erased:
		drawn = minf(drawn, total)
	else:
		drawn = total # Edited mid-line: shown at once.
	previous = text

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		focus()
		var best:= 0
		for i in advances.size():
			if absf(advances[i] - event.position.x) < absf(advances[best] - event.position.x):
				best = i
		$Input.caret_column = best

func _process(delta: float) -> void:
	time += delta
	var gap:= total - drawn
	if gap > 0.5:
		drawn = minf(total, drawn + maxf(min_speed, gap * catch_up) * delta)
		moving = move_toward(moving, 1.0, delta * 10.0)
	else:
		drawn = total
		moving = move_toward(moving, 0.0, delta * 4.0)
	update_pen()
	$Ink.queue_redraw()
	$Pen.queue_redraw()
	queue_redraw()
	_scratch()

## Where the pen is on the timeline: on a stroke, or lifted travelling to one.
func update_pen() -> void:
	pen_down = false
	if strokes.is_empty():
		pen_pos = pen_pos.lerp(Vector2(MARGIN, baseline()), 0.2)
		return
	for s in strokes:
		var lift_start: float = s.from - s.lift
		if drawn < lift_start:
			break
		if drawn < s.from:
			pen_pos = s.lift_from.lerp(s.p[0], (drawn - lift_start) / s.lift)
			return
		if drawn < s.from + s.len:
			pen_pos = point_at(s, drawn - s.from)
			pen_down = true
			return
		pen_pos = s.p[s.p.size() - 1]

func point_at(s: Dictionary, along: float) -> Vector2:
	var cum: PackedFloat32Array = s.cum
	var k:= cum.bsearch(along) - 1
	k = clampi(k, 0, cum.size() - 2)
	var span:= cum[k + 1] - cum[k]
	var t:= (along - cum[k]) / span if span > 0.0 else 1.0
	return s.p[k].lerp(s.p[k + 1], t)

func _draw() -> void:
	var y:= baseline() + 4.0
	draw_line(Vector2(0, y), Vector2(size.x, y), rule_color, 1.5)
	# Our own caret, since the LineEdit's is hidden.
	if $Input.has_focus() and fmod(time, 1.0) < 0.6:
		var x: float = advances[clampi($Input.caret_column, 0, advances.size() - 1)]
		draw_line(Vector2(x, baseline() - 20 * units_px), Vector2(x, baseline() + 2),
				Color(ink_color, 0.35), 1.5)

func _draw_ink() -> void:
	var ink: Control = $Ink
	for s in strokes:
		if drawn <= s.from:
			break
		var points: PackedVector2Array = s.p
		var along: float = drawn - s.from
		if along < s.len:
			var cum: PackedFloat32Array = s.cum
			var k:= clampi(cum.bsearch(along) - 1, 0, cum.size() - 2)
			points = points.slice(0, k + 1)
			points.append(point_at(s, along))
		if points.size() == 1 or s.len <= 1.0:
			ink.draw_circle(points[0], line_width * 0.6, ink_color)
		else:
			ink.draw_polyline(points, ink_color, line_width, true)

## Same fountain pen as option A; it rises off the paper between strokes.
func _draw_pen() -> void:
	var lift:= 0.0 if pen_down else 6.0 + 6.0 * (1.0 - moving)
	var tip:= pen_pos - Vector2(0, lift)
	var along:= Vector2(1.0, -1.6).normalized()
	var across:= along.orthogonal()
	var pen: Control = $Pen
	pen.draw_colored_polygon(PackedVector2Array([
		tip, tip + along * 20 + across * 5, tip + along * 20 - across * 5,
	]), Color(0.78, 0.62, 0.25))
	pen.draw_line(tip + along * 3, tip + along * 14, Color(0.2, 0.15, 0.05), 1.0)
	pen.draw_colored_polygon(PackedVector2Array([
		tip + along * 20 + across * 6, tip + along * 95 + across * 7,
		tip + along * 95 - across * 7, tip + along * 20 - across * 6,
	]), Color(0.12, 0.12, 0.16))
	pen.draw_line(tip + along * 30 + across * 7.5, tip + along * 65 + across * 7.5,
			Color(0.78, 0.62, 0.25), 2.0)
	pen.draw_circle(tip + along * 95, 7.0, Color(0.12, 0.12, 0.16))

## Scratch only while the nib is on the paper.
func _scratch() -> void:
	if playback == null:
		return
	var volume:= 0.2 * moving if scratch_sound and pen_down else 0.0
	for i in playback.get_frames_available():
		var noise:= randf_range(-1.0, 1.0)
		fast_noise += 0.6 * (noise - fast_noise)
		slow_noise += 0.08 * (noise - slow_noise)
		var sample:= (fast_noise - slow_noise) * volume
		playback.push_frame(Vector2(sample, sample))
