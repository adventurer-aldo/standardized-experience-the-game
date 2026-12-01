extends VBoxContainer

## Label attempt: click the image to drop a numbered pointer, then write what is there.
## Delete mode: click a pointer once (it blinks), again to erase it. Clean erases all (asks first).
## Grading: each pointer is checked in order. An area takes one click and then goes away
## (unless its label accepts every click), so overlapping areas each need their own pointer.
## After grading, every area gets a lettered marker; clicking it flashes the whole area.

signal add_to_might(value: int)

enum Mode { ADD, DELETE }
const AREA_ID_OFFSET = 1000

var question: Question
var labels: Array = []
var canvas: LabelCanvas
var rows_box: VBoxContainer
var add_button: Button
var delete_button: Button
var clean_button: Button
var mode:= Mode.ADD
## [{"id": int, "point": Vector2, "edit": LineEdit, "row": HBoxContainer, "badge": Label, "area": int}]
var pointers: Array = []
var next_id:= 0
var armed:= -1
var clean_armed:= false
var solved:= false

func setup(with_question: Question) -> void:
	question = with_question
	labels = question.labels.filter(func (entry): return entry is Dictionary)
	add_theme_constant_override("separation", 6)

	canvas = LabelCanvas.new()
	canvas.custom_minimum_size = Vector2(0, 320)
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.mouse_default_cursor_shape = Control.CURSOR_CROSS
	canvas.texture = question.get_label_texture()
	canvas.areas = labels.map(func (entry): return {
		"polygons": LabelCanvas.deserialize_polygons(entry.get("polygons", [])),
		"color": Color(0, 0, 0, 0), "visible": false
	})
	canvas.canvas_pressed.connect(_on_canvas_pressed)
	canvas.marker_pressed.connect(_on_marker_pressed)
	add_child(canvas)

	var buttons = HBoxContainer.new()
	var group = ButtonGroup.new()
	add_button = AnswerCheck.make_button("+ Add", "Click the image to place a pointer.")
	delete_button = AnswerCheck.make_button("− Delete", "Click a pointer, then click it again to erase it.")
	for button in [add_button, delete_button]:
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	add_button.button_pressed = true
	add_button.pressed.connect(set_mode.bind(Mode.ADD))
	delete_button.pressed.connect(set_mode.bind(Mode.DELETE))
	clean_button = AnswerCheck.make_button("Clean", "Erase every pointer.")
	clean_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clean_button.pressed.connect(_on_clean_pressed)
	buttons.add_child(clean_button)
	add_child(buttons)

	rows_box = VBoxContainer.new()
	add_child(rows_box)

func set_mode(to: Mode) -> void:
	mode = to
	disarm()
	canvas.mouse_default_cursor_shape = Control.CURSOR_CROSS if to == Mode.ADD else Control.CURSOR_POINTING_HAND

func _on_canvas_pressed(point: Vector2) -> void:
	if solved: return
	if mode == Mode.ADD: add_pointer(point)
	else: disarm()

func _on_marker_pressed(id: int) -> void:
	if solved:
		var area = id - AREA_ID_OFFSET if id >= AREA_ID_OFFSET else pointer_by_id(id).get("area", -1)
		if area >= 0: canvas.flash_area(area)
		return
	if mode == Mode.DELETE:
		if armed == id: remove_pointer(id)
		else: arm(id)
	else:
		var pointer = pointer_by_id(id)
		if !pointer.is_empty(): pointer["edit"].grab_focus()

func add_pointer(point: Vector2) -> void:
	var id = next_id
	next_id += 1
	canvas.add_marker(id, point, str(pointers.size() + 1))
	var row = HBoxContainer.new()
	var badge = AnswerCheck.make_label(str(pointers.size() + 1), false, 18)
	badge.custom_minimum_size = Vector2(30, 0)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(badge)
	var edit = AnswerCheck.make_line_edit("What is here?")
	edit.text_changed.connect(func (_t): add_to_might.emit(1))
	row.add_child(edit)
	rows_box.add_child(row)
	pointers.push_back({"id": id, "point": point, "edit": edit, "row": row, "badge": badge, "area": -1})
	edit.call_deferred("grab_focus")
	add_to_might.emit(2)

func pointer_by_id(id: int) -> Dictionary:
	for pointer in pointers:
		if pointer["id"] == id: return pointer
	return {}

func arm(id: int) -> void:
	disarm()
	armed = id
	canvas.set_blink(id, true)
	var pointer = pointer_by_id(id)
	if !pointer.is_empty(): pointer["badge"].add_theme_color_override("font_color", AnswerCheck.WRONG)

func disarm() -> void:
	if armed == -1: return
	var pointer = pointer_by_id(armed)
	if !pointer.is_empty(): pointer["badge"].add_theme_color_override("font_color", Color.BLACK)
	armed = -1
	canvas.set_blink(-1, false)

