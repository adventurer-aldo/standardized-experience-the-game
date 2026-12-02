class_name GapLink
extends Node

## Gap + Open in the question editor. The question text shows each blank in blue, as its answer,
## centred in a space as wide as its longest accepted answer. Blank i is answer row i:
## - "+" (add answer) puts a new blank at the question's caret;
## - typing in an answer rewrites its blank; deleting the answer deletes the blank;
## - blue text can't be typed over: clicking it (or trying to) jumps to its answer;
## - deleting a whole blank in the question (selecting across it) deletes its answer.
## Saved as the question text with Question.GAP_TOKEN per blank (template()) and the rows'
## answers in blank order (answers()). Turning Gap on links answers already in the text.

const BLUE = Color("1a56db")
const BLUE_FOCUS = Color("002f9e")
const PLACEHOLDER = "____"
const PAD = "\u00A0" # No-break space: pads a blank to its longest answer.

var question_edit: TextEdit
var opens: Node
var rows_box: Node
var active:= false
## {"start", "end", "row", "pad"} in text order; pad = no-break spaces before the answer.
var gaps: Array = []
var previous:= ""
var last_caret:= 0
var focused_gap:= -1
var busy:= false
var highlighter: GapHighlighter
var old_highlighter: SyntaxHighlighter
var recheck:= 0.0
## How things were just before Gap went on ({"text", "answers"}), and whether anything was
## edited since: turning Gap off untouched puts them back exactly (an accidental click).
var snapshot:= {}
var untouched:= false

class GapHighlighter extends SyntaxHighlighter:
	var link: GapLink
	func _get_line_syntax_highlighting(line: int) -> Dictionary:
		var edit = get_text_edit()
		var start = link.line_offset(line)
		var length = edit.get_line(line).length()
		var normal = edit.get_theme_color("font_color")
		var out = {0: {"color": normal}}
		for k in link.gaps.size():
			var a = link.gaps[k]["start"] - start
			var b = link.gaps[k]["end"] - start
			if b <= 0 || a >= length: continue
			out[maxi(a, 0)] = {"color": BLUE_FOCUS if k == link.focused_gap else BLUE}
			if b < length: out[b] = {"color": normal}
		return out

func bind(edit: TextEdit, answers: Node) -> void:
	question_edit = edit
	opens = answers
	rows_box = answers.get_node("Rows")
	question_edit.text_changed.connect(_on_question_changed)
	question_edit.text_set.connect(func (): if !busy && active: forget())
	question_edit.caret_changed.connect(func ():
		if active && question_edit.has_focus(): last_caret = caret_offset())
	question_edit.gui_input.connect(_on_question_input)
	rows_box.child_entered_tree.connect(_on_row_added)
	for row in rows_box.get_children(): hook_row(row)

# ------------------------------------------------------------------------------
# On / off
# ------------------------------------------------------------------------------
## Gap turned on: every answer becomes a blank. Answers already written in the question are
## linked where they are (in order); the others, empty ones included (Open always has one), are
## added at the end, before a closing full stop. Extra empty answers go.
func activate() -> void:
	if active: return
	snapshot = {"text": question_edit.text, "answers": opens.fetch()}
	active = true
	install_highlighter()
	gaps = []
	var text = question_edit.text
	var from = 0
	var live = rows_box.get_children().filter(func (row): return !row.is_queued_for_deletion())
	var any_filled = live.any(func (row): return !main(row).text.strip_edges().is_empty())
	var kept_empty = false
	for row in live:
		var answer = main(row).text.strip_edges()
		if answer.is_empty():
			if kept_empty || any_filled:
				row.queue_free()
				continue
			kept_empty = true
		var at = text.find(answer, from) if !answer.is_empty() else -1
		if at == -1:
			var end = text.rstrip(" ")
			var closing = ""
			if !end.is_empty() && end[end.length() - 1] in ".?!:":
				closing = end[end.length() - 1]
				end = end.substr(0, end.length() - 1).rstrip(" ")
			var spacer = " " if !end.is_empty() else ""
			at = end.length() + spacer.length()
			text = end + spacer + answer + closing
		gaps.append({"start": at, "end": at + answer.length(), "row": row, "pad": 0})
		from = at + answer.length()
	put_text(text, text.length())
	for k in gaps.size(): rewrite(k)
	untouched = true

## Gap turned off: if nothing was edited since it went on, back exactly as it was; otherwise
## the text stays as it reads (answers in place), unlinked.
func deactivate() -> void:
	if !active: return
	active = false
	var text = previous.replace(PAD, "")
	if untouched && !snapshot.is_empty():
		text = snapshot["text"]
		opens.replicate(snapshot["answers"])
	gaps = []
	busy = true
	question_edit.text = text
	busy = false
	question_edit.syntax_highlighter = old_highlighter
	untouched = false
	snapshot = {}

