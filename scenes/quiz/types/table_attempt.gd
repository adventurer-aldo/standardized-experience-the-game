extends GridContainer

## Table attempt: a ruled table as in a document (dark borders, the outer ones heavier, headings
## in bold on grey); closed cells are printed, open cells are written in by hand (or typed,
## with Legacy typing). Enter goes to the next open cell.
## Rows whose every cell is open ("fill the grid" rows) can be answered in any order;
## the same goes for fully open columns when there are no such rows.
## Corrections as on open answers: a wrong cell is struck out and the right text written under
## it in red, in the cell. Every open cell then gets its own tick or cross and, with Unit off,
## the points it gave: each open cell is an equal share of the question. With Unit on the
## question is graded as one whole (every cell right, or wrong).

signal add_to_might(value: int)

var question: Question
## cells[r][c] = {"text", "is_open"}
var cells: Array = []
## edits[r][c] = the open cell's field (HandField, or LineEdit with Legacy typing), null otherwise
var edits: Array = []
var row_count:= 0
var column_count:= 0
## Every open cell once solved, in reading order: [{"box", "edit", "written", "expected", "right"}].
var graded_cells: Array = []
## Negative grading (set by the attempt): a wrong cell (not an empty one) takes its share off.
var negative:= false
## What the question is worth while being corrected (set by the attempt); -1 if unknown.
var points:= -1.0
const BOLD_FONT = preload("res://fonts/timesbd.ttf")
const BORDER = Color(0.08, 0.08, 0.12)
static var INNER:= 2 if !UI.IOS else 3
static var OUTER:= 3 if !UI.IOS else 4
static var FONT_SIZE:= 30 if UI.IOS else 22

func setup(with_question: Question) -> void:
	question = with_question
	var cols: Array = []
	for entry in question.formulated_variables:
		if entry is Dictionary && entry.has("table"): cols = entry["table"]
	if cols.is_empty(): cols = question.build_table_layout()
	column_count = cols.size()
	row_count = cols[0].size() if column_count > 0 else 0
	for r in row_count:
		cells.push_back(range(column_count).map(func (c): return cols[c][r]))

	columns = maxi(column_count, 1)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("h_separation", 0)
	add_theme_constant_override("v_separation", 0)
	var open_cells: Array = []
	for r in row_count:
		var edit_row = []
		for c in column_count:
			var cell: Dictionary = cells[r][c]
			var box = PanelContainer.new()
			box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var header = (r == 0 || c == 0) && !cell.get("is_open", false)
			box.add_theme_stylebox_override("panel", cell_style(r, c, header))
			if cell.get("is_open", false):
				var edit: Control
				if Main.data.handwriting():
					var field = HandField.make(FONT_SIZE)
					# As wide as the cell, whatever is written: long text wraps onto more rows.
					field.min_width = 40.0
					field.max_width = 40.0
					field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					field.text_changed.connect(func (): add_to_might.emit(1))
					field.submitted.connect(next_cell.bind(field))
					edit = field
				else:
					var line_edit = AnswerCheck.make_line_edit()
					line_edit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
					line_edit.text_changed.connect(func (_t): add_to_might.emit(1))
					line_edit.text_submitted.connect(func (_t): next_cell(line_edit))
					edit = line_edit
				box.add_child(edit)
				edit_row.push_back(edit)
				open_cells.push_back(edit)
			else:
				var label = AnswerCheck.make_label(str(cell.get("text", "")), false, int((20 if header else 18) * UI.TYPE_SCALE * (0.85 if UI.IOS else 1.0)))
				if header: label.add_theme_font_override("font", BOLD_FONT)
				label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				label.size_flags_vertical = Control.SIZE_FILL
				box.add_child(label)
				edit_row.push_back(null)
			add_child(box)
		edits.push_back(edit_row)
	set_meta("open_cells", open_cells)

