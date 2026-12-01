extends Control
## Prototype: Gap + Open (run with F6). Not wired into the game yet.
##
## EDITOR (top): the question is one text with blanks in it. "+ Answer" puts a blank at the
## caret; each blank shows its answer in blue, in place, and IS that answer: typing in the answer
## box rewrites the blank, deleting the answer deletes the blank. The blue text can't be typed
## over in the question: clicking it (or trying to type in it) jumps to its answer box, caret
## where you clicked. Deleting a whole blank from the question (selecting across it) deletes its
## answer. Stored as the text with "{_}" per blank, answers in order (shown under the editor).
##
## QUIZ (bottom): the sentence with a written-on line for each blank, at least as wide as the
## blank's longest accepted answer. Enter goes to the next blank. "Correct" marks each one.

const TOKEN = "{_}"
const PLACEHOLDER = "____"
const BLUE = Color("1a56db")
const BLUE_FOCUS = Color("002f9e")
const TEXT = Color(0.08, 0.08, 0.12)
const PRINT_FONT = preload("res://fonts/times.ttf")
const HAND_FONT = preload("res://fonts/Allison-Regular.ttf")

var question_edit: TextEdit
var answers_box: VBoxContainer
var stored_label: Label
var preview: HFlowContainer
var score_label: Label
## Blanks in the question, in order: {"start", "end", "row", "main": LineEdit, "alts": LineEdit}.
var gaps: Array = []
var previous:= ""
var focused_gap:= -1
## Where the caret last was in the question (for "+ Answer").
var last_caret:= 0
## [{"edit": TextEdit, "alts": Array}] in the quiz preview.
var blanks: Array = []

class GapHighlighter extends SyntaxHighlighter:
	var demo
	func _get_line_syntax_highlighting(line: int) -> Dictionary:
		var start = demo.line_offset(line)
		var length = get_text_edit().get_line(line).length()
		var out = {0: {"color": TEXT}}
		for k in demo.gaps.size():
			var a = demo.gaps[k]["start"] - start
			var b = demo.gaps[k]["end"] - start
			if b <= 0 || a >= length: continue
			out[maxi(a, 0)] = {"color": BLUE_FOCUS if k == demo.focused_gap else BLUE}
			if b < length: out[b] = {"color": TEXT}
		return out

func _ready() -> void:
	var paper = ColorRect.new()
	paper.color = Color(0.95, 0.95, 0.93)
	paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(paper)
	var scroll = ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var page = MarginContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]: page.add_theme_constant_override("margin_" + side, 28)
	scroll.add_child(page)
	var column = UI.vbox(UI.GAP_L)
	page.add_child(column)
	column.add_child(UI.label("Gap + Open prototype", 26))
	column.add_child(build_editor())
	column.add_child(build_quiz())
	# An example to start from.
	set_question("{_} is the name of the {_} who saved the world.", [["Ana", "Ana Lima"], ["hero", "heroine"]])
	build_preview()

# ==============================================================================
# EDITOR
# ==============================================================================
func build_editor() -> Control:
	var card = UI.card(Color.WHITE)
	var box = UI.vbox(UI.GAP_S)
	card.add_child(box)
	box.add_child(UI.label("Editor", 20))
	box.add_child(UI.label("Question (blue = blanks; click one to edit its answer)", 14, UI.MUTED))
	question_edit = TextEdit.new()
	question_edit.custom_minimum_size.y = 80
	question_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	question_edit.add_theme_font_override("font", PRINT_FONT)
	question_edit.add_theme_font_size_override("font_size", 22)
	question_edit.add_theme_color_override("font_color", TEXT)
	question_edit.add_theme_color_override("background_color", Color.WHITE)
	question_edit.add_theme_color_override("caret_color", TEXT)
	var highlighter = GapHighlighter.new()
	highlighter.demo = self
	question_edit.syntax_highlighter = highlighter
	question_edit.text_changed.connect(_on_question_changed)
	question_edit.caret_changed.connect(func ():
		if question_edit.has_focus(): last_caret = caret_offset())
	question_edit.gui_input.connect(_on_question_input)
	box.add_child(question_edit)
	var bar = UI.hbox(UI.GAP_S)
	bar.add_child(UI.button("+ Answer (blank at the caret)", add_answer))
	box.add_child(bar)
	answers_box = UI.vbox(UI.GAP_S)
	box.add_child(answers_box)
	stored_label = UI.label("", 13, UI.MUTED)
	stored_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(stored_label)
	return card

