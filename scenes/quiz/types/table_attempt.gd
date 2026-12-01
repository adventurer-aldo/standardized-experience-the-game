extends GridContainer

## Table attempt: closed cells are printed, open cells are written in.
## Rows whose every cell is open ("fill the grid" rows) can be answered in any order;
## the same goes for fully open columns when there are no such rows.

signal add_to_might(value: int)

var question: Question
## cells[r][c] = {"text", "is_open"}
var cells: Array = []
## edits[r][c] = LineEdit for open cells, null otherwise
var edits: Array = []
var row_count:= 0
var column_count:= 0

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
	add_theme_constant_override("h_separation", 2)
	add_theme_constant_override("v_separation", 2)
	for r in row_count:
		var edit_row = []
		for c in column_count:
			var cell: Dictionary = cells[r][c]
			var box = PanelContainer.new()
			box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_theme_stylebox_override("panel", AnswerCheck.box(Color(1, 1, 1, 0.2), Color(0.2, 0.2, 0.3, 0.7), 1, 0))
			if cell.get("is_open", false):
				var edit = AnswerCheck.make_line_edit()
				edit.text_changed.connect(func (_t): add_to_might.emit(1))
				box.add_child(edit)
				edit_row.push_back(edit)
			else:
				var header = r == 0 || c == 0
				box.add_child(AnswerCheck.make_label(str(cell.get("text", "")), false, 20 if header else 18))
				edit_row.push_back(null)
			add_child(box)
		edits.push_back(edit_row)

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
	for r in row_count:
		for c in column_count:
			var edit: LineEdit = edits[r][c]
			if edit == null: continue
			var right = cell_right(written[r][c], expected[r][c])
			if !right: all_right = false
			grade_cell(edit, written[r][c], expected[r][c], right)
	return all_right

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

func grade_cell(edit: LineEdit, written_text: String, expected_text: String, right: bool) -> void:
	var box: PanelContainer = edit.get_parent()
	edit.queue_free()
	if right:
		box.add_child(AnswerCheck.make_rich(AnswerCheck.escape(written_text)))
		box.add_theme_stylebox_override("panel", AnswerCheck.box(Color(0.85, 1, 0.85, 0.4), AnswerCheck.RIGHT, 1, 0))
	else:
		box.add_child(AnswerCheck.make_rich(AnswerCheck.correction_bbcode(written_text.strip_edges(), expected_text)))
		box.add_theme_stylebox_override("panel", AnswerCheck.box(Color(1, 0.88, 0.88, 0.4), AnswerCheck.WRONG, 1, 0))
