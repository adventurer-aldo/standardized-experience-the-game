extends Control
## Prototype: Formula questions (run with F6). Not wired into the game yet.
##
## EDITOR (left): the question's text, where "{name}" shows a variable's value and "{= formula}"
## a worked-out one; the variables, each a range (from, to, step) picked anew every time the
## question is asked; an optional condition the picked values must meet ("d > t"); the answer's
## alternatives, text with "{= formula}" where a number goes ("{= d / t} m/s"); how many
## decimals count, a % margin, Strict, degrees or radians; and synonym groups for the words.
## Below it, how it would be stored on a Question.
##
## QUIZ (right): the question with picked values (in bold). The answer is laid out like the
## alternatives: a calculator gap for each number and a text field for the words around it.
## Gaps only take maths (letters are refused), from the keyboard or the keypad; they show what
## they work out to, and that value is graded (what was keyed in is kept as the working).
## "Correct" marks it; "New numbers" asks it again with other values.
## The maths is in formula.gd; the gap is calc_field.gd, the keypad calc_keypad.gd.

const Formula = preload("res://scenes/dev/formula/formula.gd")
const CalcField = preload("res://scenes/dev/formula/calc_field.gd")
const CalcKeypad = preload("res://scenes/dev/formula/calc_keypad.gd")
const PRINT_FONT = preload("res://fonts/times.ttf")
const HAND_FONT = preload("res://fonts/Allison-Regular.ttf")
const INK = Color(0, 0, 0.1647)
const PAPER = Color(0.995, 0.985, 0.95)
const RIGHT = Color(0.05, 0.5, 0.15)
const WRONG = Color(0.85, 0.05, 0.05)
const SYNONYMS = preload("res://scenes/quiz/types/synonyms.gd")
static var BOLD: FontVariation

const EXAMPLES = [
	{"title": "Speed (one number, a unit)",
		"question": "A car covers {d} m in {t} s. What is its average speed?",
		"variables": [{"name": "d", "min": 50, "max": 300, "step": 10}, {"name": "t", "min": 4, "max": 20, "step": 1}],
		"where": "", "answer": ["{= d / t} m/s", "{= d / t} meters per second", "{= d / t × 3.6} km/h"],
		"decimals": 2, "tolerance": 0.0},
	{"title": "Circle (decimals, a margin)",
		"question": "What is the area of a circle with a radius of {r} cm?",
		"variables": [{"name": "r", "min": 1, "max": 12, "step": 0.5}],
		"where": "", "answer": ["{= π r²} cm²", "{= π r²} square centimeters"],
		"decimals": 1, "tolerance": 0.5},
	{"title": "Hypotenuse (just a number)",
		"question": "A right triangle has legs of {a} and {b}. How long is the hypotenuse?",
		"variables": [{"name": "a", "min": 2, "max": 15, "step": 1}, {"name": "b", "min": 2, "max": 15, "step": 1}],
		"where": "", "answer": ["{= √(a² + b²)}"], "decimals": 2, "tolerance": 0.0},
	{"title": "Rectangle (two numbers, a condition)",
		"question": "A rectangle is {w} cm wide and {h} cm tall. Give its perimeter and its area.",
		"variables": [{"name": "w", "min": 2, "max": 30, "step": 1}, {"name": "h", "min": 2, "max": 30, "step": 1}],
		"where": "w > h", "answer": ["{= 2(w + h)} cm and {= w h} cm²", "{= 2(w + h)} cm, {= w h} cm²"],
		"decimals": 0, "tolerance": 0.0},
	{"title": "Trigonometry (degrees)",
		"question": "A ladder {l} m long leans at {ang}° from the ground. How high does it reach?",
		"variables": [{"name": "l", "min": 2, "max": 8, "step": 0.5}, {"name": "ang", "min": 30, "max": 80, "step": 5}],
		"where": "", "answer": ["{= l sin(ang)} m", "{= l sin(ang)} meters"], "decimals": 2, "tolerance": 0.0},
]
const DEFAULT_SYNONYMS = "m, meter, meters, metre, metres\n/, per\ns, second, seconds, sec\nkm, kilometer, kilometers, kilometre, kilometres\nh, hour, hours, hr\ncm, centimeter, centimeters, centimetre, centimetres\nand, &, ,"