func line_offset(line: int) -> int:
	var offset = 0
	for l in line: offset += question_edit.get_line(l).length() + 1
	return offset

func caret_offset() -> int:
	return line_offset(question_edit.get_caret_line()) + question_edit.get_caret_column()

func set_caret_offset(offset: int) -> void:
	var line = 0
	while line < question_edit.get_line_count() - 1 && offset > question_edit.get_line(line).length():
		offset -= question_edit.get_line(line).length() + 1
		line += 1
	question_edit.set_caret_line(line)
	question_edit.set_caret_column(clampi(offset, 0, question_edit.get_line(line).length()))

func display(gap: Dictionary) -> String:
	var text = gap["main"].text.strip_edges()
	return text if !text.is_empty() else PLACEHOLDER

## Replaces the question text ourselves (no diffing), keeping the caret at `caret`.
func put_text(text: String, caret: int) -> void:
	previous = text
	question_edit.text = text
	set_caret_offset(caret)
	question_edit.syntax_highlighter.clear_highlighting_cache()
	refresh()

## Typing in the question: what's outside the blanks is fine (blanks move along); touching a
## blank's text is undone and sends you to its answer; deleting whole blanks deletes them.
func _on_question_changed() -> void:
	var text = question_edit.text
	var old = previous
	var caret = caret_offset()
	# Anchor the change at the caret, so typing a letter equal to its neighbour is placed right.
	var s_max = mini(text.length() - caret, old.length())
	var s = 0
	while s < s_max && old[old.length() - 1 - s] == text[text.length() - 1 - s]: s += 1
	var limit = mini(old.length() - s, text.length() - s)
	var p = 0
	while p < limit && old[p] == text[p]: p += 1
	var cut_to = old.length() - s
	var delta = text.length() - old.length()
	var whole: Array = []
	for k in gaps.size():
		var gap = gaps[k]
		var touched = (p < gap["end"] && cut_to > gap["start"]) if cut_to > p else (gap["start"] < p && p < gap["end"])
		if !touched: continue
		if p <= gap["start"] && cut_to >= gap["end"]:
			whole.append(k)
		else:
			put_text(old, gap["start"])
			focus_answer(k, p - gap["start"])
			return
	for k in range(whole.size() - 1, -1, -1):
		gaps[whole[k]]["row"].queue_free()
		gaps.remove_at(whole[k])
	for gap in gaps:
		if gap["start"] >= cut_to:
			gap["start"] += delta
			gap["end"] += delta
	previous = text
	question_edit.syntax_highlighter.clear_highlighting_cache()
	refresh()

## A click on blue text goes to that answer, caret where it was clicked.
func _on_question_input(event: InputEvent) -> void:
	if !(event is InputEventMouseButton && !event.pressed && event.button_index == MOUSE_BUTTON_LEFT): return
	var at = caret_offset()
	for k in gaps.size():
		if gaps[k]["start"] <= at && at < gaps[k]["end"]:
			focus_answer.call_deferred(k, at - gaps[k]["start"])
			return

func focus_answer(k: int, column: int) -> void:
	var main: LineEdit = gaps[k]["main"]
	main.grab_focus()
	main.caret_column = clampi(column, 0, main.text.length()) if !main.text.strip_edges().is_empty() else 0

## A blank at the caret (after a blank if the caret is in one), with spaces around it.
func add_answer() -> void:
	var text = previous
	var at = clampi(last_caret, 0, text.length())
	for gap in gaps:
		if gap["start"] < at && at < gap["end"]: at = gap["end"]
	var before = " " if at > 0 && text[at - 1] != " " else ""
	var after = " " if at < text.length() && !(text[at] in " .,;:!?") else ""
	var index = gaps.filter(func (gap): return gap["start"] < at).size()
	var gap = make_gap("")
	gap["start"] = at + before.length()
	gap["end"] = gap["start"] + PLACEHOLDER.length()
	var shift = before.length() + PLACEHOLDER.length() + after.length()
	for other in gaps:
		if other["start"] >= at:
			other["start"] += shift
			other["end"] += shift
	gaps.insert(index, gap)
	answers_box.move_child(gap["row"], index)
	put_text(text.substr(0, at) + before + PLACEHOLDER + after + text.substr(at), gap["end"] + after.length())
	gap["main"].grab_focus()

