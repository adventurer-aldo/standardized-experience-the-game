extends VBoxContainer

## Schema attempt: build the mindmap from a single node. Graded as a path: the root must be
## the answer's root, and each node's links must be that answer node's links (siblings in any
## order). A wrong node turns red with the right text beside it; missing nodes appear dashed.

signal add_to_might(value: int)

var question: Question
var board: SchemaBoard
## [{"texts": Array, "children": Array[int]}], index 0 is the root.
var answer_nodes: Array = []

func setup(with_question: Question) -> void:
	question = with_question
	add_child(AnswerCheck.make_label("Use a node's corner + to link a new node from it.", false, 14, Color(0.25, 0.25, 0.3)))
	board = SchemaBoard.new()
	board.hand_font = true
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.changed.connect(func (): add_to_might.emit(1))
	add_child(board)
	build_answer_tree()

func build_answer_tree() -> void:
	answer_nodes = question.schema.map(func (entry): return {"texts": Array(entry.get("texts", [""])), "children": []})
	for i in question.schema.size():
		var parent = int(question.schema[i].get("parent", -1))
		if parent >= 0 && parent < answer_nodes.size() && parent != i:
			answer_nodes[parent]["children"].push_back(i)
	for node in answer_nodes:
		node["children"] = node["children"].filter(func (j): return !answer_blank(j))

func answer_blank(i: int) -> bool:
	var node = answer_nodes[i]
	if node["texts"].any(func (text): return !str(text).strip_edges().is_empty()): return false
	return node["children"].all(answer_blank)

func written_blank(node) -> bool:
	if !node.main_edit.text.strip_edges().is_empty(): return false
	return board.children_of(node).all(written_blank)

## The mindmap is as it started: no node has any text.
func is_blank() -> bool:
	var root = board.get_root()
	return root == null || written_blank(root)

func solve() -> bool:
	board.editable = false
	var root = board.get_root()
	if root == null || answer_nodes.is_empty(): return false
	return compare(root, 0)

func compare(node, answer_index: int) -> bool:
	var ok = true
	var written: String = node.main_edit.text.strip_edges()
	var alts: Array = answer_nodes[answer_index]["texts"]
	if AnswerCheck.is_match(written, alts, question.is_strict):
		node.set_status(SchemaBoard.Status.RIGHT)
	else:
		ok = false
		node.set_status(SchemaBoard.Status.WRONG)
		board.add_ghost(AnswerCheck.closest_alt(written, alts), node, null)

	var kids: Array = board.children_of(node).filter(func (kid): return !written_blank(kid))
	var answer_kids: Array = answer_nodes[answer_index]["children"]
	var answer_owner = AnswerCheck.assign(kids.size(), answer_kids.size(), func (i: int, j: int):
		return AnswerCheck.is_match(kids[i].main_edit.text, answer_nodes[answer_kids[j]]["texts"], question.is_strict))
	var pair_of = {}
	for j in answer_kids.size():
		if answer_owner[j] != -1: pair_of[answer_owner[j]] = j
	var loose_kids = range(kids.size()).filter(func (i): return !pair_of.has(i))
	var loose_answers = range(answer_kids.size()).filter(func (j): return answer_owner[j] == -1)
	# Wrongly written nodes get compared with the answer node they most look like.
	pair_of.merge(AnswerCheck.pair_leftovers(loose_kids, loose_answers, func (i: int, j: int):
		var text: String = kids[i].main_edit.text
		return AnswerCheck.similarity(text, AnswerCheck.closest_alt(text, answer_nodes[answer_kids[j]]["texts"]))))

	for i in kids.size():
		if pair_of.has(i):
			ok = compare(kids[i], answer_kids[pair_of[i]]) && ok
		else:
			ok = false
			mark_extra(kids[i])
	var used = pair_of.values()
	for j in answer_kids.size():
		if !used.has(j):
			ok = false
			add_missing(answer_kids[j], node)
	return ok

func mark_extra(node) -> void:
	node.set_status(SchemaBoard.Status.WRONG)
	for kid in board.children_of(node):
		if !written_blank(kid): mark_extra(kid)

func add_missing(answer_index: int, from) -> void:
	var texts: Array = answer_nodes[answer_index]["texts"]
	var ghost = board.add_ghost(str(texts[0]) if !texts.is_empty() else "", null, from)
	for kid in answer_nodes[answer_index]["children"]:
		add_missing(kid, ghost)
