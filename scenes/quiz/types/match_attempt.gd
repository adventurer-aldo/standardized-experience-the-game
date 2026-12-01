extends GridContainer

## Match attempt: column A fixed, column B shuffled. Each B can move up/down with its arrows
## or be dragged onto another slot. Right when every B sits beside its own A.

signal add_to_might(value: int)

var question: Question
var pairs: Array = []
## b_order[slot] = index into `pairs` of the B text currently shown in that slot.
var b_order: Array = []
var slots: Array = []
var solved:= false

class BSlot extends PanelContainer:
	var owner_widget
	var slot:= 0
	var text_label: Label

	func _get_drag_data(_at_position: Vector2):
		if owner_widget.solved: return null
		var preview = Label.new()
		preview.text = text_label.text
		preview.add_theme_color_override("font_color", Color.BLACK)
		preview.add_theme_stylebox_override("normal", AnswerCheck.box(Color(1, 0.9, 0.5, 0.9), Color(0.6, 0.45, 0)))
		set_drag_preview(preview)
		return {"match_slot": slot, "widget": owner_widget}

	func _can_drop_data(_at_position: Vector2, data) -> bool:
		return data is Dictionary && data.get("widget") == owner_widget && !owner_widget.solved

	func _drop_data(_at_position: Vector2, data) -> void:
		owner_widget.move_slot(data["match_slot"], slot)

func setup(with_question: Question) -> void:
	question = with_question
	var layout: Dictionary = {}
	for entry in question.formulated_variables:
		if entry is Dictionary && entry.has("pairs"): layout = entry
	if layout.is_empty(): layout = question.build_match_layout()
	pairs = layout["pairs"]
	b_order = Array(layout["b_order"]).map(func (i): return int(i))

	columns = 2
	add_theme_constant_override("h_separation", 12)
	add_theme_constant_override("v_separation", 6)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in pairs.size():
		var a_box = PanelContainer.new()
		a_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		a_box.add_theme_stylebox_override("panel", AnswerCheck.box(Color(1, 1, 1, 0.25), Color(0.3, 0.3, 0.4, 0.6)))
		a_box.add_child(AnswerCheck.make_label(pairs[i]["a_text"], false, 20))
		add_child(a_box)
		add_child(make_slot(i))
	refresh()

func make_slot(i: int) -> BSlot:
	var slot = BSlot.new()
	slot.owner_widget = self
	slot.slot = i
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.mouse_default_cursor_shape = Control.CURSOR_DRAG
	slot.tooltip_text = "Drag onto another row, or use the arrows."
	slot.add_theme_stylebox_override("panel", AnswerCheck.box(Color(1.0, 0.95, 0.75, 0.7), Color(0.6, 0.45, 0.0, 0.8)))
	var row = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	slot.add_child(row)
	slot.text_label = AnswerCheck.make_label("", false, 20)
	slot.text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(slot.text_label)
	var up = AnswerCheck.make_button("▲", "Move up")
	up.pressed.connect(func (): move_slot(slot.slot, slot.slot - 1))
	var down = AnswerCheck.make_button("▼", "Move down")
	down.pressed.connect(func (): move_slot(slot.slot, slot.slot + 1))
	up.disabled = i == 0
	down.disabled = i == pairs.size() - 1
	row.add_child(up)
	row.add_child(down)
	slots.push_back(slot)
	return slot

## Takes the B in slot `from` and puts it in slot `to`, shifting the ones between.
func move_slot(from: int, to: int) -> void:
	if solved || to < 0 || to >= b_order.size() || from == to: return
	var item = b_order.pop_at(from)
	b_order.insert(to, item)
	refresh()
	add_to_might.emit(3)

func refresh() -> void:
	for i in slots.size():
		slots[i].text_label.text = pairs[b_order[i]]["b_text"]

func solve() -> bool:
	solved = true
	var all_right = true
	for i in slots.size():
		var shown: String = pairs[b_order[i]]["b_text"]
		# Same text counts too, in case two rows share a B. No synonyms: B's are picked, not written.
		var target = AnswerCheck.comparable(shown, question.is_strict)
		var right = b_order[i] == i || pairs[i]["b"].any(func (alt): return AnswerCheck.comparable(str(alt), question.is_strict) == target)
		var row: HBoxContainer = slots[i].get_child(0)
		for button in row.get_children().filter(func (child): return child is Button): button.queue_free()
		slots[i].mouse_default_cursor_shape = Control.CURSOR_ARROW
		if right:
			slots[i].add_theme_stylebox_override("panel", AnswerCheck.box(Color(0.85, 1, 0.85, 0.6), AnswerCheck.RIGHT, 3))
		else:
			all_right = false
			slots[i].add_theme_stylebox_override("panel", AnswerCheck.box(Color(1, 0.88, 0.88, 0.6), AnswerCheck.WRONG, 3))
			slots[i].text_label.hide()
			row.add_child(AnswerCheck.make_rich(AnswerCheck.correction_bbcode(shown, pairs[i]["b_text"]), 28))
	return all_right
