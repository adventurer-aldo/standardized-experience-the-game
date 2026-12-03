class_name HandField
extends TextEdit

## A small one-line field written by hand (Handwriting): it widens with what's written, from
## `min_width` up to `max_width`, then wraps onto more rows. Enter (or the phone's done key)
## emits `submitted` instead of starting a new line. Used where an answer is written somewhere
## other than the answer box: Label's bubbles, Schema's boxes.
##   var field = HandField.make(24)
##   field.submitted.connect(...)

signal submitted

const MARGIN_X = 8.0
const MARGIN_Y = 2.0

var hand: Handwriting
var min_width:= 90.0
var max_width:= 320.0:
	set(value):
		max_width = value
		fit()

static func make(font_size: int) -> HandField:
	var field = HandField.new()
	field.add_theme_font_size_override("font_size", font_size)
	var style = StyleBoxEmpty.new()
	style.content_margin_left = MARGIN_X
	style.content_margin_right = MARGIN_X
	style.content_margin_top = MARGIN_Y
	style.content_margin_bottom = MARGIN_Y
	for state in ["normal", "focus", "read_only"]: field.add_theme_stylebox_override(state, style)
	field.context_menu_enabled = false
	field.text_changed.connect(field.fit)
	field.gui_input.connect(field._on_key)
	field.hand = Handwriting.attach(field)
	field.fit()
	return field

## How big the writing is (Handwriting works it out from the font size the same way).
func px() -> float:
	return Handwriting.BASE_PX * get_theme_font_size("font_size") / Handwriting.BASE_FONT_SIZE

func fit() -> void:
	if "\n" in text:
		# A new line that got past _on_key (a phone keyboard's own Enter): it means "done".
		text = text.replace("\n", " ").strip_edges(false, true)
		set_caret_column(text.length())
		submitted.emit.call_deferred()
	var needed = Hershey.text_width(text, px()) + MARGIN_X * 2.0 + 16.0
	custom_minimum_size.x = clampf(needed, min_width, maxf(min_width, max_width))
	if custom_minimum_size.y <= 0.0:
		custom_minimum_size.y = Hershey.ROW_UNITS * px() + MARGIN_Y * 2.0

func _on_key(event: InputEvent) -> void:
	if event is InputEventKey && event.pressed && event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		accept_event()
		submitted.emit()

## Widens the field so `extra` (e.g. a correction written in it) fits too.
func make_room_for(extra: String, at_px: float) -> void:
	custom_minimum_size.x = maxf(custom_minimum_size.x, Hershey.text_width(extra, at_px) + MARGIN_X * 2.0 + 16.0)
