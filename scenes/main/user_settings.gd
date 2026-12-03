class_name UserSettings
extends RefCounted

## The User screen (main menu): name, how answers are written, negative grading and the global
## synonyms. Everything is kept in user://data.tres when saved.
##   UserSettings.open(self)

const JOURNEY_MODES = [
	"Timed: each stage stays open for a set time, then the next one opens; what wasn't done is missed and can be made up in the Reposition.",
	"Automatic: the next stage opens once every evaluation of the current one is done. No Reposition.",
]
const WRITING_STYLES = ["Handwriting: a pen writes your answers", "Legacy: plain typing"]
const NEGATIVE_LEVELS = [
	"Off: wrong answers just don't score.",
	"Now and then: a few questions take points off when wrong, only in subjects that allow it.",
	"Often: more questions take points off when wrong, only in subjects that allow it.",
	"Always on: a few questions take points off when wrong, in every subject.",
	"Everything: every wrong answer takes points off, in every subject.",
]

static func section(body: VBoxContainer, title: String) -> void:
	var label = UI.label(title, 18)
	body.add_child(label)

## A round ink swatch; the pressed one of `group` is the chosen pen color.
static func pen_swatch(index: int, group: ButtonGroup, name_label: Label, pressed: bool) -> Button:
	var swatch = Button.new()
	swatch.toggle_mode = true
	swatch.button_group = group
	swatch.button_pressed = pressed
	swatch.custom_minimum_size = Vector2(30, 30) * UI.TYPE_SCALE
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.tooltip_text = Data.PEN_COLORS[index][0]
	swatch.set_meta("pen_color", index)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box = StyleBoxFlat.new()
		box.bg_color = Data.PEN_COLORS[index][1]
		box.set_corner_radius_all(int(15 * UI.TYPE_SCALE))
		var chosen = state.contains("pressed")
		box.set_border_width_all(3 if chosen else (2 if state == "hover" else 0))
		box.border_color = UI.LINE if state == "hover" else Color.WHITE
		if chosen:
			box.expand_margin_left = 2; box.expand_margin_right = 2
			box.expand_margin_top = 2; box.expand_margin_bottom = 2
			box.shadow_color = Color(0, 0, 0, 0.45); box.shadow_size = 2
		if state == "focus": box.draw_center = false
		swatch.add_theme_stylebox_override(state, box)
	swatch.toggled.connect(func (on: bool): if on: name_label.text = Data.PEN_COLORS[index][0])
	return swatch

## A row of checkboxes, one per quiz level (but `skip`), ticked for the levels in `chosen`.
static func level_checks(body: VBoxContainer, title: String, chosen: Array, skip: Array) -> Array:
	var row = HFlowContainer.new()
	row.add_child(UI.label(title, 15))
	var boxes = []
	for level in Soundtrack.QUIZ_LEVELS.size():
		if level in skip: continue
		var box = CheckBox.new()
		box.text = Soundtrack.QUIZ_LEVELS[level]
		box.button_pressed = level in chosen
		box.set_meta("level", level)
		row.add_child(box)
		boxes.push_back(box)
	body.add_child(row)
	return boxes

static func checked_levels(boxes: Array) -> Array:
	return boxes.filter(func (box: CheckBox): return box.button_pressed).map(func (box: CheckBox): return box.get_meta("level"))