## Opening a saved Gap + Open question: its text has a token per blank; rows are its answers.
func load_template(template: String) -> void:
	active = true
	untouched = false
	snapshot = {}
	install_highlighter()
	gaps = []
	var rows = rows_box.get_children().filter(func (row): return !row.is_queued_for_deletion())
	var parts = template.split(Question.GAP_TOKEN)
	var text = ""
	for i in parts.size():
		text += parts[i]
		if i < parts.size() - 1 && i < rows.size():
			gaps.append({"start": text.length(), "end": text.length(), "row": rows[i], "pad": 0})
	put_text(text, text.length())
	for k in gaps.size(): rewrite(k)

## After saving: start over with no blanks (the editor clears its fields).
func forget() -> void:
	gaps = []
	previous = question_edit.text
	refresh_highlight()

func install_highlighter() -> void:
	if highlighter == null:
		highlighter = GapHighlighter.new()
		highlighter.link = self
	if question_edit.syntax_highlighter != highlighter:
		old_highlighter = question_edit.syntax_highlighter
		question_edit.syntax_highlighter = highlighter

# ------------------------------------------------------------------------------
# Saving
# ------------------------------------------------------------------------------
func template() -> String:
	var text = previous
	for k in range(gaps.size() - 1, -1, -1):
		text = text.substr(0, gaps[k]["start"]) + Question.GAP_TOKEN + text.substr(gaps[k]["end"])
	return text.replace(PAD, " ")

## The answers in blank order, in the same form the answer list saves them.
func answers() -> Array:
	return gaps.map(func (gap):
		return gap["row"].fetch_entry(opens.true_veracity) if opens.choice_mode else gap["row"].fetch())

# ------------------------------------------------------------------------------
# Text helpers
# ------------------------------------------------------------------------------
func main(row: Node) -> TextEdit:
	return row.get_node("Answer/Set/Text")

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

func put_text(text: String, caret: int) -> void:
	previous = text
	busy = true
	# A phone keyboard may be mid-word: drop that, or it types it in again on top of the new text.
	if question_edit.has_ime_text(): question_edit.cancel_ime()
	question_edit.text = text
	busy = false
	set_caret_offset(caret)
	refresh_highlight()
	sync_keyboard()

## The on-screen keyboard keeps its own copy of the text it's editing; after the text is
## rewritten here it must get the new one, or its next edit is applied to stale text.
func sync_keyboard() -> void:
	if !question_edit.has_focus() || !DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): return
	if !DisplayServer.virtual_keyboard_get_height() > 0: return
	var caret = caret_offset()
	DisplayServer.virtual_keyboard_show(question_edit.text, question_edit.get_global_rect(),
		DisplayServer.KEYBOARD_TYPE_MULTILINE, -1, caret, caret)

func refresh_highlight() -> void:
	if highlighter != null: highlighter.clear_highlighting_cache()
	question_edit.queue_redraw()

func gap_of_row(row: Node) -> int:
	for k in gaps.size():
		if gaps[k]["row"] == row: return k
	return -1

## What a blank shows: its answer (or a line if empty), centred in no-break spaces as wide as
## its longest accepted answer. Returns [text, spaces before].
func shown(gap: Dictionary) -> Array:
	var texts: Array = gap["row"].fetch()
	var answer = str(texts[0]).strip_edges() if !texts.is_empty() else ""
	if answer.is_empty(): answer = PLACEHOLDER
	var longest = answer.length()
	for alt in texts: longest = maxi(longest, str(alt).strip_edges().length())
	var room = longest - answer.length()
	var before = room / 2
	return [PAD.repeat(before) + answer + PAD.repeat(room - before), before]

## Blank k shows its answer again (after the answer or its alternatives changed).
func rewrite(k: int) -> void:
	if k < 0 || k >= gaps.size(): return
	var gap = gaps[k]
	var display = shown(gap)
	var text = previous
	var old = text.substr(gap["start"], gap["end"] - gap["start"])
	gap["pad"] = display[1]
	if old == display[0]: return
	var delta = display[0].length() - old.length()
	var caret = caret_offset()
	if caret >= gap["end"]: caret += delta
	text = text.substr(0, gap["start"]) + display[0] + text.substr(gap["end"])
	gap["end"] = gap["start"] + display[0].length()
	for other in gaps.slice(k + 1):
		other["start"] += delta
		other["end"] += delta
	put_text(text, caret)
	last_caret = caret

