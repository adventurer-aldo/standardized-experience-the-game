extends Control

## "AMBUSH" written in black ink with a brush, stroke by stroke, over a rough white swipe, like
## ink calligraphy. Each stroke is a bundle of bristles: pressed thick where it starts, tapering
## and running dry (ragged gaps, uneven bristle ends) where it lifts.
##   await $BrushTitle.write()

@export var ink:= Color(0.02, 0.02, 0.02)
@export var paper:= Color(1, 1, 1, 0.92)
## Seconds to write every letter (the swipe comes first, quicker).
@export var write_time:= 1.15
@export var swipe_time:= 0.18
## Lean of the letters (share of their height).
@export var slant:= 0.2
## Stroke width, as a share of the letter height.
@export var stroke_width:= 0.21
@export var bristles:= 16
## How much the tails of strokes break up (0 = solid ink).
@export_range(0.0, 1.0) var dryness:= 0.8
## Letter width and spacing, as shares of the letter height.
const LETTER_WIDTH = 0.72
const LETTER_GAP = 0.2
const PAUSE = 0.35 ## between strokes, in stroke-length units (letter heights)

## Each letter: strokes in writing order, points in a 1×1 box (y down).
const LETTERS = [
	[ # A
		[Vector2(0.48, 0.0), Vector2(0.02, 1.0)],
		[Vector2(0.48, 0.0), Vector2(0.98, 1.0)],
		[Vector2(0.2, 0.64), Vector2(0.82, 0.6)],
	],
	[ # M
		[Vector2(0.04, 1.0), Vector2(0.08, 0.0)],
		[Vector2(0.08, 0.0), Vector2(0.5, 0.72)],
		[Vector2(0.5, 0.72), Vector2(0.92, 0.0)],
		[Vector2(0.92, 0.0), Vector2(0.97, 1.0)],
	],
	[ # B
		[Vector2(0.1, 0.0), Vector2(0.08, 1.0)],
		[Vector2(0.1, 0.02), Vector2(0.55, 0.0), Vector2(0.8, 0.12), Vector2(0.76, 0.34), Vector2(0.5, 0.47), Vector2(0.12, 0.48)],
		[Vector2(0.14, 0.48), Vector2(0.66, 0.5), Vector2(0.92, 0.68), Vector2(0.86, 0.9), Vector2(0.58, 1.0), Vector2(0.06, 0.98)],
	],
	[ # U
		[Vector2(0.06, 0.0), Vector2(0.07, 0.62), Vector2(0.18, 0.9), Vector2(0.46, 1.0), Vector2(0.76, 0.92), Vector2(0.9, 0.62), Vector2(0.93, 0.0)],
	],
	[ # S
		[Vector2(0.9, 0.14), Vector2(0.7, 0.02), Vector2(0.38, 0.0), Vector2(0.12, 0.14), Vector2(0.14, 0.36), Vector2(0.48, 0.5), Vector2(0.84, 0.62), Vector2(0.9, 0.84), Vector2(0.66, 1.0), Vector2(0.3, 1.0), Vector2(0.04, 0.86)],
	],
	[ # H
		[Vector2(0.1, 0.0), Vector2(0.07, 1.0)],
		[Vector2(0.92, 0.0), Vector2(0.95, 1.0)],
		[Vector2(0.06, 0.52), Vector2(0.96, 0.48)],
	],
]

## 0..1: how much of the swipe and of the writing shows.
var swipe:= 0.0:
	set(value):
		swipe = value
		queue_redraw()
var progress:= 0.0:
	set(value):
		progress = value
		queue_redraw()
var seed_value:= 0
## Built for the current size: [{points, length, width}] for the letters, and the swipe.
var strokes: Array = []
var swipe_stroke: Dictionary = {}
var total_length:= 0.0
var built_for:= Vector2.ZERO

func _ready() -> void:
	resized.connect(func (): built_for = Vector2.ZERO)

## Swipes the white, then writes every stroke; returns when the last one lifts.
func write() -> void:
	seed_value = randi()
	built_for = Vector2.ZERO
	swipe = 0.0
	progress = 0.0
	var tween = create_tween()
	tween.tween_property(self, "swipe", 1.0, swipe_time).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "progress", 1.0, write_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished

func clear() -> void:
	swipe = 0.0
	progress = 0.0

