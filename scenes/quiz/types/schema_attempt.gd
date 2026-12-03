extends VBoxContainer

## Schema attempt, on paper: the student draws the schema from a single box (PaperSchema),
## writing each box by hand and drawing the links between them. Links go one way, and any box
## may link to any other. Graded as a graph: each written box is paired with the answer box it
## fits (by text; boxes written wrong go to the one they most look like, and fit best by their
## links), then every link must be one of the answer's and every answer link must be there.
## Boxes left empty don't count, nor do their links.
## Corrections only touch what's wrong: a wrong box's text is struck out with the right one
## written beside it, a box that shouldn't be there is crossed out, a wrong link is crossed,
## and missing links and boxes are drawn in by the teacher, in red.

signal add_to_might(value: int)

var question: Question
var board: PaperSchema
## Answer boxes' accepted texts, and the answer's links as [from, to] indices.
var answer_texts: Array = []
var answer_edges: Array = []
## What the teacher's pen will do, in order (see solve()).
var steps: Array = []
## Answer box index -> the student's box paired with it.
var paired:= {}
var teacher: PenMarks

func setup(with_question: Question) -> void:
	question = with_question
	board = PaperSchema.new()
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.changed.connect(func (): add_to_might.emit(1))
	add_child(board)
	answer_texts = question.schema.map(func (entry): return Array(entry.get("texts", [""])) if entry is Dictionary else [""])
	answer_edges = SchemaBoard.edges_of(question.schema).filter(func (edge): return filled(edge[0]) && filled(edge[1]))

func filled(a: int) -> bool:
	return answer_texts[a].any(func (text): return !str(text).strip_edges().is_empty())

func text_of(node) -> String:
	return node.field.text.strip_edges()

## Worth: the length of the boxes' shortest texts (see AnswerCheck.text_weight).
func weight() -> float:
	return AnswerCheck.text_weight(answer_texts.map(AnswerCheck.shortest))

## Nothing written in any box.
func is_blank() -> bool:
	return board.nodes.all(func (node): return text_of(node).is_empty())

func get_attempt() -> Array:
	var res = []
	for node in board.nodes:
		if text_of(node).is_empty(): continue
		var targets = board.children_of(node).map(text_of).filter(func (text): return !text.is_empty())
		res.push_back(text_of(node) + ((" → " + ", ".join(PackedStringArray(targets))) if !targets.is_empty() else ""))
	return res

func solve() -> bool:
	board.editable = false
	steps = []
	paired = {}
	var written: Array = board.nodes.filter(func (node): return !text_of(node).is_empty())
	var answers: Array = range(answer_texts.size()).filter(filled)
	if answers.is_empty(): return false
	var edges: Array = []
	for i in written.size():
		for target in board.children_of(written[i]):
			var k = written.find(target)
			if k >= 0: edges.push_back([i, k])

	# Pair written boxes with answer boxes: first by text, then the rest by resemblance and links.
	var owner = AnswerCheck.assign(written.size(), answers.size(), func (i: int, j: int):
		return AnswerCheck.is_match(text_of(written[i]), answer_texts[answers[j]], question.is_strict))
	var pair_of = {}
	for j in answers.size():
		if owner[j] != -1: pair_of[owner[j]] = answers[j]
	var loose_written = range(written.size()).filter(func (i): return !pair_of.has(i))
	var loose_answers = answers.filter(func (a): return !pair_of.values().has(a))
	pair_of.merge(AnswerCheck.pair_leftovers(loose_written, loose_answers, func (i: int, a: int):
		var text = text_of(written[i])
		var score = AnswerCheck.similarity(text, AnswerCheck.closest_alt(text, answer_texts[a]))
		for edge in edges:
			if edge[0] == i && pair_of.has(edge[1]) && answer_edges.has([a, pair_of[edge[1]]]): score += 0.25
			if edge[1] == i && pair_of.has(edge[0]) && answer_edges.has([pair_of[edge[0]], a]): score += 0.25
		return score))

	for i in written.size():
		if !pair_of.has(i):
			steps.append({"kind": "extra", "node": written[i]})
			continue
		var a: int = pair_of[i]
		paired[a] = written[i]
		if !AnswerCheck.is_match(text_of(written[i]), answer_texts[a], question.is_strict):
			steps.append({"kind": "wrong", "node": written[i], "text": AnswerCheck.closest_alt(text_of(written[i]), answer_texts[a])})
	for edge in edges:
		# Lines from or to a crossed-out box go with it.
		if !pair_of.has(edge[0]) || !pair_of.has(edge[1]): continue
		if !answer_edges.has([pair_of[edge[0]], pair_of[edge[1]]]):
			steps.append({"kind": "wrong_link", "from": written[edge[0]], "to": written[edge[1]]})
	# Missing boxes, each placed next to one it links with (already there or drawn before it).
	var missing = answers.filter(func (a): return !paired.has(a))
	var placed = paired.keys()
	while !missing.is_empty():
		var next = missing[0]
		for a in missing:
			if answer_edges.any(func (edge): return (edge[0] == a && placed.has(edge[1])) || (edge[1] == a && placed.has(edge[0]))):
				next = a
				break
		var near = -1
		for edge in answer_edges:
			if edge[0] == next && placed.has(edge[1]): near = edge[1]
			if edge[1] == next && placed.has(edge[0]): near = edge[0]
		steps.append({"kind": "missing", "answer": next, "near": near, "text": str(answer_texts[next][0])})
		missing.erase(next)
		placed.append(next)
	for edge in answer_edges:
		var drawn = paired.has(edge[0]) && paired.has(edge[1]) && board.children_of(paired[edge[0]]).has(paired[edge[1]])
		if !drawn: steps.append({"kind": "missing_link", "from": edge[0], "to": edge[1]})
	return steps.is_empty()

