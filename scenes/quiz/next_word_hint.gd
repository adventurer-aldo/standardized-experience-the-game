extends Label
class_name NextWordHint

## Faint "next word" shown right after the caret of a TextEdit, but only while what's
## written so far follows one of the accepted answers (case and punctuation don't matter,
## small typos in finished words are forgiven).
##   "group of elements"  -> shows " related"
##   "group of elem"      -> shows "ents"
##   "group of members"   -> shows nothing
## Reusable: NextWordHint.attach(text_edit, func (line: int) -> Array: return [answers...])

## Nothing is hinted until this many letters were written on the line.
const MIN_TYPED = 3
## Finished words this similar to the answer's word still count as right.
const TYPO_TOLERANCE = 0.55

var text_edit: TextEdit
## (line: int) -> Array of accepted answer strings for that line.
var candidates: Callable

static func attach(to: TextEdit, candidates_for_line: Callable) -> NextWordHint:
	var hint = NextWordHint.new()
	hint.text_edit = to
	hint.candidates = candidates_for_line
	to.add_child(hint)
	return hint

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_override("font", text_edit.get_theme_font("font"))
	add_theme_font_size_override("font_size", text_edit.get_theme_font_size("font_size"))
	var color = text_edit.get_theme_color("font_color")
	color.a = 0.3
	add_theme_color_override("font_color", color)
	hide()
	text_edit.text_changed.connect(refresh)
	text_edit.caret_changed.connect(refresh)
	text_edit.focus_exited.connect(hide)
	visibility_changed.connect(func ():
		if visible: return
		make_room(false)
		var hand = Handwriting.of(text_edit)
		if hand != null: hand.set_hint(""))

func refresh() -> void:
	var line = text_edit.get_caret_line()
	var column = text_edit.get_caret_column()
	var line_text = text_edit.get_line(line)
	# Only hint at the end of the line, where the next word would go.
	if column != line_text.length() || !text_edit.editable || !text_edit.has_focus():
		hide()
		return
	var hint = suggest(line_text, candidates.call(line))
	if hint.is_empty():
		hide()
		return
	# Handwritten answers show the hint in faint handwriting instead.
	var hand = Handwriting.of(text_edit)
	if hand != null:
		hand.set_hint(hint)
		visible = true
		self_modulate = Color.TRANSPARENT
		return
	text = hint
	reset_size()
	place(line, column)
	show()

## Puts the hint right after the caret; on the next line if it would run off the edge.
func place(line: int, column: int) -> void:
	# The rect at `column` is the glyph just before the caret (the last one written).
	var glyph: Rect2i = text_edit.get_rect_at_line_column(line, column)
	# Centre on the written line so both baselines meet.
	var at = Vector2(glyph.end.x, glyph.position.y + (glyph.size.y - size.y) / 2.0)
	var right_edge = text_edit.size.x - text_edit.get_theme_stylebox("normal").get_margin(SIDE_RIGHT)
	if at.x + size.x > right_edge:
		text = text.strip_edges(true, false)
		reset_size()
		at = Vector2(text_edit.get_theme_stylebox("normal").get_margin(SIDE_LEFT),
			glyph.end.y + (glyph.size.y - size.y) / 2.0)
		make_room(true)
	else:
		make_room(false)
	position = at

## Grows the TextEdit by one line only while a hint wraps below the text, so it's not taller otherwise.
func make_room(wrapped: bool) -> void:
	if Handwriting.of(text_edit) != null: return
	var lines = text_edit.get_total_visible_line_count() + 1 if wrapped else 0
	text_edit.custom_minimum_size.y = text_edit.get_line_height() * lines

## What to show after `typed`, or "" if it doesn't follow any of `alts`.
static func suggest(typed: String, alts: Array) -> String:
	if normalize(typed).length() < MIN_TYPED: return ""
	var typed_words = typed.split(" ", false)
	var finished_word = typed.ends_with(" ")
	var done: Array = Array(typed_words) if finished_word else Array(typed_words.slice(0, -1))
	var partial: String = "" if finished_word else typed_words[-1]
	for alt in alts:
		var words = String(alt).split(" ", false)
		if done.size() >= words.size(): continue
		var follows = true
		for i in done.size():
			if !same_word(done[i], words[i]):
				follows = false
				break
		if !follows: continue
		var current: String = words[done.size()]
		if partial.is_empty():
			return current
		if normalize(current) == normalize(partial):
			if done.size() + 1 < words.size(): return " " + words[done.size() + 1]
		elif current.to_lower().begins_with(partial.to_lower()):
			return current.substr(partial.length())
	return ""

static func same_word(a: String, b: String) -> bool:
	a = normalize(a)
	b = normalize(b)
	return a == b || (b.length() >= 4 && a.similarity(b) >= TYPO_TOLERANCE)

static func normalize(word: String) -> String:
	var out = ""
	for c in word.to_lower():
		if !(c in ".,;:!?()[]\"'«»“”") && c != " ": out += c
	return out