## Document-table borders: each cell draws its right and bottom rule (the first row and
## column also their top and left), so inner rules are single; the outside is heavier.
func cell_style(r: int, c: int, header: bool) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.92, 0.92, 0.93) if header else Color(1, 1, 1)
	style.border_color = BORDER
	style.border_width_left = OUTER if c == 0 else 0
	style.border_width_top = OUTER if r == 0 else 0
	style.border_width_right = OUTER if c == column_count - 1 else INNER
	style.border_width_bottom = OUTER if r == row_count - 1 else (OUTER if r == 0 else INNER)
	style.content_margin_left = 8 + style.border_width_left
	style.content_margin_right = 8 + style.border_width_right
	style.content_margin_top = 5 + style.border_width_top
	style.content_margin_bottom = 5 + style.border_width_bottom
	return style

## Enter in a cell moves on to the next open one.
func next_cell(from: Control) -> void:
	var open_cells: Array = get_meta("open_cells", [])
	var at = open_cells.find(from)
	if at >= 0 && at + 1 < open_cells.size(): open_cells[at + 1].grab_focus()
	else: from.release_focus()

## Worth: the length of what the open cells hold (see AnswerCheck.text_weight).
func weight() -> float:
	var texts = []
	for r in row_count:
		for c in column_count:
			if cells[r][c].get("is_open", false): texts.push_back(str(cells[r][c].get("text", "")))
	return AnswerCheck.text_weight(texts)

func is_line_open(r_or_c: int, transposed: bool) -> bool:
	var count = row_count if transposed else column_count
	for k in count:
		var cell = cells[k][r_or_c] if transposed else cells[r_or_c][k]
		if !cell.get("is_open", false): return false
	return true

func cell_right(written: String, expected: String) -> bool:
	if expected.strip_edges().is_empty(): return written.strip_edges().is_empty()
	return AnswerCheck.is_match(written, [expected], question.is_strict)

## No open cell was written in.
func is_blank() -> bool:
	for row in edits:
		for edit in row:
			if edit != null && !edit.text.strip_edges().is_empty(): return false
	return true

func solve() -> bool:
	# expected[r][c]: what each open cell is graded against (may come from another free row).
	var expected: Array = cells.map(func (row): return row.map(func (cell): return str(cell.get("text", ""))))
	var written: Array = edits.map(func (row): return row.map(func (edit): return edit.text if edit != null else ""))

	var free_rows = range(row_count).filter(func (r): return is_line_open(r, false))
	var free_columns = range(column_count).filter(func (c): return is_line_open(c, true))
	if free_rows.size() >= 2:
		regroup(free_rows, false, written, expected)
	elif free_columns.size() >= 2:
		regroup(free_columns, true, written, expected)

	var all_right = true
	graded_cells = []
	for r in row_count:
		for c in column_count:
			var edit: Control = edits[r][c]
			if edit == null: continue
			var right = cell_right(written[r][c], expected[r][c])
			if !right: all_right = false
			graded_cells.push_back({"box": edit.get_parent(), "edit": edit, "right": right,
				"written": written[r][c].strip_edges(), "expected": expected[r][c]})
			grade_cell(edit, written[r][c], expected[r][c], right)
	return all_right

## Unit off: each open cell is corrected and scored on its own.
func is_itemized() -> bool:
	return question.is_itemized()

## Itemized: each open cell's share (see cell_fraction). Unit: all or nothing.
func score_fraction(negative_grading: bool) -> float:
	if graded_cells.is_empty() || !is_itemized():
		if !graded_cells.is_empty() && graded_cells.all(func (cell): return cell["right"]): return 1.0
		return -1.0 if negative_grading && !is_blank() else 0.0
	var total = 0.0
	for cell in graded_cells: total += cell_fraction(cell, negative_grading)
	return total / graded_cells.size()

## One cell: 1 if right; -1 if wrong (something written) with negative grading; else 0.
func cell_fraction(cell: Dictionary, negative_grading: bool) -> float:
	if cell["right"]: return 1.0
	return -1.0 if negative_grading && !cell["written"].is_empty() else 0.0

