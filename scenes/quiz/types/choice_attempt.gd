extends VBoxContainer

## Choice attempt: every right answer and wrong choice as a toggle card.
## - Single answer: picking one card drops the others. Picking none is a valid answer.
## - Multichoice (on, or forced by more than one right answer): any set of cards.
## - Strict: a button left of each card cycles empty → true → false; every card must be marked.

signal add_to_might(value: int)

enum Mark { EMPTY, TRUE, FALSE }
const MARK_TEXTS = ["  ", "V", "F"]

var question: Question
var options: Array = []
var cards: Array[PanelContainer] = []
var mark_buttons: Array[Button] = []
var selected: Array[bool] = []
var marks: Array[int] = []
var solved:= false

var style_idle = AnswerCheck.box(Color(1, 1, 1, 0.35), Color(0.35, 0.35, 0.45, 0.8))
var style_picked = AnswerCheck.box(Color(1.0, 0.86, 0.35, 0.9), Color(0.75, 0.5, 0.0), 3)

func setup(with_question: Question) -> void:
	question = with_question
	options = question.formulated_variables.filter(func (entry): return entry is Dictionary && entry.has("veracity"))
	if options.is_empty(): options = question.build_choice_options()
	add_theme_constant_override("separation", 6)

	if question.is_choice_marked():
		add_child(AnswerCheck.make_label("Mark each one as true (V) or false (F).", false, 14, Color(0.25, 0.25, 0.3)))
	elif question.allows_many_choices():
		add_child(AnswerCheck.make_label("More than one may be right.", false, 14, Color(0.25, 0.25, 0.3)))

	for i in options.size():
		selected.push_back(false)
		marks.push_back(Mark.EMPTY)
		add_child(make_row(i))

func make_row(i: int) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	if question.is_choice_marked():
		var mark = AnswerCheck.make_button(MARK_TEXTS[0], "Cycle: empty, true, false")
		mark.custom_minimum_size = Vector2(44, 44)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.add_theme_font_size_override("font_size", 22)
		mark.pressed.connect(cycle_mark.bind(i))
		mark_buttons.push_back(mark)
		row.add_child(mark)

	var card = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("panel", style_idle)
	card.gui_input.connect(_on_card_input.bind(i))
	var content = VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(content)

	var texture = Question.load_first_image(int(options[i].get("mediaset_id", 0)))
	if texture != null:
		var image = TextureRect.new()
		image.texture = texture
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.custom_minimum_size = Vector2(0, 160)
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(image)
	var text: String = options[i].get("text", "")
	if !text.is_empty() || texture == null:
		var label = AnswerCheck.make_label(text, false, 20)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(label)
	cards.push_back(card)
	row.add_child(card)
	return row

func _on_card_input(event: InputEvent, i: int) -> void:
	if solved: return
	if event is InputEventMouseButton && event.pressed && event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if question.is_choice_marked():
			cycle_mark(i)
		else:
			toggle(i)

func toggle(i: int) -> void:
	var now = !selected[i]
	if now && !question.allows_many_choices():
		for j in selected.size(): set_selected(j, false)
	set_selected(i, now)
	add_to_might.emit(3)

func set_selected(i: int, value: bool) -> void:
	selected[i] = value
	cards[i].add_theme_stylebox_override("panel", style_picked if value else style_idle)

func cycle_mark(i: int) -> void:
	if solved: return
	marks[i] = (marks[i] + 1) % 3
	mark_buttons[i].text = MARK_TEXTS[marks[i]]
	cards[i].add_theme_stylebox_override("panel", style_idle if marks[i] == Mark.EMPTY else style_picked)
	add_to_might.emit(3)

## What was picked, to keep with the quiz: option texts, or "text: V/F" when marking.
func get_attempt() -> Array:
	var res = []
	for i in options.size():
		var text = str(options[i].get("text", "#%d" % (i + 1)))
		if question.is_choice_marked():
			if marks[i] != Mark.EMPTY: res.push_back("%s: %s" % [text, MARK_TEXTS[marks[i]]])
		elif selected[i]:
			res.push_back(text)
	return res

## True once something is picked (or every card marked) — enough to answer.
func is_answered() -> bool:
	if question.is_choice_marked(): return !marks.has(Mark.EMPTY)
	return selected.has(true)

func solve() -> bool:
	solved = true
	var all_right = true
	for i in options.size():
		var truth: bool = options[i]["veracity"]
		var right: bool
		if question.is_choice_marked():
			right = marks[i] == (Mark.TRUE if truth else Mark.FALSE)
			mark_buttons[i].disabled = true
		else:
			right = selected[i] == truth
		if !right: all_right = false
		var picked = marks[i] != Mark.EMPTY if question.is_choice_marked() else selected[i]
		paint(i, right, truth, picked)
	return all_right

func paint(i: int, right: bool, truth: bool, picked: bool) -> void:
	var border = AnswerCheck.RIGHT if right else AnswerCheck.WRONG
	var bg = Color(1.0, 0.86, 0.35, 0.9) if picked else Color(1, 1, 1, 0.35)
	cards[i].add_theme_stylebox_override("panel", AnswerCheck.box(bg, border, 4))
	cards[i].mouse_default_cursor_shape = Control.CURSOR_ARROW
	var note = "✓" if right else ("should be " + ("true" if truth else "false") if question.is_choice_marked()
		else ("missed" if truth else "wrong"))
	var label = AnswerCheck.make_label(note, true, 26, border)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards[i].get_child(0).add_child(label)