# Editor
var question_edit: TextEdit
var variables_box: VBoxContainer
var where_edit: LineEdit
var answers_box: VBoxContainer
var decimals_spin: SpinBox
var tolerance_spin: SpinBox
var strict_check: CheckBox
var degrees_check: CheckBox
var synonyms_edit: TextEdit
var problems_label: Label
var stored_label: Label
## Each variable row: {"row", "name", "min", "max", "step"} (LineEdits).
var variable_rows: Array = []
var answer_edits: Array = []

# Quiz
var question_label: RichTextLabel
var answer_flow: HFlowContainer
var result_label: RichTextLabel
var keypad: VBoxContainer
var correct_button: Button
## What the answer is made of, in order: {"kind": "gap", "field", "shows"} or {"kind": "text", "field"}.
var slots: Array = []
var values:= {}
var shape:= ""
var loading:= false

func _ready() -> void:
	BOLD = FontVariation.new()
	BOLD.base_font = PRINT_FONT
	BOLD.variation_embolden = 0.9
	var paper = ColorRect.new()
	paper.color = Color(0.93, 0.94, 0.96)
	paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(paper)
	var split = HBoxContainer.new()
	split.set_anchors_preset(Control.PRESET_FULL_RECT)
	split.add_theme_constant_override("separation", 0)
	add_child(split)
	split.add_child(scrolled(build_editor(), 0.95))
	split.add_child(scrolled(build_quiz(), 1.05))
	load_example(0)

func scrolled(content: Control, ratio: float) -> ScrollContainer:
	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = ratio
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var page = MarginContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]: page.add_theme_constant_override("margin_" + side, 18)
	page.add_child(content)
	scroll.add_child(page)
	return scroll

