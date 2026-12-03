extends ColorRect

## The journey screen: the current journey's grade sheet and a button for every evaluation due
## in this stage. The layout is built in code; see Journey and Chair for the rules.
## Only the stages reached so far get a column: focus on what's in front of you.


## Sheet columns. A column shows the test of the same name (mini tests share their test's column),
## from the stage `from` on.
const COLUMNS = [
	{title = "Subject", from = 0}, {title = "1st Test", test = &"first", from = 1},
	{title = "2nd Test", test = &"second", from = 2}, {title = "Dissertation", test = &"dissertation", from = 3},
	{title = "Reposition", test = &"reposition", from = 4}, {title = "Average", from = 2},
	{title = "Exam", test = &"exam", from = 5}, {title = "Recurrence", test = &"recurrence", from = 6},
	{title = "Extraordinary", test = &"extraordinary", from = 7}, {title = "Final", from = 5},
]
const COLUMN_OF_TEST = {&"mini_test_1": &"first", &"mini_test_2": &"second"}

const PASS_COLOR = Color("1f8a3b")
const FAIL_COLOR = Color("c62828")
const FADED = Color(0, 0, 0, 0.35)

const CHEERS = {
	0: ["Your skills are truly tested when there's something to lose."],
	1: ["This is where things get interesting.", "First steps matter."],
	2: ["Halfway there. Don't let up now."],
	3: ["Show them what you've been building."],
	4: ["A second chance. Make it count."],
	5: ["Everything comes down to this."],
	6: ["Not over yet."],
	7: ["Only the best get this far."],
	8: ["Rest. You've earned it.", "Another semester behind you."],
}

var journey: Journey
var stage_label: Label
var mode_label: Label
var time_label: Label
var cheer: Label
var progress: JourneyProgress
var status_label: Label
var begin_buttons: HBoxContainer
## PC: the grade sheet as a table. Phones: one card per subject (a table doesn't fit).
var sheet: GridContainer
var cards: VBoxContainer
## Phones lay the sheet out as cards.
var as_cards:= false

func _ready() -> void:
	Main.wipe_out()
	as_cards = Main.is_mobile() && !Main.is_desktop_next()
	build()
	if Main.data.last_journey_id > 0:
		journey = Main.data.get_last_journey()
	if journey != null:
		journey.refresh()
	refresh_view()
	play_music()
	var ticker = Timer.new()
	ticker.wait_time = 1.0
	ticker.autostart = true
	ticker.timeout.connect(tick)
	add_child(ticker)

## Picking music per stage comes later; for now stage 0's, and the ranked finale once finished.
func play_music() -> void:
	if journey != null && journey.is_finished():
		Soundtrack.play_ranked(Soundtrack.journey_key(Journey.Stage.FINISHED), journey.get_rank(), $AudioStreamPlayer)
	else:
		Soundtrack.play(Soundtrack.journey_key(0), $AudioStreamPlayer)

func tick() -> void:
	if journey == null || journey.is_finished() || journey.mode != Journey.Mode.TIMED: return
	if journey.get_seconds_left() <= 0.0:
		journey.refresh()
		refresh_view()
		if journey.is_finished(): play_music()
	else:
		time_label.text = time_text()
		progress.show_journey(journey)

func time_text() -> String:
	if journey.mode == Journey.Mode.AUTOMATIC:
		var pending = journey.pending_tests().size()
		return "%d evaluation%s left in this stage" % [pending, "" if pending == 1 else "s"]
	return "Next stage in " + format_duration(journey.get_seconds_left())

# ==============================================================================
# LAYOUT
# ==============================================================================
func build() -> void:
	# On phones the page starts under the navigation bar and large title.
	var page = Vector4(32, 250, 32, 0) if as_cards else Vector4(60, 70, 60, 20)
	if Main.is_desktop_next(): page = Vector4(56, 170, 56, 40)
	var margin = UI.page(page)
	add_child(margin)
	move_child(margin, 0)
	if as_cards:
		# The whole page scrolls on phones, the overview card with it.
		var page_scroll = ScrollContainer.new()
		page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		margin.add_child(page_scroll)
		var column = UI.vbox(UI.GAP)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page_scroll.add_child(column)
		column.add_child(build_overview())
		cards = UI.vbox(UI.GAP)
		column.add_child(cards)
		var bottom = Control.new()
		bottom.custom_minimum_size.y = 80
		column.add_child(bottom)
		return
	var root = UI.vbox(UI.GAP_S)
	margin.add_child(root)
	root.add_child(build_overview())
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if Main.is_mobile() else ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	sheet = GridContainer.new()
	sheet.columns = COLUMNS.size()
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.add_theme_constant_override("h_separation", 2)
	sheet.add_theme_constant_override("v_separation", 2)
	scroll.add_child(sheet)

