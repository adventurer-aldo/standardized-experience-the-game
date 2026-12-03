extends VBoxContainer

## Gap table (Table + Gap): the table is built from scratch. The student gets an empty grid,
## adds or removes rows and columns, and writes every cell, headings included.
## Grading:
## - Empty rows and columns (beyond the first row and column) are ignored, on both sides, so
##   leaving a blank line in between costs nothing.
## - The first row and column stay where they are. Past them, a run of rows the author left open
##   (every cell open, first column aside) may come in any order among themselves; same for
##   columns. A row or column with given (closed) cells is an anchor and must be in its place.
##   So a table made only of open rows is lenient on order, one with given cells is strict
##   (on order only: cells are compared like any answer, synonyms included).
## - Columns are paired first (by heading, then by resemblance), then rows (by whole row).

signal add_to_might(value: int)

const START_ROWS = 3
const START_COLUMNS = 3
const MAX_LINES = 12

var question: Question
## The author's table: expected[r][c] text, opened[r][c] whether it was an open cell.
var expected: Array = []
var opened: Array = []
var grid: GridContainer
## edits[r][c]: the LineEdit of each cell (rebuilt when the grid changes size).
var edits: Array = []
var row_count:= 0
var column_count:= 0
var buttons: Array = []
var solved:= false

func setup(with_question: Question) -> void:
	question = with_question
	var cols: Array = question.columns
	var rows = cols[0].size() if !cols.is_empty() else 0
	for r in rows:
		expected.push_back(range(cols.size()).map(func (c): return str(cols[c][r].get("text", "")).strip_edges()))
		opened.push_back(range(cols.size()).map(func (c): return bool(cols[c][r].get("is_open", false))))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	var bar = HBoxContainer.new()
	for spec in [["+ Row", 1, 0], ["− Row", -1, 0], ["+ Column", 0, 1], ["− Column", 0, -1]]:
		var button = AnswerCheck.make_button(spec[0])
		button.pressed.connect(func (): resize_grid(row_count + spec[1], column_count + spec[2]))
		bar.add_child(button)
		buttons.push_back(button)
	add_child(bar)
	grid = GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	add_child(grid)
	resize_grid(START_ROWS, START_COLUMNS)

## Rebuilds the grid at a new size, keeping what was written where it still fits.
func resize_grid(rows: int, columns: int) -> void:
	if solved: return
	rows = clampi(rows, 1, MAX_LINES)
	columns = clampi(columns, 1, MAX_LINES)
	var texts = written()
	for child in grid.get_children(): child.queue_free()
	row_count = rows
	column_count = columns
	grid.columns = columns
	edits = []
	for r in rows:
		var edit_row = []
		for c in columns:
			var box = PanelContainer.new()
			box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var heading = r == 0 || c == 0
			box.add_theme_stylebox_override("panel", AnswerCheck.box(Color(0.9, 0.92, 1, 0.5) if heading else Color(1, 1, 1, 0.2), Color(0.2, 0.2, 0.3, 0.7), 1, 0))
			var edit = AnswerCheck.make_line_edit()
			if r < texts.size() && c < texts[r].size(): edit.text = texts[r][c]
			edit.text_changed.connect(func (_t): add_to_might.emit(1))
			box.add_child(edit)
			grid.add_child(box)
			edit_row.push_back(edit)
		edits.push_back(edit_row)
	for button in buttons:
		button.disabled = false

func written() -> Array:
	return edits.map(func (row): return row.map(func (edit): return edit.text.strip_edges()))

## Worth: the length of everything the table holds (see AnswerCheck.text_weight).
func weight() -> float:
	var texts = []
	for row in expected: texts.append_array(row)
	return AnswerCheck.text_weight(texts)

func is_blank() -> bool:
	return written().all(func (row): return row.all(func (text): return text.is_empty()))

# ------------------------------------------------------------------------------
# Grading
# ------------------------------------------------------------------------------
## Indices of the rows (or columns, `transposed`) worth comparing: the first one always,
## the others only if some cell has text.
static func kept_lines(table: Array, transposed: bool) -> Array:
	var count = (table[0].size() if !table.is_empty() else 0) if transposed else table.size()
	return range(count).filter(func (i):
		if i == 0: return true
		if transposed: return table.any(func (row): return !str(row[i]).is_empty())
		return table[i].any(func (text): return !str(text).is_empty()))

## Groups of positions (in kept order) that may swap among themselves: runs of fully open lines
## after the first; everything else stands alone.
func swappable_groups(rows: Array, columns: Array, transposed: bool) -> Array:
	var lines = columns if transposed else rows
	var across = rows if transposed else columns
	var groups: Array = [[0]]
	var run: Array = []
	for k in range(1, lines.size()):
		var open = true
		for m in range(1, across.size()):
			var r = across[m] if transposed else lines[k]
			var c = lines[k] if transposed else across[m]
			if !opened[r][c]: open = false
		if open:
			run.push_back(k)
		else:
			if !run.is_empty(): groups.push_back(run)
			run = []
			groups.push_back([k])
	if !run.is_empty(): groups.push_back(run)
	return groups

func cell_right(written_text: String, expected_text: String) -> bool:
	if expected_text.is_empty(): return written_text.is_empty()
	return AnswerCheck.is_match(written_text, [expected_text], question.is_strict)

