extends Control
## Dev showcase for the quiz's handwriting (run with F6): a quiz-style answer box with the
## Handwriting overlay, Practice hints for "photosynthesis" / "group of related elements",
## and a button that corrects it with the teacher's pen.

const ANSWERS = ["photosynthesis", "group of related elements"]
var text_edit: TextEdit
var hand: Handwriting

func _ready() -> void:
	var paper = ColorRect.new()
	paper.color = Color(0.97, 0.95, 0.89)
	paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(paper)
	var box = VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 80
	box.offset_right = -80
	box.offset_top = 60
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	box.add_child(AnswerCheck.make_label("Handwriting demo: type (Enter = new answer line). Hints follow: " + ", ".join(ANSWERS), false, 18))
	text_edit = TextEdit.new()
	text_edit.add_theme_font_override("font", preload("res://fonts/Allison-Regular.ttf"))
	text_edit.add_theme_font_size_override("font_size", 33)
	text_edit.add_theme_color_override("font_color", Color(0, 0, 0.165))
	var line = StyleBoxFlat.new()
	line.bg_color = Color(0, 0, 0, 0)
	line.border_color = Color(0.2, 0.2, 0.3, 0.4)
	line.border_width_bottom = 1
	line.content_margin_left = 8
	for state in ["normal", "focus", "read_only"]: text_edit.add_theme_stylebox_override(state, line)
	text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(text_edit)
	hand = Handwriting.attach(text_edit)
	NextWordHint.attach(text_edit, func (_line: int) -> Array: return ANSWERS)
	OrderBadges.attach(text_edit)
	var buttons = HBoxContainer.new()
	box.add_child(buttons)
	buttons.add_child(UI.button("Correct it", correct))
	buttons.add_child(UI.button("Reset", reset, UI.Kind.SECONDARY))
	text_edit.grab_focus()

## Ticks lines that are an answer, strikes the rest and writes the right one below.
func correct() -> void:
	text_edit.editable = false
	var wrong: Array = []
	for line in text_edit.get_line_count():
		var written = text_edit.get_line(line).strip_edges()
		if written.is_empty(): continue
		if written.to_lower() in ANSWERS:
			await hand.marks.tick(hand.line_end(line) + Vector2(14, -8), 26.0)
		else:
			for segment in hand.line_segments(line):
				await hand.marks.strike(segment[0] + Vector2(-3, -6), segment[1] + Vector2(3, -6))
			await hand.marks.cross(hand.line_end(line) + Vector2(18, -10), 22.0)
			wrong.append(line)
	var spots = hand.reserve_rows(wrong.size())
	for i in wrong.size():
		await hand.marks.write(ANSWERS[i % ANSWERS.size()], spots[i], hand.px * 0.9)
	await hand.marks.write("+1,5", Vector2(text_edit.size.x - 90, 30), 1.6)

func reset() -> void:
	hand.marks.clear()
	hand.extra_rows = 0
	text_edit.editable = true
	text_edit.text = ""
	text_edit.grab_focus()
