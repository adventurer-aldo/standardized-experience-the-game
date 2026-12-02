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
var progress: ProgressBar
var status_label: Label
var begin_buttons: HBoxContainer
var sheet: GridContainer
var confirm: ConfirmationDialog
var confirm_action: Callable

func _ready() -> void:
	Main.wipe_out()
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
		progress.value = journey.get_stage_progress()

func time_text() -> String:
	if journey.mode == Journey.Mode.AUTOMATIC:
		return "The next stage opens once every evaluation here is done."
	return "Next stage in " + format_duration(journey.get_seconds_left())

# ==============================================================================
# LAYOUT
# ==============================================================================
func build() -> void:
	# On phones the page starts under the navigation bar and large title.
	var page = Vector4(32, 250, 32, 40) if Main.is_mobile() else Vector4(60, 70, 60, 20)
	if Main.is_desktop_next(): page = Vector4(56, 170, 56, 40)
	var margin = UI.page(page)
	add_child(margin)
	move_child(margin, 0)
	var root = UI.vbox(UI.GAP_S)
	margin.add_child(root)

	stage_label = UI.label("", 30, UI.INK, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(stage_label)
	mode_label = UI.label("", 14, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(mode_label)
	progress = ProgressBar.new()
	progress.max_value = 1.0
	progress.step = 0.0
	progress.show_percentage = false
	progress.custom_minimum_size.y = 10
	var track = StyleBoxFlat.new()
	track.bg_color = UI.LINE
	track.set_corner_radius_all(5)
	progress.add_theme_stylebox_override("background", track)
	var fill = StyleBoxFlat.new()
	fill.bg_color = UI.PRIMARY
	fill.set_corner_radius_all(5)
	progress.add_theme_stylebox_override("fill", fill)
	root.add_child(progress)
	time_label = UI.label("", 16, UI.INK, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(time_label)
	cheer = UI.label("", 20, UI.INK, HORIZONTAL_ALIGNMENT_CENTER)
	cheer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(cheer)

	begin_buttons = UI.hbox()
	begin_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(begin_buttons)
	var begin = UI.button("Begin a Journey", func ():
		var mode: int = Main.data.journey_mode
		var how = "Each stage stays open for a set time, then the next one opens; what wasn't done by then is missed." \
			if mode == Journey.Mode.TIMED else \
			"The next stage opens as soon as every evaluation of the current one is done. There's no Reposition."
		ask("Begin a %s journey? %s\n(Change this in User.)" % [Journey.MODE_NAMES[mode].to_lower(), how],
			begin_journey.bind(mode)))
	begin.tooltip_text = "Timed or Automatic: choose in User (main menu)."
	begin_buttons.add_child(begin)
	status_label = UI.label("", 16, UI.INK, HORIZONTAL_ALIGNMENT_CENTER)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(status_label)

	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# A phone is too narrow for every column: the sheet scrolls sideways there.
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if Main.is_mobile() else ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	sheet = GridContainer.new()
	sheet.columns = COLUMNS.size()
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.add_theme_constant_override("h_separation", 2)
	sheet.add_theme_constant_override("v_separation", 2)
	scroll.add_child(sheet)

	confirm = ConfirmationDialog.new()
	confirm.confirmed.connect(func (): confirm_action.call())
	add_child(confirm)

func update_cheer(stage: int) -> void:
	cheer.text = "\"%s\"" % Array(CHEERS.get(stage, [""])).pick_random()

func refresh_view() -> void:
	for child in sheet.get_children():
		child.queue_free()
	status_label.text = ""
	if journey == null:
		stage_label.text = "No Journey Yet"
		mode_label.text = ""
		time_label.text = ""
		progress.value = 0
		update_cheer(0)
	else:
		stage_label.text = "Journey %d — %s" % [journey.id, Journey.STAGE_NAMES[journey.stage]]
		mode_label.text = Journey.MODE_NAMES[journey.mode] + " journey"
		progress.value = journey.get_stage_progress()
		update_cheer(journey.stage)
		if journey.is_finished():
			var chairs = journey.get_chairs()
			var passed = chairs.filter(func (c: Chair): return c.is_passed()).size()
			time_label.text = "Finished: %d of %d subjects passed." % [passed, chairs.size()]
		else:
			time_label.text = time_text()
		fill_sheet()
	var can_begin = journey == null || journey.is_finished()
	var eligible = Main.data.get_subjects().filter(func (s: Subject): return s.is_journey_eligible).size()
	begin_buttons.visible = can_begin
	for button in begin_buttons.get_children():
		button.disabled = eligible == 0
	if can_begin && eligible == 0:
		status_label.text = "No journey subjects: bookmark the subjects you want to take in the Library."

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
		return make_button(Chair.TESTS[next_test].label, start_test.bind(chair, next_test))
	if test == &"dissertation":
		return dissertation_content(chair)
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
func ask(text: String, action: Callable) -> void:
	confirm.dialog_text = text
	confirm_action = action
	confirm.popup_centered()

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
	return button