## Stage, mode, progress, time left, a cheer and the Begin button. A card on phones.
func build_overview() -> Control:
	var box = UI.vbox(UI.GAP_S)
	var holder: Control = box
	if as_cards:
		holder = UI.card()
		holder.add_child(box)
	mode_label = UI.label("", 13, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT if as_cards else HORIZONTAL_ALIGNMENT_CENTER)
	if as_cards: mode_label.theme_type_variation = &"SectionHeader"
	stage_label = UI.label("", 30 if !as_cards else 22, UI.INK, HORIZONTAL_ALIGNMENT_LEFT if as_cards else HORIZONTAL_ALIGNMENT_CENTER)
	if as_cards:
		stage_label.theme_type_variation = &"Title2"
		box.add_child(mode_label)
		box.add_child(stage_label)
	else:
		box.add_child(stage_label)
		box.add_child(mode_label)
	progress = JourneyProgress.new()
	box.add_child(progress)
	time_label = UI.label("", 14 if as_cards else 16, UI.MUTED if as_cards else UI.INK, HORIZONTAL_ALIGNMENT_LEFT if as_cards else HORIZONTAL_ALIGNMENT_CENTER)
	time_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(time_label)
	cheer = UI.label("", 16 if as_cards else 20, UI.INK, HORIZONTAL_ALIGNMENT_LEFT if as_cards else HORIZONTAL_ALIGNMENT_CENTER)
	cheer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if as_cards: cheer.add_theme_color_override("font_color", Color(UI.INK, 0.7))
	box.add_child(cheer)

	begin_buttons = UI.hbox()
	begin_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(begin_buttons)
	var begin = UI.button("Begin a Journey", func ():
		var mode: int = Main.data.journey_mode
		var how = "Each stage stays open for a set time, then the next one opens; what wasn't done by then is missed." \
			if mode == Journey.Mode.TIMED else \
			"The next stage opens as soon as every evaluation of the current one is done. There's no Reposition."
		ask("Begin a %s journey?" % Journey.MODE_NAMES[mode].to_lower(), "%s\n(Change this in User.)" % how,
			"Begin", begin_journey.bind(mode)))
	begin.tooltip_text = "Timed or Automatic: choose in User (main menu)."
	if as_cards: begin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	begin_buttons.add_child(begin)
	status_label = UI.label("", 16, UI.INK, HORIZONTAL_ALIGNMENT_CENTER)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status_label)
	return holder

func update_cheer(stage: int) -> void:
	cheer.text = "\"%s\"" % Array(CHEERS.get(stage, [""])).pick_random()

func refresh_view() -> void:
	var holder: Control = cards if as_cards else sheet
	for child in holder.get_children():
		child.queue_free()
	status_label.text = ""
	progress.show_journey(journey)
	if journey == null:
		stage_label.text = "No Journey Yet"
		mode_label.text = ""
		time_label.text = ""
		update_cheer(0)
	else:
		if as_cards:
			mode_label.text = "Journey %d · %s" % [journey.id, Journey.MODE_NAMES[journey.mode]]
			stage_label.text = Journey.STAGE_NAMES[journey.stage]
		else:
			stage_label.text = "Journey %d — %s" % [journey.id, Journey.STAGE_NAMES[journey.stage]]
			mode_label.text = Journey.MODE_NAMES[journey.mode] + " journey"
		update_cheer(journey.stage)
		if journey.is_finished():
			var chairs = journey.get_chairs()
			var passed = chairs.filter(func (c: Chair): return c.is_passed()).size()
			time_label.text = "Finished: %d of %d subjects passed." % [passed, chairs.size()]
		else:
			time_label.text = time_text()
		if as_cards: fill_cards()
		else: fill_sheet()
	var can_begin = journey == null || journey.is_finished()
	var eligible = Main.data.get_subjects().filter(func (s: Subject): return s.is_journey_eligible).size()
	begin_buttons.visible = can_begin
	for button in begin_buttons.get_children():
		button.disabled = eligible == 0
	if can_begin && eligible == 0:
		status_label.text = "No journey subjects: bookmark the subjects you want to take in the Library."
	status_label.visible = !status_label.text.is_empty()

func begin_journey(mode: int) -> void:
	journey = Journey.new()
	journey.id = Main.data.next_journey_id()
	journey.create(mode)
	refresh_view()
	play_music()

# ==============================================================================
# GRADE SHEET
# ==============================================================================
func get_visible_columns(chairs: Array[Chair]) -> Array:
	var any_mini_tests = chairs.any(func (c: Chair): return c.dissertation_mode == Chair.DissertationMode.MINI_TESTS)
	return COLUMNS.filter(func (col: Dictionary):
		var from: int = col.from
		# Mini test grades show up from the 1st test on.
		if col.title == "Dissertation" && any_mini_tests: from = 1
		# Extraordinary only for those who earned it.
		if col.title == "Extraordinary" && !chairs.any(func (c: Chair): return c.needs(&"extraordinary")): return false
		return journey.stage >= from)

