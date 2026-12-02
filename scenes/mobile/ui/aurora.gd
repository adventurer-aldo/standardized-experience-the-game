extends Control

## The colorful backdrop of the phone screens: soft blobs of color drifting slowly over the
## grouped-background gray, like the iOS wallpapers. Purely decorative; ignores input.

@export var base_color:= Color("f2f2f7")
@export var colors: Array[Color] = [Color("5e5ce6"), Color("ff375f"), Color("64d2ff"), Color("ffd60a")]
@export_range(0.0, 1.0) var strength:= 0.32
## Seconds for one drift; each blob takes a little longer than the last.
@export var drift_time:= 9.0
@export var blob_scale:= 1.0

var blobs: Array[TextureRect] = []
var light_base: Color
var light_strength: float

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	light_base = base_color
	light_strength = strength
	var gradient = Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.45, Color(1, 1, 1, 0.55))
	var texture = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 256
	texture.height = 256
	for i in colors.size():
		var blob = TextureRect.new()
		blob.texture = texture
		blob.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		blob.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blob.modulate = Color(colors[i], strength)
		add_child(blob)
		blobs.push_back(blob)
	resized.connect(layout)
	layout.call_deferred()

## Dark look (see Appearance): a black sky, the colors a little deeper.
func apply_appearance(dark: bool) -> void:
	if !is_node_ready():
		ready.connect(func (): apply_appearance(dark), CONNECT_ONE_SHOT)
		return
	base_color = Color(0, 0, 0, light_base.a) if dark && light_base.v > 0.5 else light_base
	strength = light_strength * (0.75 if dark else 1.0)
	for i in blobs.size(): blobs[i].modulate = Color(colors[i], strength)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), base_color)

func layout() -> void:
	queue_redraw()
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	for i in blobs.size():
		var blob = blobs[i]
		var diameter = size.x * rng.randf_range(0.95, 1.35) * blob_scale
		blob.size = Vector2(diameter, diameter)
		blob.pivot_offset = blob.size / 2.0
		var home = Vector2(size.x * [0.1, 0.9, 0.2, 0.85][i % 4], size.y * [0.05, 0.3, 0.7, 0.95][i % 4]) - blob.size / 2.0
		blob.position = home
		drift(blob, home, drift_time + i * 1.7, rng)

## Back and forth between home and a nearby spot, breathing a little, forever.
func drift(blob: TextureRect, home: Vector2, period: float, rng: RandomNumberGenerator) -> void:
	var away = home + Vector2(rng.randf_range(-0.22, 0.22) * size.x, rng.randf_range(-0.12, 0.12) * size.y)
	var tween = blob.create_tween().set_loops()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(blob, "position", away, period)
	tween.parallel().tween_property(blob, "scale", Vector2.ONE * 1.15, period)
	tween.tween_property(blob, "position", home, period)
	tween.parallel().tween_property(blob, "scale", Vector2.ONE, period)