# ==============================================================================
# EDITOR
# ==============================================================================
func build_editor() -> Control:
	var column = UI.vbox(UI.GAP)
	var head = UI.hbox(UI.GAP_S)
	head.add_child(UI.label("Formula prototype", 24))
	head.add_child(UI.spacer())
	var examples = OptionButton.new()
	for example in EXAMPLES: examples.add_item(example["title"])
	examples.item_selected.connect(load_example)
	head.add_child(examples)
	column.add_child(head)

	var card = UI.card(Color.WHITE)
	var box = UI.vbox(UI.GAP_S)
	card.add_child(box)
	column.add_child(card)
	box.add_child(caption("Question", "{name} shows a variable's value; {= formula} a worked-out one."))
	question_edit = TextEdit.new()
	question_edit.custom_minimum_size.y = 70
	question_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	question_edit.add_theme_font_override("font", PRINT_FONT)
	question_edit.add_theme_font_size_override("font_size", 19)
	question_edit.text_changed.connect(changed)
	style_text_box(question_edit)
	box.add_child(question_edit)

	box.add_child(caption("Variables", "A new value from each range every time it's asked, on the step (1 = whole numbers)."))
	variables_box = UI.vbox(UI.GAP_S)
	box.add_child(variables_box)
	var variable_bar = UI.hbox(UI.GAP_S)
	variable_bar.add_child(UI.button("+ Variable", func (): add_variable({"name": next_name(), "min": 1, "max": 10, "step": 1}); changed(), UI.Kind.SECONDARY))
	where_edit = small_edit("Only when… e.g. d > t; t != 0 (optional)")
	where_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	where_edit.text_changed.connect(func (_t): changed())
	variable_bar.add_child(where_edit)
	box.add_child(variable_bar)

	box.add_child(caption("Answer", "Each way of saying it, with {= formula} where a number goes: \"{= d / t} m/s\"."))
	answers_box = UI.vbox(UI.GAP_S)
	box.add_child(answers_box)
	box.add_child(UI.button("+ Alternative", func (): add_answer(""); changed(), UI.Kind.SECONDARY))

	var settings = HFlowContainer.new()
	settings.add_theme_constant_override("h_separation", 14)
	settings.add_theme_constant_override("v_separation", 6)
	decimals_spin = spin(0, 8, 1)
	settings.add_child(labeled("Decimals", decimals_spin))
	tolerance_spin = spin(0, 50, 0.1)
	tolerance_spin.suffix = "%"
	settings.add_child(labeled("Margin ±", tolerance_spin))
	strict_check = CheckBox.new()
	strict_check.text = "Strict"
	strict_check.toggled.connect(func (_on): changed())
	style_check(strict_check)
	settings.add_child(strict_check)
	degrees_check = CheckBox.new()
	degrees_check.text = "Degrees"
	degrees_check.button_pressed = true
	degrees_check.toggled.connect(func (_on): changed())
	style_check(degrees_check)
	settings.add_child(degrees_check)
	box.add_child(settings)

	box.add_child(caption("Synonyms", "One group per line, words separated by commas. They swap word for word in the text parts."))
	synonyms_edit = TextEdit.new()
	synonyms_edit.custom_minimum_size.y = 110
	synonyms_edit.add_theme_font_size_override("font_size", 14)
	synonyms_edit.text = DEFAULT_SYNONYMS
	synonyms_edit.text_changed.connect(changed)
	style_text_box(synonyms_edit)
	box.add_child(synonyms_edit)

	problems_label = UI.label("", 14, UI.DANGER)
	problems_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(problems_label)
	stored_label = UI.label("", 12, UI.MUTED)
	stored_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(stored_label)
	return column

## The project theme's text boxes are dark; this page is light.
func style_text_box(edit: Control) -> void:
	var style = UI.card_style(Color.WHITE, UI.LINE, 8)
	style.set_content_margin_all(8)
	var focus = style.duplicate()
	focus.border_color = UI.PRIMARY
	for state in ["normal", "read_only"]: edit.add_theme_stylebox_override(state, style)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", UI.INK)
	edit.add_theme_color_override("caret_color", UI.PRIMARY)
	edit.add_theme_color_override("background_color", Color.WHITE)

func style_check(check: CheckBox) -> void:
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		check.add_theme_color_override(state, UI.INK)

func caption(title: String, hint: String) -> Control:
	var box = UI.vbox(0)
	box.add_child(UI.label(title, 16))
	var hint_label = UI.label(hint, 13, UI.MUTED)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint_label)
	return box

func small_edit(placeholder: String, width:= 0) -> LineEdit:
	var edit = UI.line_edit(placeholder)
	if width > 0: edit.custom_minimum_size.x = width
	return edit

func spin(low: float, high: float, step: float) -> SpinBox:
	var s = SpinBox.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value_changed.connect(func (_v): changed())
	s.custom_minimum_size.x = 96
	style_text_box(s.get_line_edit())
	return s

func labeled(text: String, control: Control) -> Control:
	var row = UI.hbox(6)
	row.add_child(UI.label(text, 14))
	row.add_child(control)
	return row

func next_name() -> String:
	var used = variable_rows.map(func (r): return r["name"].text)
	for letter in "abcdfghjkmnpqrsuvwxyz":
		if !(letter in used): return letter
	return "v%d" % variable_rows.size()