## Free lines may be written in any order: find which answer line each written line is,
## then grade every cell against that line.
func regroup(lines: Array, transposed: bool, written: Array, expected: Array) -> void:
	var span = row_count if transposed else column_count
	var at = func (grid: Array, line: int, k: int): return grid[k][line] if transposed else grid[line][k]
	var line_matches = func (i: int, j: int) -> bool:
		for k in span:
			if !cell_right(at.call(written, lines[i], k), at.call(expected, lines[j], k)): return false
		return true
	var answer_owner = AnswerCheck.assign(lines.size(), lines.size(), line_matches)
	var leftovers_written = range(lines.size()).filter(func (i): return !answer_owner.has(i))
	var leftovers_answers = range(lines.size()).filter(func (j): return answer_owner[j] == -1)
	var score = func (i: int, j: int) -> float:
		var total = 0.0
		for k in span: total += AnswerCheck.similarity(at.call(written, lines[i], k), at.call(expected, lines[j], k))
		return total
	var extra = AnswerCheck.pair_leftovers(leftovers_written, leftovers_answers, score)
	var line_of = {}
	for j in lines.size():
		if answer_owner[j] != -1: line_of[answer_owner[j]] = j
	line_of.merge(extra)

	var original: Array = expected.duplicate(true)
	for i in line_of:
		for k in span:
			var value = at.call(original, lines[line_of[i]], k)
			if transposed: expected[k][lines[i]] = value
			else: expected[lines[i]][k] = value

func grade_cell(edit: Control, written_text: String, expected_text: String, right: bool) -> void:
	if edit is HandField:
		edit.editable = false
		edit.release_focus()
		return
	# Legacy typing: the typed text gives way to the open answers' correction line.
	var box: PanelContainer = edit.get_parent()
	edit.queue_free()
	if right: box.add_child(AnswerCheck.make_rich(AnswerCheck.escape(written_text)))
	else: box.add_child(AnswerCheck.make_rich(AnswerCheck.correction_bbcode(written_text.strip_edges(), expected_text)))

## The teacher's pen, cell by cell, as on open answers: what's wrong is struck out, and the
## right text written under it in red; then the cell's tick or cross (and its points).
func play_marks() -> void:
	for cell in graded_cells:
		if !cell["right"] && cell["edit"] is HandField: await correct_written(cell)
		await mark_cell(cell)

## A wrong handwritten cell: struck out, the right text written under it.
func correct_written(cell: Dictionary) -> void:
	var field: HandField = cell["edit"]
	var hand: Handwriting = field.hand
	var lift = Vector2(0, -4.5 * hand.px)
	if !cell["written"].is_empty():
		for segment in hand.line_segments(0):
			await hand.marks.strike(segment[0] + lift + Vector2(-3, 0), segment[1] + lift + Vector2(3, 0))
	var expected: String = cell["expected"]
	if expected.strip_edges().is_empty(): return
	var write_px = hand.px * 0.9
	var lines = Hershey.wrap(expected, write_px, maxf(hand.right_edge() - hand.margin(SIDE_LEFT) - 6.0, 30.0))
	var spots = hand.reserve_rows(lines.size())
	await get_tree().process_frame
	for k in lines.size():
		await hand.marks.write(lines[k], spots[k] + Vector2(2, 0), write_px)

## The cell's tick or cross at its right edge, then (itemized, worth known) the points it gave,
## small, just before it. The pen sits over the cell (corrections may have grown it).
func mark_cell(cell: Dictionary) -> void:
	var box: PanelContainer = cell["box"]
	if !cell.has("pen"):
		cell["pen"] = PenMarks.attach(box)
		await get_tree().process_frame
	var pen: PenMarks = cell["pen"]
	var at = Vector2(pen.size.x - 10, minf(pen.size.y * 0.5, 22.0))
	if cell["right"]: await pen.tick(at + Vector2(-4, 6), 20.0)
	else: await pen.cross(at, 16.0)
	if !is_itemized() || points < 0.0: return
	var share = points / maxf(graded_cells.size(), 1.0) * cell_fraction(cell, negative)
	var text = PenMarks.points_text(share)
	var px = 0.8
	await pen.write(text, Vector2(pen.size.x - PenMarks.text_width(text, px) - 30, at.y + 6), px)
