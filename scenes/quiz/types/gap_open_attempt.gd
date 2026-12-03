extends VBoxContainer

## Gap + Open attempt: the question's sentence with a line to write on for each blank
## ("{_}" in the question text; answer i fills blank i). Writing is centred on the line, and the
## line grows if more is written than it was sized for. Enter goes to the next blank.
## Right only if every blank is. Corrections: a tick after each right blank; wrong ones are
## struck out with the answer written above.

signal add_to_might(value: int)

const PRINT_FONT = preload("res://fonts/times.ttf")
const HAND_FONT = preload("res://fonts/Allison-Regular.ttf")
const INK = Color(0, 0, 0.165)
const FONT_SIZE = 33
const MIN_WIDTH = 60.0
## Handwriting rows keep room under the baseline for descenders; the line to write on goes up
## by this much so letters sit on it (and the printed words are raised to match).
const LINE_RAISE = (Hershey.ROW_UNITS - Hershey.BASELINE_FROM_TOP) * Handwriting.BASE_PX - 4.0
const WORD_DESCENT = 5.0

var question: Question
## Practice: the next word of the blank's answer shows faintly.
var hints:= false
var compact:= false
## [{"edit": TextEdit or LineEdit, "alts": Array, "right": bool, "written": String}]
var blanks: Array = []
var alt_hits: Array = []
var flow: HFlowContainer

func setup(with_question: Question) -> void:
	question = with_question
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 30)
	add_child(flow)
	var answers: Array = question.answer.map(func (entry): return Array(entry.get("texts", [""])) if entry is Dictionary else [""])
	var parts: PackedStringArray = question.question[0].split(Question.GAP_TOKEN)
	for i in parts.size():
		for word in parts[i].split(" ", false): flow.add_child(word_label(word))
		if i < parts.size() - 1:
			var alts = answers[i] if i < answers.size() else [""]
			flow.add_child(make_blank(alts.filter(func (alt): return !str(alt).strip_edges().is_empty())))

func word_label(word: String) -> Control:
	var label = Label.new()
	label.text = word
	label.add_theme_font_override("font", PRINT_FONT)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color.BLACK)
	label.size_flags_vertical = Control.SIZE_SHRINK_END
	if !Main.data.handwriting(): return label
	var raised = MarginContainer.new()
	raised.add_theme_constant_override("margin_bottom", int(LINE_RAISE - WORD_DESCENT))
	raised.size_flags_vertical = Control.SIZE_SHRINK_END
	raised.add_child(label)
	return raised

## How wide a blank starts: between a random answer's width and the longest's (User setting).
func start_width(alts: Array, measure: Callable) -> float:
	if alts.is_empty(): return MIN_WIDTH
	var widths = alts.map(func (alt): return measure.call(str(alt)))
	var bias = Main.data.gap_size_bias
	return maxf(lerpf(widths.pick_random(), widths.max(), bias), MIN_WIDTH)

func make_blank(alts: Array) -> Control:
	var underline = StyleBoxFlat.new()
	underline.bg_color = Color(0, 0, 0, 0)
	underline.border_color = Color(0.15, 0.15, 0.25, 0.8)
	underline.border_width_bottom = 2
	underline.content_margin_left = 6
	underline.content_margin_right = 6
	var index = blanks.size()
	var edit: Control
	if Main.data.handwriting():
		var text_edit = TextEdit.new()
		text_edit.add_theme_font_override("font", HAND_FONT)
		text_edit.add_theme_font_size_override("font_size", FONT_SIZE)
		text_edit.add_theme_color_override("font_color", INK)
		var on_baseline: StyleBoxFlat = underline.duplicate()
		on_baseline.expand_margin_bottom = -LINE_RAISE
		for state in ["normal", "focus", "read_only"]: text_edit.add_theme_stylebox_override(state, on_baseline)
		text_edit.context_menu_enabled = false
		text_edit.text_changed.connect(func (): add_to_might.emit(1))
		if hints: NextWordHint.attach(text_edit, func (_line: int) -> Array: return alts)
		var hand = Handwriting.attach(text_edit)
		hand.align_center = true
		hand.grow_width = true
		var width = start_width(alts, func (text): return Hershey.text_width(text, hand.px)) + 24.0
		hand.base_width = width
		text_edit.custom_minimum_size.x = width
		edit = text_edit
	else:
		var line_edit = LineEdit.new()
		line_edit.add_theme_font_override("font", HAND_FONT)
		line_edit.add_theme_font_size_override("font_size", FONT_SIZE)
		line_edit.add_theme_color_override("font_color", INK)
		line_edit.add_theme_color_override("font_uneditable_color", INK)
		for state in ["normal", "focus", "read_only"]: line_edit.add_theme_stylebox_override(state, underline)
		line_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		line_edit.expand_to_text_length = true
		line_edit.context_menu_enabled = false
		line_edit.custom_minimum_size.x = start_width(alts, func (text):
			return HAND_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x) + 24.0
		line_edit.text_changed.connect(func (_t): add_to_might.emit(1))
		line_edit.text_submitted.connect(func (_t): next_blank(index))
		line_edit.set_meta("marks", PenMarks.attach(line_edit))
		edit = line_edit
	edit.size_flags_vertical = Control.SIZE_SHRINK_END
	# One line per blank: Enter moves on.
	edit.gui_input.connect(func (event: InputEvent):
		if event is InputEventKey && event.pressed && event.keycode in [KEY_ENTER, KEY_KP_ENTER] && edit is TextEdit:
			edit.accept_event()
			next_blank(index))
	blanks.append({"edit": edit, "alts": alts, "right": false, "written": ""})
	return edit

