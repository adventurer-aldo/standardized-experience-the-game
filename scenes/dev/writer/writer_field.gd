extends Control
## Prototype "handwriting" text field.
## A real LineEdit does all the typing (caret, selection, IME, the actual text),
## but its own glyphs are invisible. The same text is drawn again in a script
## font through a clip whose right edge chases the end of the text, so new
## letters get inked left to right. A pen rides that edge, and a bit of filtered
## noise plays as pencil scratch while it moves.

signal submitted(text: String)

@export var font: Font = preload("res://fonts/Allison-Regular.ttf")
@export var font_size:= 72
@export var ink_color:= Color(0.1, 0.16, 0.45)
@export var rule_color:= Color(0.55, 0.7, 0.9, 0.7)
## Slowest the pen moves, in px/s, so slow typing still shows a stroke.
@export var min_speed:= 300.0
## How hard the pen chases a backlog (per second): fast typing never lags behind.
@export var catch_up:= 14.0
@export var scratch_sound:= true
## Shows the LineEdit's own text (in grey) to check it lines up with the ink.
@export var show_raw:= false: set = set_show_raw

## Script glyphs overhang their advance box; the ink clip gets this much slack.
const BLEED = 32.0
## Room left and right of the text inside the field.
const MARGIN = 12.0

## Pixels of the text inked so far, and how far it should go.
var revealed:= 0.0
var target:= 0.0
var previous:= ""
## 0..1, eased: drives the pen's bobbing and the scratch volume.
var moving:= 0.0
var time:= 0.0
var playback: AudioStreamGeneratorPlayback
var fast_noise:= 0.0
var slow_noise:= 0.0

func _ready() -> void:
	var box:= StyleBoxEmpty.new()
	box.content_margin_left = MARGIN
	box.content_margin_right = MARGIN
	for style in ["normal", "focus", "read_only"]:
		$Input.add_theme_stylebox_override(style, box)
	$Input.add_theme_font_override("font", font)
	$Input.add_theme_font_size_override("font_size", font_size)
	$Input.add_theme_color_override("caret_color", ink_color)
	$Input.add_theme_constant_override("caret_width", 2)
	set_show_raw(show_raw)
	$Input.text_changed.connect(_on_text_changed)
	$Input.text_submitted.connect(func(text): submitted.emit(text))
	$Ink.draw.connect(_draw_ink)
	$Pen.draw.connect(_draw_pen)
	resized.connect(_layout)
	_layout()
	var stream:= AudioStreamGenerator.new()
	stream.mix_rate = 22050
	stream.buffer_length = 0.1
	$Scratch.stream = stream
	$Scratch.play()
	playback = $Scratch.get_stream_playback()

func set_show_raw(value: bool) -> void:
	show_raw = value
	if is_node_ready():
		$Input.add_theme_color_override("font_color",
				Color(0.5, 0.5, 0.5, 0.5) if value else Color.TRANSPARENT)

func focus() -> void:
	$Input.grab_focus()

func get_text() -> String:
	return $Input.text

func clear() -> void:
	$Input.text = ""
	previous = ""
	revealed = 0.0
	target = 0.0
	$Ink.queue_redraw()

func text_width(text: String) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

## Where LineEdit puts its baseline: text block centered in the field.
func baseline() -> float:
	var ascent:= font.get_ascent(font_size)
	var height:= ascent + font.get_descent(font_size)
	return (size.y - height) / 2.0 + ascent

func _layout() -> void:
	$Ink.position = Vector2(MARGIN - BLEED, 0)
	$Ink.size.y = size.y
	queue_redraw()

func _on_text_changed(text: String) -> void:
	var width:= text_width(text)
	# LineEdit would start scrolling sideways and the ink would drift off it:
	# for the prototype a full line just stops taking letters.
	if width > size.x - MARGIN * 2:
		var caret: int = $Input.caret_column - (text.length() - previous.length())
		$Input.text = previous
		$Input.caret_column = clampi(caret, 0, previous.length())
		return
	if text.begins_with(previous):
		pass # Written at the end: the pen inks it.
	elif previous.begins_with(text):
		revealed = minf(revealed, width) # Erased from the end.
	else:
		revealed = width # Edited mid-line: shown at once.
	target = width
	previous = text
	$Ink.queue_redraw()

func _process(delta: float) -> void:
	time += delta
	var gap:= target - revealed
	if gap > 0.5:
		revealed = minf(target, revealed + maxf(min_speed, gap * catch_up) * delta)
		moving = move_toward(moving, 1.0, delta * 10.0)
	else:
		revealed = target
		moving = move_toward(moving, 0.0, delta * 4.0)
	# Once the pen is done, let the last glyph's tail out past its box.
	var tail:= BLEED if revealed >= target else 0.0
	$Ink.size.x = BLEED + revealed + tail
	$Pen.queue_redraw()
	_scratch()

func _draw() -> void:
	var y:= baseline() + 6.0
	draw_line(Vector2(0, y), Vector2(size.x, y), rule_color, 1.5)

func _draw_ink() -> void:
	$Ink.draw_string(font, Vector2(BLEED, baseline()), previous,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink_color)

## A fountain pen leaning up-right, its nib on the ink's edge. While writing it
## bobs between the baseline and the x-height, as if forming the letters.
func _draw_pen() -> void:
	var x_height:= font_size * 0.28
	var bob:= (0.5 + 0.5 * sin(time * 30.0)) * x_height * moving
	var lift:= 10.0 * (1.0 - moving)
	var tip:= Vector2(MARGIN + revealed, baseline() - bob - lift)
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

## Pencil scratch: band-passed noise, louder the faster the pen goes.
func _scratch() -> void:
	if playback == null:
		return
	var volume:= 0.22 * moving * (0.6 + 0.4 * absf(sin(time * 30.0))) if scratch_sound else 0.0
	for i in playback.get_frames_available():
		var noise:= randf_range(-1.0, 1.0)
		fast_noise += 0.6 * (noise - fast_noise)
		slow_noise += 0.08 * (noise - slow_noise)
		var sample:= (fast_noise - slow_noise) * volume
		playback.push_frame(Vector2(sample, sample))