func add_variable(spec: Dictionary) -> void:
	var row = UI.hbox(UI.GAP_S)
	var entry = {"row": row}
	for key in ["name", "min", "max", "step"]:
		var edit = small_edit({"name": "name", "min": "from", "max": "to", "step": "step"}[key], 90 if key == "name" else 0)
		edit.text = str(spec.get(key, ""))
		if key != "name": edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.text_changed.connect(func (_t): changed())
		if key != "name":
			row.add_child(UI.label({"min": "from", "max": "to", "step": "step"}[key], 13, UI.MUTED))
		row.add_child(edit)
		entry[key] = edit
	var remove = UI.button("✕", func ():
		variable_rows.erase(entry)
		row.queue_free()
		changed(), UI.Kind.LINK)
	row.add_child(remove)
	variable_rows.append(entry)
	variables_box.add_child(row)

func add_answer(text: String) -> void:
	var row = UI.hbox(UI.GAP_S)
	var edit = small_edit("{= formula} unit")
	edit.text = text
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_font_override("font", PRINT_FONT)
	edit.add_theme_font_size_override("font_size", 18)
	edit.text_changed.connect(func (_t): changed())
	row.add_child(edit)
	row.add_child(UI.button("✕", func ():
		answer_edits.erase(edit)
		row.queue_free()
		changed(), UI.Kind.LINK))
	answer_edits.append(edit)
	answers_box.add_child(row)

func load_example(index: int) -> void:
	var example = EXAMPLES[index]
	loading = true
	question_edit.text = example["question"]
	for row in variable_rows: row["row"].queue_free()
	variable_rows.clear()
	for spec in example["variables"]: add_variable(spec)
	where_edit.text = example["where"]
	for edit in answer_edits: edit.get_parent().queue_free()
	answer_edits.clear()
	for text in example["answer"]: add_answer(text)
	decimals_spin.value = example["decimals"]
	tolerance_spin.value = example["tolerance"]
	loading = false
	values = {}
	changed()

## The question as it would be stored (see formula.gd).
func spec() -> Dictionary:
	var variables = []
	for row in variable_rows:
		var name = row["name"].text.strip_edges()
		if name.is_empty(): continue
		variables.append({"name": name, "min": number_of(row["min"].text, 0.0),
			"max": number_of(row["max"].text, 0.0), "step": number_of(row["step"].text, 1.0)})
	if !where_edit.text.strip_edges().is_empty(): variables.append({"where": where_edit.text.strip_edges()})
	return {
		"question": question_edit.text,
		"variables": variables,
		"answer": answer_edits.map(func (e): return e.text).filter(func (t): return !t.strip_edges().is_empty()),
		"settings": {"decimals": int(decimals_spin.value), "tolerance": tolerance_spin.value,
			"strict": strict_check.button_pressed, "degrees": degrees_check.button_pressed},
	}

## A range box may hold maths too ("2π", "1e3").
func number_of(text: String, fallback: float) -> float:
	var result = Formula.evaluate(text)
	return result["value"] if result["ok"] else fallback

func changed() -> void:
	if loading: return
	var s = spec()
	var problems = Formula.problems(s["question"], s["variables"], s["answer"], s["settings"]["degrees"])
	var formulas = []
	for alternative in s["answer"]: formulas.append_array(Formula.split_template(alternative)["formulas"])
	if problems.is_empty() && !values_still_fit(s, formulas):
		var rolled = Formula.roll(s["variables"], formulas, s["settings"]["degrees"])
		if rolled["ok"]: values = rolled["values"]
		else: problems.append(rolled["error"])
	problems_label.text = "\n".join(problems.map(func (p): return "• " + p))
	stored_label.text = "Stored as:\nvariables = %s\nanswer = %s\nformulated_variables = %s" % [
		JSON.stringify(s["variables"]), JSON.stringify([{"texts": s["answer"]}]),
		JSON.stringify([{"values": values}])]
	build_attempt(s, problems.is_empty())

