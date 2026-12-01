extends Control
class_name OrderBadges

## Little numbered balls at the left of a TextEdit, one per answer line (a line you start with
## Enter, however many rows it wraps to), centered on that line. Makes room for itself by
## widening the TextEdit's left margin, so it never covers text.

const RADIUS = 11.0
const GAP = 8.0
const COLOR = Color("0b57c3")

var text_edit: TextEdit

static func attach(to: TextEdit) -> OrderBadges:
	var badges = OrderBadges.new()
	badges.text_edit = to
	to.add_child(badges)
	return badges

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for style_name in ["normal", "focus", "read_only"]:
		var style: StyleBox = text_edit.get_theme_stylebox(style_name).duplicate()
		style.content_margin_left = style.get_margin(SIDE_LEFT) + RADIUS * 2 + GAP
		text_edit.add_theme_stylebox_override(style_name, style)
	text_edit.text_changed.connect(queue_redraw)
	text_edit.text_set.connect(queue_redraw)
	text_edit.resized.connect(queue_redraw)
	text_edit.visibility_changed.connect(queue_redraw)

func _draw() -> void:
	var style = text_edit.get_theme_stylebox("normal")
	var line_height = text_edit.get_line_height()
	var font = get_theme_default_font()
	var font_size = 14
	var y = style.get_margin(SIDE_TOP) - text_edit.get_v_scroll() * line_height
	var x = style.get_margin(SIDE_LEFT) - RADIUS - GAP / 2.0
	var hand = Handwriting.of(text_edit)
	for line in text_edit.get_line_count():
		var rows = text_edit.get_line_wrap_count(line) + 1
		var center = Vector2(x, y + rows * line_height / 2.0)
		if hand != null: center.y = hand.line_center_y(line)
		draw_circle(center, RADIUS, COLOR)
		var number = str(line + 1)
		var text_size = font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(font, center + Vector2(-text_size.x / 2.0, font.get_ascent(font_size) - text_size.y / 2.0),
			number, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
		y += rows * line_height