static func open(parent: Node) -> Modal:
	var data: Data = Main.data
	var modal = Modal.open(parent, "User", Vector2(0.8, 0.9))
	var body = modal.body

	section(body, "Name")
	var names = UI.hbox(UI.GAP_S)
	var first = UI.line_edit("First name")
	first.text = data.first_name
	first.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var last = UI.line_edit("Last name")
	last.text = data.last_name
	last.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(first)
	names.add_child(last)
	body.add_child(names)
	var hide_fields = CheckBox.new()
	hide_fields.text = "Hide the fill-in fields on quizzes (Name, Student number...)"
	hide_fields.button_pressed = data.hide_quiz_fields
	body.add_child(hide_fields)
	# The sheet's look for freestyle quizzes: the built-in ones and those made on the website.
	var format_row = HFlowContainer.new()
	format_row.add_theme_constant_override("h_separation", UI.GAP_S)
	format_row.add_child(UI.label("Quiz sheet", 15))
	var format_pick = OptionButton.new()
	var format_choices = QuizFormat.choices()
	for i in format_choices.size():
		format_pick.add_item(format_choices[i][1])
		format_pick.set_item_metadata(i, format_choices[i][0])
		if format_choices[i][0] == data.quiz_format: format_pick.select(i)
	format_row.add_child(format_pick)
	format_row.add_child(UI.label("Make your own on the website (Quiz formats); they arrive when you sync.", 13, UI.MUTED))
	body.add_child(format_row)
	var seen_only = CheckBox.new()
	seen_only.text = "Only quiz on what I've read (subjects with learning material: skip questions about decks not read yet)"
	seen_only.button_pressed = data.quiz_seen_only
	body.add_child(seen_only)
	var type_icons = CheckBox.new()
	type_icons.text = "Show a faint icon of the question's type after each question on quizzes"
	type_icons.button_pressed = data.question_type_icons
	body.add_child(type_icons)
	var weighted = CheckBox.new()
	weighted.text = "Questions are worth more the more they ask (long answers, more alternatives)"
	weighted.button_pressed = data.weighted_grades
	body.add_child(weighted)
	var show_weights = CheckBox.new()
	show_weights.text = "Show what each question is worth after its text, like (1,5V)"
	show_weights.button_pressed = data.show_question_weights
	body.add_child(show_weights)

	section(body, "Writing")
	var style = OptionButton.new()
	for text in WRITING_STYLES: style.add_item(text)
	style.select(data.writing_style)
	body.add_child(style)
	# Phones: the swatches wrap to a second line instead of running off the sheet.
	var pen_row: Container = UI.hbox(UI.GAP_S) if !UI.IOS else HFlowContainer.new()
	pen_row.add_child(UI.label("Pen color", 15))
	var pen_group = ButtonGroup.new()
	var pen_name = UI.label("", 14, UI.MUTED)
	for i in Data.PEN_COLORS.size():
		pen_row.add_child(pen_swatch(i, pen_group, pen_name, i == data.pen_color))
	pen_row.add_child(pen_name)
	pen_name.text = Data.PEN_COLORS[clampi(data.pen_color, 0, Data.PEN_COLORS.size() - 1)][0]
	body.add_child(pen_row)

	section(body, "Appearance")
	var look = OptionButton.new()
	for i in Appearance.MODE_NAMES.size():
		var label = Appearance.MODE_NAMES[i]
		if i == Appearance.Mode.DEVICE && !Appearance.device_supported(): label += " (not available here: light)"
		look.add_item(label)
	look.select(data.appearance)
	body.add_child(look)
	var clock_row = UI.hbox(UI.GAP)
	clock_row.add_child(UI.label("Dark from", 15))
	var hour = SpinBox.new()
	hour.min_value = 1
	hour.max_value = 11
	hour.value = data.dark_hour
	clock_row.add_child(hour)
	var clock_note = UI.label("", 15)
	clock_row.add_child(clock_note)
	body.add_child(clock_row)
	var describe_clock = func (value: float):
		clock_note.text = "pm to %d am" % int(value)
	hour.value_changed.connect(describe_clock)
	describe_clock.call(hour.value)
	var show_clock = func (index: int): clock_row.visible = index == Appearance.Mode.CLOCK
	look.item_selected.connect(show_clock)
	show_clock.call(look.selected)
	var look_note = UI.label("Dark mode is for the phone layout.", 13, UI.MUTED)
	look_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	look_note.visible = !Main.is_mobile()
	body.add_child(look_note)

	section(body, "Soundtrack")
	var soundtracks = Soundtrack.list_available()
	var music = OptionButton.new()
	music.add_item("Default")
	for entry in soundtracks:
		music.add_item("%s  (%s)" % [entry.name, entry.path])
		if entry.path == data.soundtrack_path: music.select(music.item_count - 1)
	body.add_child(music)
	var music_note = UI.label("Default plays res://default_soundtrack.res, else user://default_soundtrack.res. Soundtracks saved in user:// or user://soundtracks show up here.", 13, UI.MUTED)
	music_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(music_note)

	section(body, "Journey progression")
	var journey_mode = OptionButton.new()
	for mode_name in Journey.MODE_NAMES: journey_mode.add_item(mode_name)
	journey_mode.select(data.journey_mode)
	body.add_child(journey_mode)
	var journey_note = UI.label("", 14, UI.MUTED)
	journey_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(journey_note)
	var describe_mode = func (index: int):
		journey_note.text = JOURNEY_MODES[index] + " Applies to the next journey you begin."
	journey_mode.item_selected.connect(describe_mode)
	describe_mode.call(journey_mode.selected)

	section(body, "Negative grading")
	var slider = HSlider.new()
	slider.min_value = 0
	slider.max_value = 4
	slider.step = 1
	slider.tick_count = 5
	slider.ticks_on_borders = true
	slider.value = data.negative_grade
	slider.custom_minimum_size.y = 28
	body.add_child(slider)
	var level_note = UI.label("", 14, UI.MUTED)
	level_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(level_note)
	var describe = func (value: float): level_note.text = "%d — %s" % [int(value), NEGATIVE_LEVELS[int(value)]]
	slider.value_changed.connect(describe)
	describe.call(slider.value)
	var subject_note = UI.label("Subjects allow it in their own settings (⚙ Subject, in the question editor). Blank answers never take points off; Practice never does.", 13, UI.MUTED)
	subject_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(subject_note)

	section(body, "Correction speed")
	var speed_row = UI.hbox(UI.GAP)
	var speed = HSlider.new()
	speed.min_value = 0.5
	speed.max_value = 4.0
	speed.step = 0.25
	speed.value = data.correction_speed
	speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var speed_note = UI.label("", 15)
	speed_note.custom_minimum_size.x = 60
	speed.value_changed.connect(func (value: float): speed_note.text = ("%.2f" % value).rstrip("0").rstrip(".") + "×")
	speed_note.text = ("%.2f" % speed.value).rstrip("0").rstrip(".") + "×"
	speed_row.add_child(speed)
	speed_row.add_child(speed_note)
	body.add_child(speed_row)

	section(body, "Blank size (fill-in-the-blank questions)")
	var gap_row = UI.hbox(UI.GAP)
	gap_row.add_child(UI.label("A random answer", 13, UI.MUTED))
	var gap_size = HSlider.new()
	gap_size.min_value = 0.0
	gap_size.max_value = 1.0
	gap_size.step = 0.05
	gap_size.value = data.gap_size_bias
	gap_size.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap_size.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gap_row.add_child(gap_size)
	gap_row.add_child(UI.label("The longest answer", 13, UI.MUTED))
	body.add_child(gap_row)
	var gap_note = UI.label("How wide a blank's line starts, judged by its accepted answers. It grows if you write more.", 13, UI.MUTED)
	gap_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(gap_note)

	section(body, "Quiz events")
	var ambush_boxes = level_checks(body, "Ambush in", data.ambush_levels, [Soundtrack.EXTRAORDINARY_LEVEL])
	var hint_boxes = level_checks(body, "Next-word hints in", data.hint_levels, [])
	var panic_exam = CheckBox.new()
	panic_exam.text = "Panic in the Exam (after 7 to 10 minutes, stop writing too long and it hands itself in)"
	panic_exam.button_pressed = data.panic_exam
	body.add_child(panic_exam)
	var panic_recurrence = CheckBox.new()
	panic_recurrence.text = "Panic in the Recurrence Exam (from when its ambush comes)"
	panic_recurrence.button_pressed = data.panic_recurrence
	body.add_child(panic_recurrence)
	var legacy_ambush = CheckBox.new()
	legacy_ambush.text = "Legacy ambush animation (the banner instead of the ink)"
	legacy_ambush.button_pressed = data.legacy_ambush
	body.add_child(legacy_ambush)

	section(body, "Synonyms (every subject)")
	var groups: Array = [data.synonym_groups.duplicate()]
	body.add_child(Synonyms.editor(data.synonym_groups, func (parsed: Array): groups[0] = parsed))

	modal.footer.add_child(UI.button("Cancel", modal.close, UI.Kind.SECONDARY))
	modal.footer.add_child(UI.button("Save", func ():
		data.first_name = first.text.strip_edges()
		data.last_name = last.text.strip_edges()
		data.hide_quiz_fields = hide_fields.button_pressed
		if format_pick.selected >= 0: data.quiz_format = str(format_pick.get_item_metadata(format_pick.selected))
		data.quiz_seen_only = seen_only.button_pressed
		data.question_type_icons = type_icons.button_pressed
		data.weighted_grades = weighted.button_pressed
		data.show_question_weights = show_weights.button_pressed
		data.writing_style = style.selected
		var picked = pen_group.get_pressed_button()
		if picked != null: data.pen_color = picked.get_meta("pen_color")
		data.journey_mode = journey_mode.selected
		data.negative_grade = int(slider.value)
		data.correction_speed = speed.value
		data.gap_size_bias = gap_size.value
		data.synonym_groups = groups[0]
		data.ambush_levels = checked_levels(ambush_boxes)
		data.hint_levels = checked_levels(hint_boxes)
		data.panic_exam = panic_exam.button_pressed
		data.panic_recurrence = panic_recurrence.button_pressed
		data.legacy_ambush = legacy_ambush.button_pressed
		data.appearance = look.selected
		data.dark_hour = int(hour.value)
		var picked_music = "" if music.selected <= 0 else soundtracks[music.selected - 1].path
		if picked_music != data.soundtrack_path:
			data.soundtrack_path = picked_music
			Soundtrack.choose(picked_music)
			# Hear the change right away on the menu that opened this.
			var bgm = parent.get_node_or_null("BGM")
			if bgm is AudioStreamPlayer: Soundtrack.play(&"main_menu", bgm)
		data.save()
		Synonyms.invalidate()
		Main.refresh_appearance()
		modal.close()))
	return modal