func fill_sheet() -> void:
	var chairs = journey.get_chairs()
	var columns = get_visible_columns(chairs)
	sheet.columns = columns.size()
	for col in columns:
		sheet.add_child(make_cell(make_label(col.title, Color.WHITE), UI.PRIMARY))
	var row = 0
	for chair in chairs:
		var shade = Color("eef3fb") if row % 2 == 0 else Color("ffffff")
		var pending = chair.pending_tests(journey.stage)
		var next_test: StringName = pending[0] if !pending.is_empty() else &""
		for col in columns:
			sheet.add_child(make_cell(cell_content(chair, col, next_test), shade))
		row += 1

func cell_content(chair: Chair, col: Dictionary, next_test: StringName) -> Control:
	match col.title:
		"Subject":
			var title = make_label(chair.subject_title, Color.BLACK)
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			title.custom_minimum_size.x = 180
			return title
		"Average":
			var average_final = journey.stage > Journey.Stage.REPOSITION
			return make_label(format_grade(chair.get_average()), Color.BLACK if average_final else FADED)
		"Final":
			var final = chair.get_final()
			if final >= 0.0: return make_label(format_grade(final), PASS_COLOR)
			return make_label("Failed", FAIL_COLOR) if journey.is_finished() else make_label("—", FADED)
	var test: StringName = col.test
	if !next_test.is_empty() && COLUMN_OF_TEST.get(next_test, next_test) == test:
		return make_button(take_text(next_test, col.title), start_test.bind(chair, next_test))
	if test == &"dissertation":
		return dissertation_content(chair)
	var exam_state = exam_state_label(chair, test)
	if exam_state != null: return exam_state
	if chair.has_grade(test):
		var text = format_grade(chair.grade(test))
		var label = make_label(text, Color.BLACK)
		if test in [&"first", &"second"] && !chair.quiz_ids.has(test):
			label.text += " (R)"
			label.tooltip_text = "Filled by the reposition test."
			label.mouse_filter = Control.MOUSE_FILTER_PASS
		return label
	if Chair.TESTS[test].stage < journey.stage && chair.needs(test):
		return make_label("Missed", FAIL_COLOR)
	return make_label("—", FADED)

## "Take" when the column already names the test, "Take Mini Test 1" when it doesn't.
static func take_text(test: StringName, column_title: String) -> String:
	var label: String = Chair.TESTS[test].label
	return "Take" if label == column_title else "Take " + label

## Exam and Recurrence of a chair that won't sit them: exempt (passed on its average) or not
## admitted (average too low). Null otherwise.
func exam_state_label(chair: Chair, test: StringName):
	if !(test in [&"exam", &"recurrence"]) || chair.has_grade(test): return null
	# The average is only settled once the tests (and reposition) are behind.
	if journey.stage < Journey.Stage.EXAM: return null
	if chair.is_exempt():
		var label = make_label("Exempt" if test == &"exam" else "—", PASS_COLOR if test == &"exam" else FADED)
		label.tooltip_text = "Average of %s or more: passed without exams." % format_grade(Chair.EXEMPT_GRADE)
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		return label
	if !chair.is_admitted():
		var label = make_label("Not admitted" if test == &"exam" else "—", FAIL_COLOR if test == &"exam" else FADED)
		label.tooltip_text = "Average below %s: not admitted to exams." % format_grade(Chair.ADMISSION_GRADE)
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		return label
	return null

func dissertation_content(chair: Chair) -> Control:
	match chair.dissertation_mode:
		Chair.DissertationMode.NONE:
			return make_label("n/a", FADED)
		Chair.DissertationMode.MINI_TESTS:
			var parts = []
			for t in [&"mini_test_1", &"mini_test_2"]:
				if chair.needs(t):
					parts.push_back(format_grade(chair.grade(t)) if chair.has_grade(t) else "—")
			var label = make_label(" · ".join(parts), Color.BLACK)
			label.tooltip_text = "Mini tests. Their average is the dissertation."
			label.mouse_filter = Control.MOUSE_FILTER_PASS
			return label
	if chair.has_grade(&"dissertation"):
		return make_label(format_grade(chair.grade(&"dissertation")), Color.BLACK)
	if journey.stage > Journey.Stage.DISSERTATION:
		return make_label("Missed", FAIL_COLOR)
	return make_label("—", FADED)