## Keeps the numbers on screen while editing, unless they no longer fit the ranges/condition.
func values_still_fit(s: Dictionary, formulas: Array) -> bool:
	var names = []
	for spec_entry in s["variables"]:
		if !spec_entry.has("name"): continue
		var name = spec_entry["name"]
		names.append(name)
		if !values.has(name): return false
		var low = minf(spec_entry["min"], spec_entry["max"])
		var high = maxf(spec_entry["min"], spec_entry["max"])
		if values[name] < low - 1e-9 || values[name] > high + 1e-9: return false
		var step = spec_entry["step"]
		if step > 0:
			var steps = (values[name] - low) / step
			if absf(steps - roundf(steps)) > 1e-6: return false
	if values.size() != names.size(): return false
	for spec_entry in s["variables"]:
		if spec_entry.has("where") && Formula.evaluate(spec_entry["where"], values, s["settings"]["degrees"])["value"] == 0.0:
			return false
	for formula in formulas:
		if !Formula.evaluate(formula, values, s["settings"]["degrees"])["ok"]: return false
	return true

func synonyms():
	var groups = SYNONYMS.parse(synonyms_edit.text)
	var found = SYNONYMS.new()
	found.add_groups(groups)
	return found

# ==============================================================================
# QUIZ
# ==============================================================================
func build_quiz() -> Control:
	var column = UI.vbox(UI.GAP)
	var sheet = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = PAPER
	style.set_corner_radius_all(6)
	style.shadow_color = Color(0.1, 0.12, 0.2, 0.12)
	style.shadow_size = 12
	style.shadow_offset = Vector2(0, 4)
	style.content_margin_left = 30
	style.content_margin_right = 30
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	sheet.add_theme_stylebox_override("panel", style)
	column.add_child(sheet)
	var box = UI.vbox(16)
	sheet.add_child(box)
	question_label = RichTextLabel.new()
	question_label.bbcode_enabled = true
	question_label.fit_content = true
	question_label.scroll_active = false
	question_label.add_theme_font_override("normal_font", PRINT_FONT)
	question_label.add_theme_font_override("bold_font", BOLD)
	question_label.add_theme_constant_override("outline_size", 0)
	question_label.add_theme_font_size_override("normal_font_size", 24)
	question_label.add_theme_font_size_override("bold_font_size", 24)
	question_label.add_theme_color_override("default_color", INK)
	box.add_child(question_label)
	answer_flow = HFlowContainer.new()
	answer_flow.add_theme_constant_override("h_separation", 10)
	answer_flow.add_theme_constant_override("v_separation", 10)
	box.add_child(answer_flow)
	result_label = RichTextLabel.new()
	result_label.bbcode_enabled = true
	result_label.fit_content = true
	result_label.scroll_active = false
	result_label.add_theme_font_override("normal_font", PRINT_FONT)
	result_label.add_theme_font_override("bold_font", BOLD)
	result_label.add_theme_font_size_override("bold_font_size", 19)
	result_label.add_theme_font_size_override("normal_font_size", 19)
	result_label.add_theme_color_override("default_color", INK)
	box.add_child(result_label)
	var actions = UI.hbox(UI.GAP_S)
	correct_button = UI.button("Correct", correct)
	actions.add_child(correct_button)
	actions.add_child(UI.button("New numbers", func ():
		values = {}
		changed(), UI.Kind.SECONDARY))
	column.add_child(actions)
	keypad = CalcKeypad.new()
	column.add_child(keypad)
	return column

