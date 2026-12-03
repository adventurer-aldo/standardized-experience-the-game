extends VBoxContainer

## Choice attempt, as on a paper test: the alternatives are listed a), b), c)... and the student
## circles the ones they pick with their pen (tap again and the circle fades away). Any number
## may be circled — nothing on paper stops it — so the question's text says how many, if it wants.
## Strict (veracity): each alternative gets a "( )" to write V or F in (printed by hand, not
## cursive, and no a) b) c): nothing is circled); tapping cycles empty → V → F → empty. Each
## alternative counts on its own then (see score_fraction), and is corrected on its own: a tick
## or a cross right after its text, with the points it gave. With Unit on, each V/F is still
## ticked or crossed, but the question is graded as one whole (all right, or wrong).
##
## Right means every alternative is right: an answer circled, a decoy left alone (Strict: the
## right letter written). Corrections only touch what's wrong: a circled decoy is crossed, an
## answer that wasn't circled gets the teacher's red circle, a wrong or missing V/F gets the
## right letter. Nothing circled or written at all is a blank answer (see OpenAttempt.solve).

signal add_to_might(value: int)

enum Mark { EMPTY, TRUE, FALSE }
const MARK_TEXTS = ["", "V", "F"]
const TAP_SLOP = 14.0
static var LETTER_SIZE:= 28 if UI.IOS else 22
static var TEXT_SIZE:= 26 if UI.IOS else 20

var question: Question
var options: Array = []
## Per alternative: {"panel", "letter", "slot", "ink", "teacher", "loop", "written"}.
var rows: Array = []
var selected: Array[bool] = []
var marks: Array[int] = []
var solved:= false
var press_at:= Vector2.INF
## Negative grading (set by the attempt): a wrong V/F takes its share off.
var negative:= false
## What the question is worth while being corrected (set by the attempt); -1 if unknown.
var points:= -1.0
## Room a V/F's tick/cross and points take after its text.
const MARK_ROOM = 100.0

func setup(with_question: Question) -> void:
	question = with_question
	options = question.formulated_variables.filter(func (entry): return entry is Dictionary && entry.has("veracity"))
	if options.is_empty(): options = question.build_choice_options()
	add_theme_constant_override("separation", 2)

	for i in options.size():
		selected.push_back(false)
		marks.push_back(Mark.EMPTY)
		add_child(make_row(i))

static func letter_of(i: int) -> String:
	var letters = "abcdefghijklmnopqrstuvwxyz"
	return (letters[i % 26] if i < 26 else letters[i / 26 - 1] + letters[i % 26]) + ")"

func make_row(i: int) -> Control:
	var panel = PanelContainer.new()
	var style = StyleBoxEmpty.new()
	style.content_margin_left = 16
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# Presses go on up too, so the sheet still scrolls when dragged over the alternatives.
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.gui_input.connect(_on_row_input.bind(i))

	var line = HBoxContainer.new()
	# Room for the circle around a), not much more; V/F's brackets need less.
	line.add_theme_constant_override("separation", 10 if question.is_choice_marked() else 16)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(line)
	var row = {"panel": panel, "loop": -1, "written": -1, "teacher": null, "slot": null, "text": null}

	if question.is_choice_marked():
		var slot = AnswerCheck.make_label("(       )", false, LETTER_SIZE)
		slot.autowrap_mode = TextServer.AUTOWRAP_OFF
		slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(slot)
		row["slot"] = slot

	if !question.is_choice_marked():
		var letter = AnswerCheck.make_label(letter_of(i), false, LETTER_SIZE)
		letter.autowrap_mode = TextServer.AUTOWRAP_OFF
		letter.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(letter)
		row["letter"] = letter

	var content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(content)
	var texture = Question.load_first_image(int(options[i].get("mediaset_id", 0)))
	if texture != null:
		var image = TextureRect.new()
		image.texture = texture
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		image.custom_minimum_size = Vector2(0, 160)
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(image)
	var text: String = options[i].get("text", "")
	if !text.is_empty() || texture == null:
		var label = AnswerCheck.make_label(text, false, TEXT_SIZE)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(label)
		row["text"] = label

	# The pen's marks lie over the whole row (a PanelContainer fits it to the row).
	var ink = InkLayer.new()
	panel.add_child(ink)
	row["ink"] = ink
	rows.push_back(row)
	return panel

