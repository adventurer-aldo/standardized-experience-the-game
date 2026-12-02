extends Control
## One A4 sheet of the 3D desk quiz: a plain 2D page of printed questions answered in
## handwriting. The desk renders it into a SubViewport, maps that onto a 3D sheet and pushes the
## mouse and keys into it, so every answer is an ordinary 2D control.
## Tab / Shift+Tab move between answers (Enter too, on one-line answers); running off either end
## of the page asks the desk to flip.

signal ran_off_end
signal ran_off_start

## A4 at 96 dpi.
const SIZE = Vector2(794, 1123)
const MARGIN = 66.0
const TOKEN = "{_}"
## Space left of each option for the ink circle around its letter.
const CIRCLE_ROOM = 10.0
const PRINT_FONT = preload("res://fonts/times.ttf")
const BOLD_FONT = preload("res://fonts/timesbd.ttf")
const HAND_FONT = preload("res://fonts/Allison-Regular.ttf")
const PAPER = Color(0.975, 0.965, 0.93)
const INK = Color(0.02, 0.02, 0.05)
const RULE = Color(0.3, 0.38, 0.6, 0.55)
const HOVER = Color(1.0, 0.84, 0.25, 0.14)

## [{"panel": PanelContainer, "fields": Array}] per question.
var questions: Array = []
## Every answer you write in, in page order.
var fields: Array = []
var hovered:= -1
var idle_style:= box_style(Color(0, 0, 0, 0))
var hover_style:= box_style(HOVER)

## spec: {"title"?: String, "questions": [{"kind": "open"|"choice"|"gap", ...}]}
func build(spec: Dictionary, number: int, total: int) -> void:
	size = SIZE
	clip_contents = true
	var column = VBoxContainer.new()
	column.position = Vector2(MARGIN, MARGIN)
	column.size = Vector2(SIZE.x - 2.0 * MARGIN, 0)
	column.add_theme_constant_override("separation", 22)
	add_child(column)
	if spec.has("title"): column.add_child(make_header(spec["title"]))
	for q in spec["questions"]: column.add_child(make_question(q))
	if spec.get("last", false):
		var end = label("— End of the test —", 20, Color(INK, 0.7))
		end.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(end)
	var footer = label("Page %d of %d" % [number, total], 16, Color(INK, 0.6))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.position = Vector2(0, SIZE.y - 50)
	footer.size = Vector2(SIZE.x, 24)
	add_child(footer)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, SIZE), PAPER)

func label(text: String, font_size:= 24, color:= INK, font: Font = PRINT_FONT) -> Label:
	var l = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l

static func box_style(bg: Color) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func make_header(title: String) -> Control:
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var heading = label(title, 34, INK, BOLD_FONT)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	var name_row = HBoxContainer.new()
	var name_label = label("Name:", 22)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_row.add_child(name_label)
	var entry = {"panel": null, "fields": []}
	var name_field = open_field(1, entry)
	name_row.add_child(name_field)
	box.add_child(name_row)
	box.add_child(label("Answer every question. Write clearly; Tab moves to the next answer.", 17, Color(INK, 0.7)))
	var rule = ColorRect.new()
	rule.color = Color(INK, 0.5)
	rule.custom_minimum_size.y = 2
	box.add_child(rule)
	return box

func make_question(q: Dictionary) -> Control:
	var panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", idle_style)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var entry = {"panel": panel, "fields": []}
	var number = "%d. " % q["n"]
	match q["kind"]:
		"open":
			box.add_child(label(number + q["text"]))
			box.add_child(open_field(q.get("lines", 1), entry))
		"gap":
			box.add_child(gap_sentence(number, q["text"], q["answers"], entry))
		"choice":
			box.add_child(label(number + q["text"]))
			if q.get("many", false): box.add_child(label("More than one may be right.", 16, Color(INK, 0.6)))
			box.add_child(choices(q["options"], q.get("many", false)))
	# Clicking anywhere in the question (outside its answers) starts answering it.
	panel.gui_input.connect(func (event: InputEvent):
		if event is InputEventMouseButton && event.pressed && event.button_index == MOUSE_BUTTON_LEFT \
				&& !entry["fields"].is_empty():
			focus_field(entry["fields"][0]))
	questions.append(entry)
	return panel

## A handwritten answer on `lines` ruled lines (more appear as you write past them).
func open_field(lines: int, entry: Dictionary) -> TextEdit:
	var edit = hand_edit()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.set_meta("lines", lines)
	edit.draw.connect(draw_rules.bind(edit))
	edit.text_changed.connect(pad_rows.bind(edit), CONNECT_DEFERRED)
	edit.resized.connect(edit.queue_redraw)
	pad_rows.call_deferred(edit)
	register(edit, entry, lines == 1)
	return edit

## The sentence with a written-on line per blank, each as wide as its longest answer.
func gap_sentence(number: String, text: String, answers: Array, entry: Dictionary) -> Control:
	var flow = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 7)
	flow.add_theme_constant_override("v_separation", 6)
	var parts = text.split(TOKEN)
	for i in parts.size():
		var words = Array(parts[i].split(" ", false))
		if i == 0: words.push_front(number.strip_edges())
		for word in words:
			var l = label(word)
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			l.size_flags_vertical = Control.SIZE_SHRINK_END
			flow.add_child(l)
		if i < parts.size() - 1:
			var widest = 60.0
			for answer in answers[i]: widest = maxf(widest, Hershey.text_width(str(answer), Handwriting.BASE_PX))
			var edit = hand_edit()
			var line = StyleBoxFlat.new()
			line.bg_color = Color(0, 0, 0, 0)
			line.border_color = Color(INK, 0.75)
			line.border_width_bottom = 2
			line.content_margin_left = 6
			line.content_margin_right = 6
			for state in ["normal", "focus", "read_only"]: edit.add_theme_stylebox_override(state, line)
			edit.custom_minimum_size.x = widest + 30.0
			# Longer answers widen the blank instead of wrapping in it.
			var hand = Handwriting.of(edit)
			hand.grow_width = true
			hand.base_width = widest + 30.0
			edit.size_flags_vertical = Control.SIZE_SHRINK_END
			register(edit, entry, true)
			flow.add_child(edit)
	return flow