## Pairs written positions with expected positions group by group. `fits(i, j)` says whether
## written i is expected j; `score(i, j)` how alike they are. Returns written -> expected.
func pair_groups(groups: Array, written_count: int, fits: Callable, score: Callable) -> Dictionary:
	var out = {}
	for group in groups:
		var mine = group.filter(func (k): return k < written_count)
		var owner = AnswerCheck.assign(mine.size(), group.size(), func (i: int, j: int): return fits.call(mine[i], group[j]))
		var taken = {}
		for j in group.size():
			if owner[j] != -1:
				out[mine[owner[j]]] = group[j]
				taken[j] = true
		var loose_mine = range(mine.size()).filter(func (i): return !owner.has(i))
		var loose_theirs = range(group.size()).filter(func (j): return !taken.has(j))
		var extra = AnswerCheck.pair_leftovers(loose_mine, loose_theirs, func (i: int, j: int): return score.call(mine[i], group[j]))
		for i in extra: out[mine[i]] = group[extra[i]]
	return out

func solve() -> bool:
	solved = true
	for button in buttons: button.disabled = true
	var mine = written()
	var w_rows = kept_lines(mine, false)
	var w_cols = kept_lines(mine, true)
	var e_rows = kept_lines(expected, false)
	var e_cols = kept_lines(expected, true)
	if e_rows.is_empty() || e_cols.is_empty(): return false
	var at = func (table: Array, rows: Array, cols: Array, r: int, c: int) -> String:
		return str(table[rows[r]][cols[c]]) if r < rows.size() && c < cols.size() else ""

	# Columns, by heading first (row 0), else by how alike the whole column is.
	var heading_fits = func (i: int, j: int) -> bool:
		var want: String = at.call(expected, e_rows, e_cols, 0, j)
		return !want.is_empty() && cell_right(at.call(mine, w_rows, w_cols, 0, i), want)
	var column_alike = func (i: int, j: int) -> float:
		var total = 0.0
		for r in maxi(w_rows.size(), e_rows.size()):
			total += AnswerCheck.similarity(at.call(mine, w_rows, w_cols, r, i), at.call(expected, e_rows, e_cols, r, j))
		return total
	var col_of = pair_groups(swappable_groups(e_rows, e_cols, true), w_cols.size(), heading_fits, column_alike)
	# Rows, by the whole row (through the column pairing).
	var row_fits = func (i: int, j: int) -> bool:
		for c in col_of:
			if !cell_right(at.call(mine, w_rows, w_cols, i, c), at.call(expected, e_rows, e_cols, j, col_of[c])): return false
		return true
	var row_alike = func (i: int, j: int) -> float:
		var total = 0.0
		for c in col_of:
			total += AnswerCheck.similarity(at.call(mine, w_rows, w_cols, i, c), at.call(expected, e_rows, e_cols, j, col_of[c]))
		return total
	var row_of = pair_groups(swappable_groups(e_rows, e_cols, false), w_rows.size(), row_fits, row_alike)

	var all_right = w_rows.size() == e_rows.size() && w_cols.size() == e_cols.size()
	for r in row_count:
		for c in column_count:
			var edit: LineEdit = edits[r][c]
			var wr = w_rows.find(r)
			var wc = w_cols.find(c)
			if wr == -1 || wc == -1:
				edit.editable = false # An ignored empty line.
				edit.get_parent().modulate.a = 0.35
				continue
			if !row_of.has(wr) || !col_of.has(wc):
				all_right = false
				grade_cell(edit, mine[r][c], "", false) # Extra row or column.
				continue
			var want: String = at.call(expected, e_rows, e_cols, row_of[wr], col_of[wc])
			var right = cell_right(mine[r][c], want)
			if !right: all_right = false
			grade_cell(edit, mine[r][c], want, right)
	# What the table has that wasn't written at all.
	var used_rows = row_of.values()
	var used_cols = col_of.values()
	for j in e_rows.size():
		if !used_rows.has(j):
			add_missing("Missing row: ", range(e_cols.size()).map(func (c): return at.call(expected, e_rows, e_cols, j, c)))
	for j in e_cols.size():
		if !used_cols.has(j):
			add_missing("Missing column: ", range(e_rows.size()).map(func (r): return at.call(expected, e_rows, e_cols, r, j)))
	return all_right

func add_missing(prefix: String, texts: Array) -> void:
	var line = " | ".join(texts.map(func (t): return t if !str(t).is_empty() else "—"))
	add_child(AnswerCheck.make_rich("[color=#d90d0d]" + prefix + AnswerCheck.escape(line) + "[/color]", 26))

func grade_cell(edit: LineEdit, written_text: String, expected_text: String, right: bool) -> void:
	var box: PanelContainer = edit.get_parent()
	edit.queue_free()
	if right:
		box.add_child(AnswerCheck.make_rich(AnswerCheck.escape(written_text)))
		box.add_theme_stylebox_override("panel", AnswerCheck.box(Color(0.85, 1, 0.85, 0.4), AnswerCheck.RIGHT, 1, 0))
	else:
		box.add_child(AnswerCheck.make_rich(AnswerCheck.correction_bbcode(written_text, expected_text)))
		box.add_theme_stylebox_override("panel", AnswerCheck.box(Color(1, 0.88, 0.88, 0.4), AnswerCheck.WRONG, 1, 0))