func remove_pointer(id: int) -> void:
	disarm()
	var pointer = pointer_by_id(id)
	if pointer.is_empty(): return
	pointer["row"].queue_free()
	pointers.erase(pointer)
	canvas.markers = canvas.markers.filter(func (marker): return marker["id"] != id)
	renumber()

func renumber() -> void:
	for i in pointers.size():
		pointers[i]["badge"].text = str(i + 1)
		var marker = canvas.get_marker(pointers[i]["id"])
		if !marker.is_empty(): marker["text"] = str(i + 1)
	canvas.queue_redraw()

func _on_clean_pressed() -> void:
	if solved: return
	if !clean_armed:
		clean_armed = true
		clean_button.text = "Sure? Click again"
		get_tree().create_timer(2.5).timeout.connect(func ():
			if is_instance_valid(clean_button):
				clean_armed = false
				clean_button.text = "Clean")
		return
	clean_armed = false
	clean_button.text = "Clean"
	disarm()
	for pointer in pointers: pointer["row"].queue_free()
	pointers.clear()
	canvas.markers.clear()
	canvas.queue_redraw()

# ------------------------------------------------------------------------------
# Correction
# ------------------------------------------------------------------------------
func area_letter(index: int) -> String:
	var letters = ""
	index += 1
	while index > 0:
		index -= 1
		letters = char(65 + index % 26) + letters
		index /= 26
	return letters

## No pointer, or none with anything written.
func is_blank() -> bool:
	return pointers.all(func (pointer): return pointer["edit"].text.strip_edges().is_empty())

func solve() -> bool:
	solved = true
	disarm()
	for button in [add_button, delete_button, clean_button]: button.disabled = true
	var consumed = {}
	var answered = {}
	var all_right = true
	for pointer in pointers:
		var written: String = pointer["edit"].text.strip_edges()
		var candidates = range(labels.size()).filter(func (i):
			return canvas.area_has_point(i, pointer["point"]) && (labels[i].get("repeatable", false) || !consumed.has(i)))
		var right = false
		var expected = ""
		if !candidates.is_empty():
			var fitting = candidates.filter(func (i): return AnswerCheck.is_match(written, Array(labels[i].get("texts", [])), question.is_strict))
			# Overlaps: prefer the area this answer fits, else the one drawn last (on top).
			var chosen: int = fitting[0] if !fitting.is_empty() else candidates.back()
			if !labels[chosen].get("repeatable", false): consumed[chosen] = true
			pointer["area"] = chosen
			right = !fitting.is_empty()
			if right: answered[chosen] = true
			expected = AnswerCheck.closest_alt(written, Array(labels[chosen].get("texts", [""])))
		if !right: all_right = false
		grade_row(pointer, written, expected, right)

	# Lettered marker per area, placed clear of every other marker.
	for i in labels.size():
		var spot = canvas.random_point_in_area(i, canvas.marker_pixels())
		canvas.add_marker(AREA_ID_OFFSET + i, canvas.to_norm(spot), area_letter(i),
			Color(0.55, 0.85, 1.0) if answered.has(i) else Color(1, 0.55, 0.55))

	var missed = range(labels.size()).filter(func (i): return !answered.has(i))
	if !missed.is_empty():
		all_right = false
		for i in missed:
			var texts = Array(labels[i].get("texts", [""]))
			rows_box.add_child(AnswerCheck.make_rich("[color=#d90d0d]" + area_letter(i) + ". "
				+ AnswerCheck.escape(str(texts[0]) if !texts.is_empty() else "") + "[/color]"))
	if !labels.is_empty():
		rows_box.add_child(AnswerCheck.make_label("Click a letter on the image to see its area.", false, 14, Color(0.25, 0.25, 0.3)))
	return all_right

func grade_row(pointer: Dictionary, written: String, expected: String, right: bool) -> void:
	var row: HBoxContainer = pointer["row"]
	pointer["edit"].queue_free()
	var tag = (" (" + area_letter(pointer["area"]) + ")") if pointer["area"] >= 0 else ""
	var bbcode: String
	if right:
		bbcode = AnswerCheck.escape(written) + "[color=#0d8026]" + tag + "[/color]"
	elif pointer["area"] < 0:
		bbcode = "[s][color=#d90d0d]" + AnswerCheck.escape(written) + "[/color][/s] [color=#d90d0d](no area there)[/color]"
	else:
		bbcode = AnswerCheck.correction_bbcode(written, expected) + "[color=#d90d0d]" + tag + "[/color]"
	row.add_child(AnswerCheck.make_rich(bbcode))
	var marker = canvas.get_marker(pointer["id"])
	if !marker.is_empty(): marker["color"] = Color(0.5, 0.9, 0.5) if right else Color(1, 0.4, 0.4)
	canvas.queue_redraw()