## Lays the answer out like the alternatives: a gap per number, a text field where they have
## words (before the first number or after the last only if some alternative has words there).
func build_attempt(s: Dictionary, fine: bool) -> void:
	var settings = s["settings"]
	question_label.text = Formula.render(s["question"].replace("[", "[lb]"), values, settings["decimals"],
		settings["degrees"], "[b]%s[/b]") if fine else "[color=#888](fix the question to try it)[/color]"
	var parts = s["answer"].map(func (a): return Formula.split_template(a))
	var gaps = parts[0]["formulas"].size() if fine else 0
	var with_text = []
	for k in gaps + 1:
		var inner = k > 0 && k < gaps
		with_text.append(inner || parts.any(func (p): return !p["texts"][k].strip_edges().is_empty()))
	var new_shape = "%d %s %s" % [gaps, with_text, settings["degrees"]]
	keypad.set_degrees(settings["degrees"])
	if new_shape == shape:
		return
	shape = new_shape
	for child in answer_flow.get_children(): child.queue_free()
	slots.clear()
	result_label.text = ""
	if gaps == 0: return
	for k in gaps + 1:
		if with_text[k]:
			var words = word_field()
			answer_flow.add_child(words)
			slots.append({"kind": "text", "index": k, "field": words})
		if k == gaps: break
		var cell = VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		var field = CalcField.new()
		field.degrees = settings["degrees"]
		field.placeholder_text = "number"
		field.custom_minimum_size.x = 190
		style_gap(field, Color(0.35, 0.45, 0.7, 0.5))
		var shows = Label.new()
		shows.add_theme_font_size_override("font_size", 14)
		shows.add_theme_color_override("font_color", Color(0.3, 0.33, 0.45))
		shows.text = " "
		field.worked_out.connect(func (result): show_working(field, shows, result))
		field.focus_entered.connect(func (): keypad.target = field)
		field.text_submitted.connect(func (_t): correct())
		field.refused.connect(func (_t): shows.text = "Only maths here: the words go beside it")
		cell.add_child(field)
		cell.add_child(shows)
		answer_flow.add_child(cell)
		slots.append({"kind": "gap", "index": k, "field": field, "shows": shows})
		if keypad.target == null || !is_instance_valid(keypad.target) || keypad.target.is_queued_for_deletion():
			keypad.target = field

func word_field() -> LineEdit:
	var edit = LineEdit.new()
	edit.placeholder_text = "unit / words"
	edit.custom_minimum_size.x = 170
	edit.add_theme_font_override("font", HAND_FONT)
	edit.add_theme_font_size_override("font_size", 34)
	edit.add_theme_color_override("font_color", INK)
	edit.add_theme_color_override("font_uneditable_color", INK)
	edit.add_theme_color_override("font_placeholder_color", Color(0.3, 0.3, 0.4, 0.45))
	edit.add_theme_color_override("caret_color", Color(0.174, 0.2947, 0.6))
	var line = StyleBoxFlat.new()
	line.bg_color = Color(0, 0, 0, 0)
	line.border_color = Color(0.2, 0.2, 0.3, 0.55)
	line.border_width_bottom = 2
	line.content_margin_left = 4
	for state in ["normal", "focus", "read_only"]: edit.add_theme_stylebox_override(state, line)
	edit.text_submitted.connect(func (_t): correct())
	return edit

func style_gap(field: LineEdit, border: Color) -> void:
	field.add_theme_font_size_override("font_size", 24)
	field.add_theme_color_override("font_color", INK)
	field.add_theme_color_override("font_uneditable_color", INK)
	field.add_theme_color_override("font_placeholder_color", Color(0.3, 0.3, 0.4, 0.45))
	for state in ["normal", "focus", "read_only"]:
		var box = StyleBoxFlat.new()
		box.bg_color = Color(0.94, 0.96, 1.0, 0.8) if state != "read_only" else Color(1, 1, 1, 0.4)
		box.border_color = border if state != "focus" else Color(0.04, 0.34, 0.76)
		box.set_border_width_all(2)
		box.set_corner_radius_all(6)
		box.content_margin_left = 10
		box.content_margin_right = 10
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		field.add_theme_stylebox_override(state, box)

func show_working(field, shows: Label, result: Dictionary) -> void:
	if field.is_blank(): shows.text = " "
	elif result["ok"]:
		var plain = Formula.format_number(result["value"], 6)
		shows.text = " " if plain == field.text.strip_edges() else "= " + plain
	elif result["incomplete"]: shows.text = "…"
	else: shows.text = result["error"]