## A tap (pressed and let go without dragging, so scrolling the sheet doesn't pick anything).
func _on_row_input(event: InputEvent, i: int) -> void:
	if solved: return
	if event is InputEventMouseButton && event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press_at = event.global_position
		elif press_at != Vector2.INF && press_at.distance_to(event.global_position) <= TAP_SLOP:
			press_at = Vector2.INF
			# Not accepted: the sheet saw the press, and must see the release too, or its mouse drag
			# never ends (the page would follow the mouse).
			if question.is_choice_marked(): cycle_mark(i)
			else: toggle(i)

## Where a control sits, in the coordinates of row i's ink.
func local_rect(i: int, control: Control) -> Rect2:
	var ink: Control = rows[i]["ink"]
	var to_ink = ink.get_global_transform().affine_inverse() * control.get_global_transform()
	return Rect2(to_ink.origin, control.size * to_ink.get_scale())

func toggle(i: int) -> void:
	selected[i] = !selected[i]
	var row: Dictionary = rows[i]
	if selected[i]:
		row["loop"] = row["ink"].add(InkLayer.loop(local_rect(i, row["letter"]), Vector2(7, 3)))
	else:
		row["ink"].fade(row["loop"])
		row["loop"] = -1
	add_to_might.emit(3)

func cycle_mark(i: int) -> void:
	marks[i] = (marks[i] + 1) % 3
	var row: Dictionary = rows[i]
	if row["written"] >= 0: row["ink"].fade(row["written"])
	row["written"] = write_in_slot(i, MARK_TEXTS[marks[i]], null) if marks[i] != Mark.EMPTY else -1
	add_to_might.emit(3)

## Prints `text` (V or F) inside row i's "( )" with the student's pen.
func write_in_slot(i: int, text: String, _color) -> int:
	return rows[i]["ink"].add(InkLayer.print_letter(text, letter_box(local_rect(i, rows[i]["slot"]))))

## The square a V or F is printed in, in the middle of the brackets.
func letter_box(slot: Rect2) -> Rect2:
	var side = slot.size.y * 0.8
	return Rect2(slot.get_center() - Vector2(side, side) / 2.0 + Vector2(0, slot.size.y * 0.04), Vector2(side, side))

## What was picked, to keep with the quiz: the alternatives' texts, or "text: V/F" when marking.
func get_attempt() -> Array:
	var res = []
	for i in options.size():
		var text = str(options[i].get("text", "#%d" % (i + 1)))
		if question.is_choice_marked():
			if marks[i] != Mark.EMPTY: res.push_back("%s: %s" % [text, MARK_TEXTS[marks[i]]])
		elif selected[i]:
			res.push_back(text)
	return res

## Something circled (or written).
func is_answered() -> bool:
	return !is_blank()

## Nothing circled, nothing written: the student didn't try this one.
func is_blank() -> bool:
	if question.is_choice_marked(): return marks.all(func (m): return m == Mark.EMPTY)
	return !selected.has(true)

func solve() -> bool:
	solved = true
	var all_right = true
	for i in options.size():
		rows[i]["panel"].mouse_default_cursor_shape = Control.CURSOR_ARROW
		if !is_right(i): all_right = false
	return all_right

## V/F: each alternative is worth its share (see item_fraction). Circled choices, and V/F with
## Unit on: all or nothing.
func score_fraction(negative_grading: bool) -> float:
	if !is_itemized():
		if range(options.size()).all(is_right): return 1.0
		return -1.0 if negative_grading && !is_blank() else 0.0
	var total = 0.0
	for i in options.size(): total += item_fraction(i, negative_grading)
	return total / maxf(options.size(), 1.0)

## One V/F alternative: 1 if right; -1 if wrong (not empty) with negative grading; else 0.
func item_fraction(i: int, negative_grading: bool) -> float:
	if is_right(i): return 1.0
	return -1.0 if negative_grading && marks[i] != Mark.EMPTY else 0.0

## V/F with Unit off: each alternative is corrected and scored on its own.
func is_itemized() -> bool:
	return question.is_choice_marked() && question.is_itemized()

## How much this question is worth, in answers: each V/F alternative, or each right choice.
func weight() -> float:
	if question.is_choice_marked(): return float(options.size())
	return maxf(options.filter(func (o): return o.get("veracity", false)).size(), 1.0)