# ==============================================================================
# SHAPES
# ==============================================================================
func build() -> void:
	built_for = size
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	var count = LETTERS.size()
	var height = minf(size.y * 0.42, size.x * (0.72 if size.x > size.y else 0.92) / (count * (LETTER_WIDTH + LETTER_GAP) - LETTER_GAP + slant))
	var word = Vector2((count * (LETTER_WIDTH + LETTER_GAP) - LETTER_GAP + slant) * height, height)
	var origin = (size - word) / 2.0
	strokes = []
	total_length = 0.0
	for i in count:
		var left = origin.x + i * (LETTER_WIDTH + LETTER_GAP) * height
		# Each letter sits a little off the line, like a hand going fast.
		var bob = rng.randf_range(-0.05, 0.05) * height
		for points in LETTERS[i]:
			var placed: Array = []
			for p: Vector2 in points:
				var jitter = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.025 * height
				placed.push_back(Vector2(left + (p.x * LETTER_WIDTH + (1.0 - p.y) * slant) * height,
					origin.y + p.y * height + bob) + jitter)
			var stroke = make_stroke(placed, height * stroke_width * rng.randf_range(0.85, 1.15))
			stroke.start = total_length
			total_length += stroke.length / height + PAUSE
			stroke.end = total_length - PAUSE
			strokes.push_back(stroke)
	# The white swipe: one fat stroke across, under the letters.
	var y = origin.y + height * 0.5
	var reach = word.x * 0.62
	var middle = size.x / 2.0
	swipe_stroke = make_stroke([Vector2(middle - reach, y + height * 0.12), Vector2(middle, y - height * 0.02),
		Vector2(middle + reach, y - height * 0.1)], height * 1.2)

func make_stroke(points: Array, width: float) -> Dictionary:
	var samples = smooth(points)
	var length = 0.0
	var along: Array = [0.0]
	for k in range(1, samples.size()):
		length += samples[k].distance_to(samples[k - 1])
		along.push_back(length)
	return {points = samples, along = along, length = maxf(length, 0.001), width = width}

## Catmull-Rom through the points (straight strokes just get evenly cut).
func smooth(points: Array) -> Array:
	var res: Array = []
	var steps = 48 if points.size() == 2 else 18
	for k in points.size() - 1:
		var p0: Vector2 = points[maxi(k - 1, 0)]
		var p1: Vector2 = points[k]
		var p2: Vector2 = points[k + 1]
		var p3: Vector2 = points[mini(k + 2, points.size() - 1)]
		for s in steps:
			var t = float(s) / steps
			res.push_back(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
				+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	res.push_back(points[-1])
	return res

# ==============================================================================
# DRAWING — every bristle of every stroke goes into one triangle list per color.
# ==============================================================================
func _draw() -> void:
	if swipe <= 0.0 && progress <= 0.0: return
	if built_for != size: build()
	if swipe > 0.0:
		var white = InkMesh.new()
		add_stroke(white, swipe_stroke, swipe, 23, 0.35)
		white.flush(get_canvas_item(), paper)
	if progress > 0.0:
		var black = InkMesh.new()
		var written = progress * total_length
		for i in strokes.size():
			var stroke = strokes[i]
			if written <= stroke.start: break
			var shown = clampf((written - stroke.start) / (stroke.end - stroke.start), 0.0, 1.0)
			add_stroke(black, stroke, shown, i, dryness)
		black.flush(get_canvas_item(), ink)

## Thick where the brush presses down, tapering as it lifts.
func width_at(base: float, t: float) -> float:
	return base * (0.85 + 0.3 * (1.0 - smoothstep(0.0, 0.12, t))) * (1.0 - 0.7 * smoothstep(0.55, 1.0, t))

func add_stroke(mesh: InkMesh, stroke: Dictionary, shown: float, id: int, dry: float) -> void:
	var points: Array = stroke.points
	var along: Array = stroke.along
	var count = bristles
	for b in count:
		var spot = lerpf(-0.5, 0.5, float(b) / (count - 1))
		# Outer bristles lift first: a ragged, pointed end.
		var lift = 1.0 - absf(spot) * 0.35 - noise(id, b, 1) * 0.12
		var reach = minf(shown, lift)
		var drawing = false
		var last_left:= Vector2.ZERO
		var last_right:= Vector2.ZERO
		for k in points.size():
			var t = along[k] / stroke.length
			if t > reach: break
			# Dry streaks: each bristle skips in runs of its own length, more toward the lift.
			var run = 2 + int(noise(id, b, 5) * 4.0)
			var gap = t > 0.4 && noise(id, b, (k + b * 5) / run + 7) < (t - 0.4) * 1.5 * dry
			var tangent = (points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]).normalized()
			var normal = Vector2(-tangent.y, tangent.x)
			# Downstrokes press harder than crossings.
			var w = width_at(stroke.width, t) * (0.62 + 0.38 * absf(tangent.y))
			var center = points[k] + normal * (spot * w * 0.95 + (noise(id, b, 3) - 0.5) * w * 0.05)
			var half = w / count * (0.85 - 0.4 * smoothstep(0.5, 1.0, t) * dry)
			var left = center + normal * half
			var right = center - normal * half
			if drawing && !gap: mesh.quad(last_left, last_right, right, left)
			drawing = !gap
			last_left = left
			last_right = right

func noise(a: int, b: int, c: int) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233 + c * 37.719 + seed_value % 1000) * 43758.5453, 1.0)

class InkMesh:
	var points:= PackedVector2Array()
	var indices:= PackedInt32Array()

	func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
		var i = points.size()
		points.append_array([a, b, c, d])
		indices.append_array([i, i + 1, i + 2, i, i + 2, i + 3])

	func flush(item: RID, color: Color) -> void:
		if indices.is_empty(): return
		var colors = PackedColorArray()
		colors.resize(points.size())
		colors.fill(color)
		RenderingServer.canvas_item_add_triangle_array(item, indices, points, colors)