## Options to pick; a picked one gets its letter circled in ink.
func choices(options: Array, many: bool) -> Control:
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var group = null if many else ButtonGroup.new()
	if group != null: group.allow_unpress = true
	var blank = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	for i in options.size():
		var option = CheckBox.new()
		for icon in ["checked", "unchecked", "radio_checked", "radio_unchecked", "checked_disabled",
				"unchecked_disabled", "radio_checked_disabled", "radio_unchecked_disabled"]:
			option.add_theme_icon_override(icon, blank)
		var room = StyleBoxEmpty.new()
		room.content_margin_left = CIRCLE_ROOM
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			option.add_theme_stylebox_override(state, room)
		option.draw.connect(circle_letter.bind(option, i))
		option.toggled.connect(func (_on): option.queue_redraw())
		option.text = "(%s)  %s" % [char(97 + i), options[i]]
		option.button_group = group
		option.focus_mode = Control.FOCUS_NONE
		option.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		option.add_theme_font_override("font", PRINT_FONT)
		option.add_theme_font_size_override("font_size", 23)
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			option.add_theme_color_override(color_name, INK)
		box.add_child(option)
	return box

## A slightly wobbly ink ellipse around "(a)" when the option is picked.
func circle_letter(option: CheckBox, seed_value: int) -> void:
	if !option.button_pressed: return
	var font = option.get_theme_font("font")
	var font_size = option.get_theme_font_size("font_size")
	var width = font.get_string_size(option.text.substr(0, 3), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var center = Vector2(CIRCLE_ROOM + option.get_theme_constant("h_separation") + 1.0 + width / 2.0, option.size.y / 2.0)
	var radius = Vector2(width / 2.0 + 7.0, font_size * 0.55)
	var points = PackedVector2Array()
	var steps = 40
	for k in steps + 6:
		var angle = -2.2 + TAU * k / steps
		var wobble = 1.0 + 0.06 * sin(angle * 3.0 + seed_value)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius * wobble * (1.0 + 0.04 * k / steps))
	option.draw_polyline(points, Main.data.get_pen_color(), 2.2, true)

## A TextEdit that the Handwriting overlay writes (its own 2D pen hidden: the desk's 3D pen
## does the writing).
func hand_edit() -> TextEdit:
	var edit = TextEdit.new()
	edit.add_theme_font_override("font", HAND_FONT)
	edit.add_theme_font_size_override("font_size", 33)
	var style = StyleBoxEmpty.new()
	style.content_margin_left = 8
	style.content_margin_bottom = 4
	for state in ["normal", "focus", "read_only"]: edit.add_theme_stylebox_override(state, style)
	var hand = Handwriting.attach(edit)
	hand.show_pen = false
	return edit

func register(edit: TextEdit, entry: Dictionary, one_line: bool) -> void:
	fields.append(edit)
	entry["fields"].append(edit)
	edit.gui_input.connect(func (event: InputEvent):
		if !(event is InputEventKey && event.pressed): return
		if event.keycode == KEY_TAB:
			edit.accept_event()
			move_focus(edit, -1 if event.shift_pressed else 1)
		elif one_line && event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			edit.accept_event()
			move_focus(edit, 1))

func move_focus(from: TextEdit, step: int) -> void:
	var i = fields.find(from) + step
	if i >= fields.size(): ran_off_end.emit()
	elif i < 0: ran_off_start.emit()
	else: focus_field(fields[i])

func focus_field(edit: TextEdit) -> void:
	edit.grab_focus()
	edit.set_caret_line(edit.get_line_count() - 1)
	edit.set_caret_column(edit.get_line(edit.get_line_count() - 1).length())

## Keeps an open answer at least its number of ruled lines tall.
func pad_rows(edit: TextEdit) -> void:
	var hand = Handwriting.of(edit)
	if hand == null || !hand.is_inside_tree(): return
	hand.extra_rows = maxi(0, int(edit.get_meta("lines")) - hand.rows)
	hand.update_height()
	edit.queue_redraw()

func draw_rules(edit: TextEdit) -> void:
	var hand = Handwriting.of(edit)
	if hand == null || !hand.is_inside_tree(): return
	for row in hand.rows + hand.extra_rows:
		var y = hand.baseline(row) + 3.0
		edit.draw_line(Vector2(0, y), Vector2(edit.size.x, y), RULE, 1.0)

## The mouse is at `point` (page pixels): the question under it lights up.
func point(at: Vector2) -> void:
	var found = -1
	for i in questions.size():
		var panel: PanelContainer = questions[i]["panel"]
		if panel != null && panel.get_global_rect().has_point(at): found = i
	if found == hovered: return
	if hovered >= 0: questions[hovered]["panel"].add_theme_stylebox_override("panel", idle_style)
	hovered = found
	if hovered >= 0: questions[hovered]["panel"].add_theme_stylebox_override("panel", hover_style)

## The answer being written in, if any.
func writing_field() -> TextEdit:
	var owner = get_viewport().gui_get_focus_owner()
	return owner if owner is TextEdit && fields.has(owner) else null