func make_gap(main_text: String, alts:= []) -> Dictionary:
	var gap = {"start": 0, "end": 0}
	var row = UI.hbox(UI.GAP_S)
	var badge = UI.label("", 15, BLUE)
	badge.custom_minimum_size.x = 26
	row.add_child(badge)
	var main = UI.line_edit("Answer")
	main.text = main_text
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_theme_color_override("font_color", BLUE)
	row.add_child(main)
	var other = UI.line_edit("Other accepted answers, comma separated")
	other.text = ", ".join(PackedStringArray(alts))
	other.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	other.text_changed.connect(func (_t): refresh())
	row.add_child(other)
	row.add_child(UI.button("×", func (): remove_gap(gaps.find(gap)), UI.Kind.LINK))
	gap["row"] = row
	gap["main"] = main
	gap["alts"] = other
	gap["badge"] = badge
	main.text_changed.connect(func (_t): rewrite_gap(gaps.find(gap)))
	main.focus_entered.connect(func ():
		focused_gap = gaps.find(gap)
		question_edit.syntax_highlighter.clear_highlighting_cache()
		question_edit.queue_redraw())
	main.focus_exited.connect(func ():
		focused_gap = -1
		question_edit.syntax_highlighter.clear_highlighting_cache()
		question_edit.queue_redraw())
	answers_box.add_child(row)
	return gap

## The answer changed: its blank in the question says the same.
func rewrite_gap(k: int) -> void:
	if k < 0: return
	var gap = gaps[k]
	var text = previous
	var shown = display(gap)
	var delta = shown.length() - (gap["end"] - gap["start"])
	var caret = last_caret + (delta if last_caret >= gap["end"] else 0)
	var new_text = text.substr(0, gap["start"]) + shown + text.substr(gap["end"])
	gap["end"] = gap["start"] + shown.length()
	for other in gaps.slice(k + 1):
		other["start"] += delta
		other["end"] += delta
	put_text(new_text, caret)
	last_caret = caret

## Deleting an answer deletes its blank (and a space next to it).
func remove_gap(k: int) -> void:
	if k < 0: return
	var gap = gaps[k]
	var text = previous
	var from = gap["start"]
	var to = gap["end"]
	if to < text.length() && text[to] == " ": to += 1
	elif from > 0 && text[from - 1] == " ": from -= 1
	gap["row"].queue_free()
	gaps.remove_at(k)
	for other in gaps.slice(k):
		other["start"] -= to - from
		other["end"] -= to - from
	put_text(text.substr(0, from) + text.substr(to), from)

func set_question(template: String, answers: Array) -> void:
	for gap in gaps: gap["row"].queue_free()
	gaps = []
	var parts = template.split(TOKEN)
	var text = ""
	for i in parts.size():
		text += parts[i]
		if i < parts.size() - 1:
			var texts: Array = answers[i] if i < answers.size() else [""]
			var gap = make_gap(texts[0], texts.slice(1))
			gap["start"] = text.length()
			text += display(gap)
			gap["end"] = text.length()
			gaps.append(gap)
	put_text(text, text.length())

## What would be saved: the question with "{_}" per blank, and each blank's accepted answers.
func stored() -> Array:
	var template = previous
	for k in range(gaps.size() - 1, -1, -1):
		template = template.substr(0, gaps[k]["start"]) + TOKEN + template.substr(gaps[k]["end"])
	var answers = gaps.map(func (gap):
		var texts = [gap["main"].text.strip_edges()]
		for alt in gap["alts"].text.split(","):
			if !alt.strip_edges().is_empty() && !texts.has(alt.strip_edges()): texts.append(alt.strip_edges())
		return texts)
	return [template, answers]

func refresh() -> void:
	for k in gaps.size(): gaps[k]["badge"].text = str(k + 1) + "."
	var saved = stored()
	stored_label.text = "Stored as: question \"%s\" · answers %s" % [saved[0], JSON.stringify(saved[1])]

# ==============================================================================
# QUIZ PREVIEW
# ==============================================================================
func build_quiz() -> Control:
	var card = UI.card(Color.WHITE)
	var box = UI.vbox(UI.GAP)
	card.add_child(box)
	box.add_child(UI.label("As asked in a quiz", 20))
	preview = HFlowContainer.new()
	preview.add_theme_constant_override("h_separation", 8)
	preview.add_theme_constant_override("v_separation", 34)
	box.add_child(preview)
	var bar = UI.hbox(UI.GAP_S)
	bar.add_child(UI.button("↻ Rebuild from the editor", build_preview, UI.Kind.SECONDARY))
	bar.add_child(UI.button("Correct", correct))
	score_label = UI.label("", 16)
	bar.add_child(score_label)
	box.add_child(bar)
	return card