func correct() -> void:
	if slots.is_empty(): return
	var s = spec()
	var numbers = []
	var texts = []
	var gaps = slots.filter(func (slot): return slot["kind"] == "gap")
	texts.resize(gaps.size() + 1)
	texts.fill("")
	for slot in slots:
		if slot["kind"] == "gap": numbers.append(slot["field"].value())
		else: texts[slot["index"]] = slot["field"].text
	var graded = Formula.grade(numbers, texts, s["answer"], values, s["settings"], synonyms())
	if graded["best"] == -1:
		result_label.text = "[color=#c62828]Can't be graded: no alternative works out.[/color]"
		return
	# Colour each part, then say what was right.
	for slot in slots:
		var ok = graded["numbers_ok"][gaps.find(slot)] if slot["kind"] == "gap" else graded["texts_ok"][slot["index"]]
		var color = RIGHT if ok else WRONG
		if slot["kind"] == "gap": style_gap(slot["field"], color)
		else:
			var line: StyleBoxFlat = slot["field"].get_theme_stylebox("normal").duplicate()
			line.border_color = color
			for state in ["normal", "focus", "read_only"]: slot["field"].add_theme_stylebox_override(state, line)
	var lines = []
	if graded["right"]:
		lines.append("[color=#0d8026][font_size=30]✓[/font_size] Right[/color]")
	else:
		var numbers_ok = !graded["numbers_ok"].has(false)
		var verdict = "the number is right, the words aren't" if numbers_ok \
			else ("the words are right, the number isn't" if !graded["texts_ok"].has(false) && graded["texts_ok"].size() > 1 else "")
		lines.append("[color=#d90d0d][font_size=30]✗[/font_size] Wrong%s[/color]" % ([" — " + verdict] if !verdict.is_empty() else [""]))
		lines.append("Answer: [b]%s[/b]" % graded["expected"]["shown"].replace("[", "[lb]"))
	var working = []
	for gap in gaps:
		var field = gap["field"]
		if field.is_blank() || !field.result["ok"]: continue
		var shown = Formula.format_number(field.value(), 6)
		if shown != field.text.strip_edges(): working.append("%s = %s" % [field.text.strip_edges(), shown])
	if !working.is_empty(): lines.append("[color=#55607a]Working: %s[/color]" % "; ".join(working).replace("[", "[lb]"))
	# How it was worked out, with this question's numbers.
	var formulas = Formula.split_template(s["answer"][graded["best"]])["formulas"]
	var with_numbers = formulas.map(func (f): return "%s  →  %s = %s" % [f, with_values(f),
		Formula.format_number(Formula.evaluate(f, values, s["settings"]["degrees"])["value"], s["settings"]["decimals"])])
	lines.append("[color=#55607a]Formula: %s[/color]" % ", ".join(PackedStringArray(with_numbers)).replace("[", "[lb]"))
	result_label.text = "\n".join(lines)

## "w h" -> "21 × 18": the formula with this question's numbers put in.
func with_values(formula: String) -> String:
	var shown = Formula.render(substitute(formula), values, 6)
	# Side by side meant times; with numbers there it has to be said.
	return RegEx.create_from_string("(?<=[0-9.)])\\s+(?=[0-9a-z(√∛π])|(?<=[0-9.)])(?=[(√∛])").sub(shown, " × ", true)

## "d / t" -> "{d} / {t}", for Formula.render to fill in.
func substitute(formula: String) -> String:
	var out = formula
	var names = Formula.names_in(formula)
	names.sort_custom(func (a, b): return a.length() > b.length())
	for name in names:
		var regex = RegEx.create_from_string("(?<![A-Za-z0-9_{])" + name + "(?![A-Za-z0-9_}])")
		out = regex.sub(out, "{" + name + "}", true)
	return out