# ------------------------------------------------------------------------------
# Answer rows
# ------------------------------------------------------------------------------
func hook_row(row: Node) -> void:
	if row.has_meta("gap_hooked") || !row.has_node("Answer/Set/Text"): return
	row.set_meta("gap_hooked", true)
	var edit = main(row)
	edit.text_changed.connect(func ():
		if !active: return
		untouched = false
		rewrite(gap_of_row(row)))
	edit.focus_entered.connect(func ():
		focused_gap = gap_of_row(row)
		refresh_highlight())
	edit.focus_exited.connect(func ():
		focused_gap = -1
		refresh_highlight())
	row.delete_pressed.connect(func (_index):
		if !active: return
		untouched = false
		remove_gap(gap_of_row(row)))
	row.tree_exiting.connect(func (): if active: remove_gap(gap_of_row(row)))

## A new answer row: in Gap + Open it's a new blank at the question's caret.
func _on_row_added(row: Node) -> void:
	hook_row(row)
	if active: link_new_row.call_deferred(row)

func link_new_row(row: Node) -> void:
	if !active || !is_instance_valid(row) || gap_of_row(row) != -1: return
	untouched = false
	var text = previous
	var at = clampi(last_caret, 0, text.length())
	for gap in gaps:
		if gap["start"] < at && at < gap["end"]: at = gap["end"]
	var before = " " if at > 0 && text[at - 1] != " " else ""
	var after = " " if at < text.length() && !(text[at] in " .,;:!?") else ""
	var index = gaps.filter(func (gap): return gap["start"] < at).size()
	var gap = {"start": at + before.length(), "end": at + before.length(), "row": row, "pad": 0}
	var shift = before.length() + after.length()
	for other in gaps:
		if other["start"] >= at:
			other["start"] += shift
			other["end"] += shift
	gaps.insert(index, gap)
	rows_box.move_child(row, index)
	put_text(text.substr(0, at) + before + after + text.substr(at), gap["start"])
	rewrite(index)
	main(row).grab_focus()

## The answer was deleted: so is its blank (and a space next to it).
func remove_gap(k: int) -> void:
	if k < 0: return
	var gap = gaps[k]
	var text = previous
	var from = gap["start"]
	var to = gap["end"]
	if to < text.length() && text[to] == " ": to += 1
	elif from > 0 && text[from - 1] == " ": from -= 1
	gaps.remove_at(k)
	for other in gaps.slice(k):
		other["start"] -= to - from
		other["end"] -= to - from
	put_text(text.substr(0, from) + text.substr(to), from)

# ------------------------------------------------------------------------------
# Typing in the question
# ------------------------------------------------------------------------------
func _on_question_changed() -> void:
	if !active || busy: return
	var text = question_edit.text
	var old = previous
	var caret = caret_offset()
	# Anchor the change at the caret, so a letter equal to its neighbour is placed right.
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
	var rows_to_delete = whole.map(func (k): return gaps[k]["row"])
	for k in range(whole.size() - 1, -1, -1): gaps.remove_at(whole[k])
	for gap in gaps:
		if gap["start"] >= cut_to:
			gap["start"] += delta
			gap["end"] += delta
	previous = text
	untouched = false
	refresh_highlight()
	# Their answers go too (the blank is already out of the text).
	for row in rows_to_delete:
		if rows_box.get_child_count() > 1: row.queue_free()
		else: row.clean()

## A click on blue text goes to that answer, caret where it was clicked.
func _on_question_input(event: InputEvent) -> void:
	if !active || !(event is InputEventMouseButton && !event.pressed && event.button_index == MOUSE_BUTTON_LEFT): return
	var at = caret_offset()
	for k in gaps.size():
		# Right at a blank's start the caret is *before* it (where text can be typed, e.g. a
		# question that opens with a blank), not in it.
		if gaps[k]["start"] < at && at < gaps[k]["end"]:
			focus_answer.call_deferred(k, at - gaps[k]["start"] - gaps[k]["pad"])
			return

func focus_answer(k: int, column: int) -> void:
	if k >= gaps.size(): return
	var edit = main(gaps[k]["row"])
	edit.grab_focus()
	edit.set_caret_column(clampi(column, 0, edit.get_line(0).length()))

## Alternatives can change the blank's width: check now and then.
func _process(delta: float) -> void:
	if !active: return
	recheck += delta
	if recheck < 0.3: return
	recheck = 0.0
	for k in gaps.size():
		if !is_instance_valid(gaps[k]["row"]): continue
		rewrite(k)