func next_blank(index: int) -> void:
	if index + 1 < blanks.size(): blanks[index + 1]["edit"].grab_focus()

func focus_first() -> void:
	if !blanks.is_empty(): blanks[0]["edit"].grab_focus()

func written(blank: Dictionary) -> String:
	return blank["edit"].text.strip_edges()

## Worth: the length of the blanks' shortest answers (see AnswerCheck.text_weight).
func weight() -> float:
	return AnswerCheck.text_weight(blanks.map(func (blank): return AnswerCheck.shortest(blank["alts"])))

func is_blank() -> bool:
	return blanks.all(func (blank): return written(blank).is_empty())

func get_attempt() -> Array:
	return blanks.map(written)

func get_alt_hits() -> Array:
	return alt_hits

func solve() -> bool:
	var all_right = !blanks.is_empty()
	alt_hits = []
	for i in blanks.size():
		var blank = blanks[i]
		blank["edit"].editable = false
		blank["written"] = written(blank)
		blank["right"] = AnswerCheck.is_match(blank["written"], blank["alts"], question.is_strict)
		if blank["right"]:
			var target = AnswerCheck.comparable(blank["written"], question.is_strict)
			var hit = blank["alts"].filter(func (alt): return AnswerCheck.comparable(str(alt), question.is_strict) == target)
			alt_hits.push_back([i, str(hit[0]) if !hit.is_empty() else str(blank["alts"][0])])
		else:
			all_right = false
	return all_right

## Pen corrections, blank by blank.
func play_marks() -> void:
	for blank in blanks:
		var edit: Control = blank["edit"]
		var hand = Handwriting.of(edit)
		var marks: PenMarks = hand.marks if hand != null else edit.get_meta("marks")
		var text: String = blank["written"]
		var y = edit.size.y - 14.0
		var from_x = edit.size.x / 2.0 - text_width(edit, text) / 2.0
		var to_x = from_x + text_width(edit, text)
		if hand != null && !text.is_empty():
			var segments = hand.line_segments(0)
			if !segments.is_empty():
				from_x = segments[0][0].x
				to_x = segments[segments.size() - 1][1].x
				y = segments[0][0].y - 4.5 * hand.px
		if blank["right"]:
			await marks.tick(Vector2(to_x + 12, y + 2), 22.0)
			continue
		if !text.is_empty(): await marks.strike(Vector2(from_x - 3, y), Vector2(to_x + 3, y))
		if blank["alts"].is_empty(): continue
		var answer = question.preferred_alt(blanks.find(blank), blank["alts"])
		if answer.is_empty(): answer = AnswerCheck.closest_alt(text, blank["alts"])
		var width = PenMarks.text_width(answer, 1.05)
		await marks.write(answer, Vector2(edit.size.x / 2.0 - width / 2.0, -4), 1.05)

func text_width(edit: Control, text: String) -> float:
	var hand = Handwriting.of(edit)
	if hand != null: return Hershey.text_width(text, hand.px)
	return HAND_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