func is_right(i: int) -> bool:
	var truth: bool = options[i]["veracity"]
	if question.is_choice_marked(): return marks[i] == (Mark.TRUE if truth else Mark.FALSE)
	return selected[i] == truth

## The teacher's pen goes down the alternatives. Circled: only what's wrong is marked. V/F:
## each gets a tick or a cross at the end of its line (and its points, itemized), after the
## right letter where it was wrong.
func play_marks() -> void:
	for i in options.size():
		if is_right(i):
			if question.is_choice_marked(): await mark_item(i, true)
			continue
		var row: Dictionary = rows[i]
		if row["teacher"] == null: row["teacher"] = PenMarks.attach(row["ink"])
		var pen: PenMarks = row["teacher"]
		var truth: bool = options[i]["veracity"]
		if question.is_choice_marked():
			var right_text = MARK_TEXTS[Mark.TRUE if truth else Mark.FALSE]
			var slot: Rect2 = local_rect(i, row["slot"])
			var box = letter_box(slot)
			if marks[i] == Mark.EMPTY:
				# Left empty: the right letter goes in the brackets.
				await pen.play(InkLayer.print_letter(right_text, box), PenMarks.RED, 2.6)
			else:
				# Wrong letter: struck, and the right one printed small above-right of it.
				var y = slot.get_center().y + 2.0
				await pen.strike(Vector2(slot.position.x + slot.size.x * 0.25, y + 4), Vector2(slot.end.x - slot.size.x * 0.25, y - 4))
				var small = Rect2(box.position + Vector2(box.size.x * 0.55, -box.size.y * 0.55), box.size * 0.6)
				await pen.play(InkLayer.print_letter(right_text, small), PenMarks.RED, 2.4)
			await mark_item(i, false)
			continue
		var letter: Rect2 = local_rect(i, row["letter"])
		if selected[i]:
			# A decoy circled: crossed out.
			await pen.cross(letter.get_center(), maxf(letter.size.y, 26.0))
		else:
			# An answer left alone: the teacher circles it.
			await pen.play(InkLayer.loop(letter, Vector2(9, 5)), PenMarks.RED, 2.6)

## A V/F's tick or cross right after its text, then (itemized, worth known) the points it gave.
func mark_item(i: int, right: bool) -> void:
	var row: Dictionary = rows[i]
	if row["teacher"] == null: row["teacher"] = PenMarks.attach(row["ink"])
	var pen: PenMarks = row["teacher"]
	var at = await text_end(i)
	if right: await pen.tick(at + Vector2(14, 6), 22.0)
	else: await pen.cross(at + Vector2(16, 0), 18.0)
	if !is_itemized() || points < 0.0: return
	var share = points / maxf(options.size(), 1.0) * item_fraction(i, negative)
	await pen.write(PenMarks.points_text(share), at + Vector2(40, 7), 0.95)

## Where alternative i's text ends (the middle of its last line), in its ink's coordinates. As
## with a word that doesn't fit, the marks start a line of their own when the last one is full.
func text_end(i: int) -> Vector2:
	var row: Dictionary = rows[i]
	var label: Label = row["text"]
	if label == null:
		# Image only: after the brackets.
		var slot: Rect2 = local_rect(i, row["slot"])
		return Vector2(slot.end.x + 4, slot.get_center().y)
	var font = label.get_theme_font("font")
	var font_size = label.get_theme_font_size("font_size")
	var para = TextParagraph.new()
	para.width = label.size.x
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE \
		| TextServer.BREAK_TRIM_START_EDGE_SPACES | TextServer.BREAK_TRIM_END_EDGE_SPACES
	para.add_string(label.text, font, font_size)
	var lines = para.get_line_count()
	var spacing = label.get_theme_constant("line_spacing")
	var y = 0.0
	for k in lines - 1: y += para.get_line_size(k).y + spacing
	var line_height = para.get_line_size(lines - 1).y if lines > 0 else float(font_size)
	var x = (para.get_line_width(lines - 1) if lines > 0 else 0.0) + font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if x + MARK_ROOM > label.size.x:
		label.text += "\n "
		await get_tree().process_frame
		x = 0.0
		y += line_height + spacing
	return local_rect(i, label).position + Vector2(x, y + line_height / 2.0)