# ------------------------------------------------------------------------------
# The teacher's pen
# ------------------------------------------------------------------------------
func play_marks() -> void:
	if teacher == null: teacher = PenMarks.attach(board)
	teacher.move_to_front()
	for step in steps:
		match step["kind"]:
			"wrong":
				await correct_wrong(step)
			"extra":
				var node = step["node"]
				await teacher.cross(node.center, clampf(minf(node.size.x, node.size.y) * 0.8, 26.0, 60.0))
			"wrong_link":
				var ends = SchemaBoard.link_ends(rect_of(step["from"]), rect_of(step["to"]), step["to"].links.has(step["from"]))
				if !ends.is_empty(): await teacher.cross(ends[0].lerp(ends[1], 0.5), 20.0)
			"missing":
				await draw_missing(step)
			"missing_link":
				var from = answer_rect(step["from"])
				var to = answer_rect(step["to"])
				if from.has_area() && to.has_area():
					await teacher.play(PaperSchema.link_strokes(from, to, randi(), answer_edges.has([step["to"], step["from"]])),
						PenMarks.RED, PaperSchema.INK_WIDTH)

func rect_of(node) -> Rect2:
	return Rect2(node.position, node.size)

## Where answer box `a` is on the paper: the student's box paired with it, or the teacher's.
func answer_rect(a: int) -> Rect2:
	if a < 0: return Rect2()
	if paired.has(a): return rect_of(paired[a])
	for step in steps:
		if step["kind"] == "missing" && step["answer"] == a: return step.get("rect", Rect2())
	return Rect2()

func write_px() -> float:
	return Handwriting.BASE_PX * PaperSchema.FONT_SIZE / Handwriting.BASE_FONT_SIZE * 0.9

## Struck out in its box, the right text written beside it.
func correct_wrong(step: Dictionary) -> void:
	var node = step["node"]
	var hand: Handwriting = node.field.hand
	var lift = Vector2(0, -4.5 * hand.px)
	for segment in hand.line_segments(0):
		await hand.marks.strike(segment[0] + lift - Vector2(3, 0), segment[1] + lift + Vector2(3, 0))
	var text: String = step["text"]
	if text.is_empty(): return
	var px = write_px()
	var text_size = Vector2(Hershey.text_width(text, px) + 8.0, Hershey.ROW_UNITS * px)
	# Beside the box, where no line comes in or goes out (usually).
	var center = board.find_free_center(node.center + Vector2(node.size.x / 2.0 + text_size.x / 2.0 + PaperSchema.MARGIN + 2.0, 0), text_size)
	var rect = Rect2(center - text_size / 2.0, text_size)
	reserve(rect)
	await teacher.write(text, Vector2(rect.position.x + 4.0, rect.position.y + Hershey.BASELINE_FROM_TOP * px), px)

## A red box with the text in it, near a box it links with (its line comes after).
func draw_missing(step: Dictionary) -> void:
	var px = write_px()
	var pad = Vector2(10, 6) * PaperSchema.K
	var box_size = Vector2(maxf(Hershey.text_width(step["text"], px), 40.0 * PaperSchema.K), Hershey.ROW_UNITS * px) + pad * 2.0
	var near: Rect2 = answer_rect(step["near"])
	var desired: Vector2
	if near.has_area():
		desired = near.get_center() + Vector2(0, near.size.y / 2.0 + 50.0 * PaperSchema.K + box_size.y / 2.0)
	else:
		desired = Vector2(board.size.x / 2.0, board.custom_minimum_size.y)
	var center = board.find_free_center(desired, box_size + Vector2.ONE * PaperSchema.MARGIN)
	var rect = Rect2(center - box_size / 2.0, box_size)
	step["rect"] = rect
	reserve(rect)
	await teacher.play([PaperSchema.rough_box(rect.grow(-2.0), randi())], PenMarks.RED, PaperSchema.INK_WIDTH)
	await teacher.write(step["text"], rect.position + Vector2(pad.x, pad.y + Hershey.BASELINE_FROM_TOP * px), px)

func reserve(rect: Rect2) -> void:
	board.reserved.append(rect.grow(PaperSchema.MARGIN / 2.0))
	board.grow_to_fit()