func build_preview() -> void:
	for child in preview.get_children(): child.queue_free()
	blanks = []
	score_label.text = ""
	var saved = stored()
	var parts = saved[0].split(TOKEN)
	for i in parts.size():
		for word in parts[i].split(" ", false):
			var label = Label.new()
			label.text = word
			label.add_theme_font_override("font", PRINT_FONT)
			label.add_theme_font_size_override("font_size", 22)
			label.add_theme_color_override("font_color", TEXT)
			label.size_flags_vertical = Control.SIZE_SHRINK_END
			preview.add_child(label)
		if i < parts.size() - 1:
			preview.add_child(make_blank(saved[1][i] if i < saved[1].size() else [""]))
	if !blanks.is_empty(): blanks[0]["edit"].grab_focus.call_deferred()

## A line to write on, at least as wide as the longest accepted answer.
func make_blank(alts: Array) -> TextEdit:
	var edit = TextEdit.new()
	edit.add_theme_font_override("font", HAND_FONT)
	edit.add_theme_font_size_override("font_size", 33)
	edit.add_theme_color_override("font_color", Color(0, 0, 0.165))
	var line = StyleBoxFlat.new()
	line.bg_color = Color(0, 0, 0, 0)
	line.border_color = Color(0.15, 0.15, 0.25, 0.8)
	line.border_width_bottom = 2
	line.content_margin_left = 6
	line.content_margin_right = 6
	for state in ["normal", "focus", "read_only"]: edit.add_theme_stylebox_override(state, line)
	var handwriting = Main.data.handwriting()
	var widest = 0.0
	for alt in alts:
		var width = Hershey.text_width(str(alt), Handwriting.BASE_PX) if handwriting \
			else HAND_FONT.get_string_size(str(alt), HORIZONTAL_ALIGNMENT_LEFT, -1, 33).x
		widest = maxf(widest, width)
	edit.custom_minimum_size = Vector2(maxf(widest, 50.0) + 24.0, 0 if handwriting else 46)
	edit.scroll_fit_content_height = !handwriting
	edit.size_flags_vertical = Control.SIZE_SHRINK_END
	var index = blanks.size()
	# One line per blank: Enter goes to the next one.
	edit.gui_input.connect(func (event: InputEvent):
		if event is InputEventKey && event.pressed && event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			edit.accept_event()
			if index + 1 < blanks.size(): blanks[index + 1]["edit"].grab_focus())
	blanks.append({"edit": edit, "alts": alts})
	if handwriting: Handwriting.attach(edit)
	else: edit.set_meta("marks", PenMarks.attach(edit))
	return edit

## Each blank: a tick if it's one of its answers; otherwise struck out (if written) with the
## answer written above it.
func correct() -> void:
	AnswerCheck.synonyms = Synonyms.for_subject(0)
	var right_count = 0
	for blank in blanks:
		var edit: TextEdit = blank["edit"]
		edit.editable = false
		var written = edit.text.strip_edges()
		var hand = Handwriting.of(edit)
		var marks: PenMarks = hand.marks if hand != null else edit.get_meta("marks")
		var end_x = (hand.line_end(0).x if hand != null else 6.0 + HAND_FONT.get_string_size(written, HORIZONTAL_ALIGNMENT_LEFT, -1, 33).x)
		if AnswerCheck.is_match(written, blank["alts"], false):
			right_count += 1
			await marks.tick(Vector2(end_x + 10, edit.size.y - 16), 22.0)
		else:
			if !written.is_empty() && hand != null:
				for segment in hand.line_segments(0):
					var lift = Vector2(0, -4.5 * hand.px)
					await marks.strike(segment[0] + lift + Vector2(-3, 0), segment[1] + lift + Vector2(3, 0))
			elif !written.is_empty():
				await marks.strike(Vector2(4, edit.size.y - 16), Vector2(end_x + 2, edit.size.y - 16))
			await marks.write(str(blank["alts"][0]), Vector2(6, -4), 1.05)
	score_label.text = "%d / %d right" % [right_count, blanks.size()]