# ==============================================================================
# CARDS (phones) — one per subject: its title and where it stands, then a row per column of the
# sheet, the evaluation due now with its button.
# ==============================================================================
func fill_cards() -> void:
	var chairs = journey.get_chairs()
	var columns = get_visible_columns(chairs).filter(func (col: Dictionary): return col.title != "Subject")
	for chair in chairs:
		var pending = chair.pending_tests(journey.stage)
		var next_test: StringName = pending[0] if !pending.is_empty() else &""
		var card = UI.card()
		cards.add_child(card)
		var box = UI.vbox(0)
		card.add_child(box)
		var head = UI.hbox(UI.GAP_S)
		var title = UI.label(chair.subject_title, 20, UI.INK)
		title.theme_type_variation = &"Headline"
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		head.add_child(standing_pill(chair))
		box.add_child(head)
		var gap = Control.new()
		gap.custom_minimum_size.y = UI.GAP_S
		box.add_child(gap)
		for i in columns.size():
			var col: Dictionary = columns[i]
			if i > 0: box.add_child(row_separator())
			box.add_child(card_row(chair, col, next_test))

func card_row(chair: Chair, col: Dictionary, next_test: StringName) -> Control:
	var row = UI.hbox(UI.GAP_S)
	row.custom_minimum_size.y = 64
	var strong = col.title in ["Average", "Final"]
	var name_label = UI.label(col.title, 16, UI.INK if strong else Color(UI.INK, 0.75))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var value = cell_content(chair, col, next_test)
	if value is Label:
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		if strong: value.add_theme_font_size_override("font_size", int(18 * UI.TYPE_SCALE))
	row.add_child(value)
	return row

func row_separator() -> Control:
	var line = ColorRect.new()
	line.color = UI.LINE
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line

## Where the subject stands, as a small colored capsule.
func standing_pill(chair: Chair) -> Control:
	var text = "In progress"
	var color = UI.SECONDARY
	var final = chair.get_final()
	if final >= Chair.PASS_GRADE:
		text = "Exempt" if chair.is_exempt() && !chair.has_grade(&"exam") else "Passed"
		color = UI.SUCCESS
	elif journey.is_finished() || (journey.stage >= Journey.Stage.EXAM && !chair.is_admitted()):
		text = "Not admitted" if !chair.is_admitted() else "Failed"
		color = UI.DANGER
	elif !chair.pending_tests(journey.stage).is_empty():
		text = "Due now"
		color = UI.PRIMARY
	var label = UI.label(text, 13, color, HORIZONTAL_ALIGNMENT_CENTER)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(color, 0.14)
	style.set_corner_radius_all(40)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	label.add_theme_stylebox_override("normal", style)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label

func start_test(chair: Chair, test: StringName) -> void:
	# Cover the screen first: making the quiz blocks for a moment.
	Main.wipe_in()
	await Main.wipe_finished
	var quiz = journey.make_quiz(chair, test)
	if quiz == null:
		status_label.text = "%s has no questions for the %s yet." % [chair.subject_title, Chair.TESTS[test].label]
		Main.wipe_out()
		return
	Main.go("quiz")

# ==============================================================================
# HELPERS
# ==============================================================================
## A yes/no question as a Modal (a sheet on phones, so its buttons always fit the screen).
func ask(title: String, text: String, yes_text: String, action: Callable) -> void:
	var modal = Modal.open(self, title)
	var about = UI.label(text, 16, UI.INK)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal.body.add_child(about)
	modal.footer.add_child(UI.button("Cancel", modal.close, UI.Kind.SECONDARY))
	modal.footer.add_child(UI.button(yes_text, func ():
		modal.close()
		action.call()))

static func format_grade(value: float) -> String:
	return ("%.2f" % value).replace(".", ",")

static func format_duration(seconds: float) -> String:
	var s = int(seconds)
	var days = s / 86400
	var hours = (s % 86400) / 3600
	var minutes = (s % 3600) / 60
	if days > 0: return "%dd %dh" % [days, hours]
	if hours > 0: return "%dh %dm" % [hours, minutes]
	return "%dm %ds" % [minutes, s % 60]

func make_cell(content: Control, color: Color) -> PanelContainer:
	var cell = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	cell.add_theme_stylebox_override("panel", style)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.add_child(content)
	return cell

func make_label(text: String, color: Color) -> Label:
	return UI.label(text, 16, color, HORIZONTAL_ALIGNMENT_CENTER)

func make_button(text: String, callback: Callable) -> Button:
	var button = UI.button(text, callback)
	button.custom_minimum_size.y = 30
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if as_cards:
		# A compact capsule that fits the row (the theme's styles are known once it's in the tree).
		button.add_theme_font_size_override("font_size", int(16 * UI.TYPE_SCALE))
		button.ready.connect(func ():
			for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
				var state_style: StyleBox = button.get_theme_stylebox(state).duplicate()
				state_style.content_margin_top = 8
				state_style.content_margin_bottom = 8
				button.add_theme_stylebox_override(state, state_style))
	return button
