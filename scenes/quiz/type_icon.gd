class_name TypeIcon
extends TextureRect

## A faint icon of a question's type right after its text, as if it were one more character
## of it: it sits at the end of the last line, or starts a line of its own when it doesn't fit
## there (the text then gets that line, as a character would). Nothing else moves.
## Off with the User setting "question_type_icons".
##   TypeIcon.attach($ID/Description, "choice")

const ICONS = {
	"open": "res://graphics/icons/pen-line.svg",
	"choice": "res://graphics/icons/check-to-slot.svg",
	"connect": "res://graphics/icons/arrow-right-arrow-left.svg",
	"table": "res://graphics/icons/table.svg",
	"label": "res://graphics/icons/image-polaroid.svg",
	"schema": "res://graphics/icons/diagram-project.svg",
}
const ALPHA = 0.3
## Icon height, relative to the text's line.
const SCALE = 0.7

var label: Label
## The text without the line this icon may have added.
var base_text:= ""

static func attach(to: Label, type: String) -> TypeIcon:
	if Main.data == null || !Main.data.question_type_icons || !ICONS.has(type): return null
	var icon = TypeIcon.new()
	icon.texture = load(ICONS[type])
	icon.label = to
	icon.base_text = to.text
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.modulate = Color(0, 0, 0, ALPHA)
	to.add_child(icon)
	to.resized.connect(icon.place)
	icon.place.call_deferred()
	return icon

func font_settings() -> Array:
	var settings: LabelSettings = label.label_settings
	if settings != null:
		var font: Font = settings.font if settings.font != null else label.get_theme_font("font")
		return [font, settings.font_size, settings.line_spacing]
	return [label.get_theme_font("font"), label.get_theme_font_size("font_size"), label.get_theme_constant("line_spacing")]

## Lays the text out as the Label does to find where its last line ends.
func place() -> void:
	if !is_instance_valid(label) || label.size.x <= 0.0: return
	var fs = font_settings()
	var font: Font = fs[0]
	var font_size: int = fs[1]
	var spacing: float = fs[2]
	var style = label.get_theme_stylebox("normal")
	var left = style.get_margin(SIDE_LEFT)
	var width = label.size.x - left - style.get_margin(SIDE_RIGHT)
	var para = TextParagraph.new()
	para.width = width
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE \
		| TextServer.BREAK_TRIM_START_EDGE_SPACES | TextServer.BREAK_TRIM_END_EDGE_SPACES
	para.add_string(base_text, font, font_size)
	var lines = para.get_line_count()
	if lines == 0: return
	var y = style.get_margin(SIDE_TOP)
	for i in lines - 1: y += para.get_line_size(i).y + spacing
	var line_height = para.get_line_size(lines - 1).y
	var side = line_height * SCALE
	var gap = font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var x = left + para.get_line_width(lines - 1) + gap
	var own_line = x + side > left + width
	var wanted_text = base_text + "\n " if own_line else base_text
	if label.text != wanted_text: label.text = wanted_text
	if own_line:
		x = left
		y += line_height + spacing
	size = Vector2(side, side)
	position = Vector2(x, y + (line_height - side) / 2.0).round()
	var shown_lines = lines + (1 if own_line else 0)
	visible = label.max_lines_visible < 0 || shown_lines <= label.max_lines_visible
