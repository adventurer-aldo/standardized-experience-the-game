extends Panel

var quiz: Quiz

@export var open_attempt: PackedScene
## The level track playing now (from the default soundtrack); null when silent.
var current_track: SoundtrackTrack
var might_mode:= false
var rush_mode:= false
var panic_mode:= false
var streak = 0

## Seconds without typing before a panicking quiz submits itself.
const PATIENCE = 30.1
## Recurrence Exam: lighter panic that starts with its ambush (Quiz.RECURRENCE_AMBUSH_SECONDS left).
const RECURRENCE_PATIENCE = 45.0
## Exam: panic starts somewhere between 7 and 10 minutes in.
const EXAM_PANIC_AFTER = Vector2(420.0, 600.0)
## Extraordinary Exam: no clock, just a patient auto-submit.
const EXTRAORDINARY_PATIENCE = 150.0
var patience:= PATIENCE
var panic_delay: Timer
## The quiz still has hidden ambush questions to bring in (cached: checking reads every question).
var ambush_pending:= false
## The ink ambush intro is on: no typing or clicking until its song ends.
var ambushing:= false
## Seconds left when the rush began; the background reddens from there to the end.
var rush_from:= Quiz.RUSH_SECONDS
const RUSH_TINT = 0.55
## The time flashes red from this many seconds left (panic: of patience left).
const TIME_WARNING = 30.0
const PANIC_TIME_WARNING = 10.0

# Extraordinary Exam
var extraordinary_phase:= -1
var solved_ids: Array = []

# Correction: the pen goes question by question once the quiz is handed in.
var correcting:= false
var graded:= false
## Enter (or a click) during the correction makes the pen hurry; Shift makes it near-instant.
var hurry:= false
## Negative grading: chance that a question takes points off when wrong, per Data.negative_grade.
const NEGATIVE_CHANCES = [0.0, 0.15, 0.4, 0.2, 1.0]
const MUSIC_FADE = 0.8

# Apprenticeship
var apprenticeship: float
var maximum_apprenticeship: float
var new_apprenticeship: float

func _input(event: InputEvent) -> void:
	if correcting:
		# Answers can't be changed while they're corrected; Enter or a click hurries the pen.
		var wheel = event is InputEventMouseButton && event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
		if (event is InputEventKey || event is InputEventMouseButton) && !wheel:
			get_viewport().set_input_as_handled()
			if event.is_pressed() && !event.is_echo():
				hurry = true
				# Shift skips almost straight to the end.
				var skip = event is InputEventKey && event.keycode == KEY_SHIFT
				PenMarks.speed_scale = maxf(PenMarks.speed_scale, 200.0 if skip else 5.0)
		return
	if ambushing:
		var wheel = event is InputEventMouseButton && event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
		if (event is InputEventKey || event is InputEventMouseButton || event is InputEventScreenTouch) && !wheel:
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_accept"):
		var tween = get_tree().create_tween()
		tween.tween_property($ScrollC, "scroll_vertical", $ScrollC.scroll_vertical + 60, 0.2)
		# $ScrollC.set_deferred("scroll_vertical", $ScrollC.scroll_vertical + 60)

func _process(_delta: float) -> void:
	if !$BreakTimer.is_stopped():
		$Countdown.text = "Next quiz in %ds…" % ceili($BreakTimer.time_left)
	var shown_time = $MightTimer.time_left if panic_mode else $Timer.time_left
	$TimeBar.set_time_string(str(int(shown_time)) + "s")
	$TimeBar.set_warning(!$Timer.is_stopped() && shown_time <= (PANIC_TIME_WARNING if panic_mode else TIME_WARNING))
	if !$Timer.is_stopped() && !rush_mode:
		if ambush_pending && $Timer.time_left <= quiz.get_ambush_seconds():
			rush_mode = true
			rush()
		elif !panic_mode && $Timer.time_left <= Quiz.RUSH_SECONDS:
			rush_mode = true
			rush()
		elif recurrence_panics() && !panic_mode && $Timer.time_left <= Quiz.RECURRENCE_AMBUSH_SECONDS:
			start_panic(true)
	follow_paper()
	if rush_mode && !$Timer.is_stopped() && !$Timer.paused:
		var progress = 1.0 - clampf($Timer.time_left / maxf(rush_from, 1.0), 0.0, 1.0)
		$RushLight.color.a = RUSH_TINT * progress
	$MightBar.value = clamp($MightTimer.time_left, 0.06, $Timer.time_left)

func rush() -> void:
	var soundtrack = Soundtrack.get_default()
	rush_from = $Timer.time_left
	$FocusLines.set_shown(false)
	var ambushed = ambush_pending
	if ambush_pending:
		ambush_pending = false
		var ambush = soundtrack.get_ambush(current_track) if soundtrack != null else [null, null]
		$MightTransition.play("RESET")
		$BGM.stop()
		$MightBGM.stop()
		$BGM.stream = ambush[0]
		if $BGM.stream != null: $BGM.play()
		$Timer.paused = true
		$MightTimer.paused = true
		if Main.data.legacy_ambush: await legacy_ambush_intro()
		else: await ink_ambush_intro()
		$Timer.paused = false
		$MightTimer.paused = false
		$BGM.stream = ambush[1]
	else:
		$BGM.stream = soundtrack.get_rush(current_track) if soundtrack != null else null
	$TimeBar.display()
	if $BGM.stream != null: $BGM.play()
	else: $BGM.stop()
	$MightTransition.play("RESET")
	$RushLoop.play("rush")
	# The Recurrence panics from its ambush on, over the ambush music.
	if ambushed && recurrence_panics(): start_panic(true, true)

# ==============================================================================
# INK ON THE PAPER — splatters land on the sheet, not on the screen: once they're there they
# scroll with the quiz. All of them are in the pen's ink.
# ==============================================================================
## Splatter layer -> [scroll when it landed, its resting y].
var ink_layers:= {}

func pin_ink(layer: Control) -> void:
	if !ink_layers.has(layer): ink_layers[layer] = [$ScrollC.scroll_vertical, layer.position.y]

func follow_paper() -> void:
	for layer: Control in ink_layers:
		layer.position.y = ink_layers[layer][1] - ($ScrollC.scroll_vertical - ink_layers[layer][0])

func unpin_ink() -> void:
	for layer: Control in ink_layers:
		layer.position.y = ink_layers[layer][1]
	ink_layers.clear()

## The legacy splatter layers take the pen's ink too (keeping their see-through-ness).
func ink_splatters(layer: Control) -> void:
	layer.modulate = Color(Main.data.get_pen_color(), layer.modulate.a)

## The old intro: the banner slides across, questions pop in, the dims slide away.
func legacy_ambush_intro() -> void:
	$RushAnimation.play()
	await $RushAnimation.animation_finished
	ink_splatters($Blood)
	pin_ink($Blood)
	$Blood.show()
	for node in ambush_attempts():
		await get_tree().create_timer(0.5).timeout
		node.show()
		node.grab_focus()
	if $BGM.playing:
		await $BGM.finished
	$RushAnimation.play_hide_dims()
	await $RushAnimation.animation_finished

## Ink splatters and a painted "Ambush"; then the sheet scrolls to each question as it appears.
## Nothing can be written until the intro song ends and the dim lifts.
func ink_ambush_intro() -> void:
	ambushing = true
	get_viewport().gui_release_focus()
	pin_ink($AmbushIntro/Splatters)
	await $AmbushIntro.play(Main.data.get_pen_color())
	var revealed: Array = []
	for node in ambush_attempts():
		node.show()
		await get_tree().process_frame
		await scroll_to(node)
		revealed.push_back(node)
		await get_tree().create_timer(0.5).timeout
	if $BGM.playing:
		await $BGM.finished
	ambushing = false
	$AmbushIntro.lift()
	if !revealed.is_empty() && is_instance_valid(revealed[0]): revealed[0].grab_focus()

## The hidden ambush attempts, top to bottom.
func ambush_attempts() -> Array:
	return $ScrollC/Elements/Attempts.get_children().filter(func (a): return a.is_in_group("ambush_questions"))

func recurrence_panics() -> bool:
	return quiz.is_recurrence() && !quiz.is_extraordinary() && Main.data.panic_recurrence

func _ready() -> void:
	Main.wipe_out()
	panic_delay = Timer.new()
	panic_delay.one_shot = true
	panic_delay.timeout.connect(start_panic.bind(true))
	add_child(panic_delay)
	quiz = Main.data.get_last_quiz()
	_on_rush_arrow_anim_animation_finished("")
	redo()

func add_questions() -> void:
	for question in quiz.get_questions():
		add_question(question)
		await get_tree().create_timer(0.1).timeout
	refresh_weights()
		# new_question.grab_focus()

func add_question(question: Question) -> VBoxContainer:
	var new_attempt = open_attempt.instantiate()
	new_attempt.next_word_hints = quiz.level in Main.data.hint_levels
	new_attempt.speech = quiz.speech
	new_attempt.in_journey = quiz.is_in_journey()
	new_attempt.lock_in = quiz.is_extraordinary()
	new_attempt.negative = rolls_negative(question)
	new_attempt.prepare(question)
	if quiz.is_extraordinary():
		new_attempt.locked.connect(on_locked.bind(question))
	new_attempt.add_to_might.connect(might_increase)
	if question.is_ambush:
		new_attempt.hide()
		new_attempt.add_to_group("ambush_questions")
	$ScrollC/Elements/Attempts.add_child(new_attempt)
	return new_attempt
	
## Whether this question takes points off when answered wrong (never in Practice).
## Levels 1 and 2 only touch subjects that allow it; 3 and 4 every subject.
func rolls_negative(question: Question) -> bool:
	var level = clampi(Main.data.negative_grade, 0, 4)
	if level == 0 || quiz.level == 0: return false
	if level <= 2:
		var subject = question.get_subject()
		if subject == null || !subject.allows_negative_grade: return false
	return randf() < NEGATIVE_CHANCES[level]

func might_increase(value: int) -> void:
	var new_value = clamp($MightTimer.time_left + value, 0.0, patience)
	$MightTimer.start(new_value)
	if !rush_mode && !might_mode && $MightTimer.time_left > patience - 0.1 && has_might():
		$MightTransition.play("might")
		$FocusLines.set_shown(true)
		might_mode = true

## Without a might track, fading into it would only silence the music.
func has_might() -> bool:
	return $MightBGM.stream != null

## Panic: the might layer becomes the rush, and stopping typing for `patience` seconds submits.
## `keep_music`: panic over what's playing (the Recurrence's ambush), even mid-rush.
func start_panic(scary:= true, keep_music:= false) -> void:
	if panic_mode || $Timer.is_stopped() || (rush_mode && !keep_music): return
	panic_mode = true
	$FocusLines.set_shown(false)
	if quiz.is_recurrence(): patience = RECURRENCE_PATIENCE
	if !keep_music:
		if !quiz.is_extraordinary():
			var soundtrack = Soundtrack.get_default()
			$MightBGM.stop()
			$MightBGM.stream = soundtrack.get_rush(current_track) if soundtrack != null else null
			if $MightBGM.stream != null: $MightBGM.play()
		if has_might():
			$MightTransition.play("might_start")
	might_mode = true
	$MightBar.max_value = patience
	$MightTimer.start(patience)
	if scary:
		$SkullRush.show()
		$SkullRush/AnimScare.play("scare")
		$RushArrowLoop.show()
		ink_splatters($Blood2)
		pin_ink($Blood2)
		$Blood2.show()
		$RushArrowLoop/RushArrowAnim.play("loop")
	$TimeBar.display()
	$MightBar.show()

## Exams panic only after a while (still within their 15 minutes, or the journey stage's end).
func exam_panics() -> bool:
	return quiz.level == 4 && Main.data.panic_exam

# ==============================================================================
# EXTRAORDINARY EXAM — every question; solving one brings in its children.
# ==============================================================================
func on_locked(correct: bool, question: Question) -> void:
	might_increase(int(patience))
	if !correct: return
	solved_ids.push_back(question.id)
	var in_quiz = quiz.get_questions().map(func (q: Question): return q.id)
	for child in quiz.get_unlocked_children(solved_ids, in_quiz):
		child.is_ambush = false
		quiz.move_question_to_quiz(child, quiz.size())
	var shown = $ScrollC/Elements/Attempts.get_children().map(func (a): return a.question_id)
	for q in quiz.get_questions():
		if !(q.id in shown): add_question(q)
	refresh_weights()
	update_extraordinary_phase()

## Track 1 while the 1st Test's questions aren't all solved, then track 2, then the Exam's.
func update_extraordinary_phase() -> void:
	var phase = 0
	if level_done(1):
		phase = 1
		if level_done(2): phase = 2
	if phase == extraordinary_phase: return
	extraordinary_phase = phase
	current_track = Soundtrack.play(Soundtrack.extraordinary_key(phase), $BGM, $MightBGM, 0.0, Soundtrack.quiz_key(0))
	if might_mode && has_might(): $MightTransition.play("might_start")

## Every usable question of that level was solved in this quiz (true if there are none).
func level_done(question_level: int) -> bool:
	var subject = quiz.get_subject()
	if subject == null: return true
	return subject.get_questions().all(func (q: Question):
		return q.level != question_level || q.get_quiz_types().is_empty() || q.id in solved_ids)
		

func redo() -> void:
	fetch_base_xp_measurements()
	apply_format()
	for child in $ScrollC/Elements/Attempts.get_children():
		child.queue_free()
	add_questions()
	might_mode = false
	panic_mode = false
	rush_mode = false
	solved_ids = []
	extraordinary_phase = -1
	correcting = false
	graded = false
	hurry = false
	PenMarks.speed_scale = 1.0
	patience = PATIENCE
	panic_delay.stop()
	ambushing = false
	ambush_pending = quiz.has_ambush_questions()
	rush_from = Quiz.RUSH_SECONDS
	$FocusLines.reset()
	unpin_ink()
	$AmbushIntro.reset()
	$RushLight/Anim.play("RESET")
	$TimeBar.set_warning(false)
	$MightBar.hide()
	if quiz.is_extraordinary():
		update_extraordinary_phase()
	else:
		current_track = Soundtrack.play_quiz(quiz.level, $BGM, $MightBGM)
	$Blood.hide()
	$TimeBar.reset()
	$Timer.start(quiz.end_time - quiz.start_time)
	var questions = quiz.get_questions()
	if quiz.is_extraordinary():
		patience = EXTRAORDINARY_PATIENCE
		start_panic(false)
	elif exam_panics() && $Timer.wait_time > EXAM_PANIC_AFTER.x + 1.0:
		panic_delay.start(randf_range(EXAM_PANIC_AFTER.x, minf(EXAM_PANIC_AFTER.y, $Timer.wait_time - 1.0)))
	if !panic_mode && questions.size() > 0 && questions[0].hit_streak > 0 && has_might():
		$MightTransition.play("might_start")
		$FocusLines.set_shown(true)
		might_mode = true
		$MightTimer.start(PATIENCE)
	$RushAnimation.reset()

## Freestyle keeps going: the next quiz, same subject and level. False if there's nothing to ask.
# ==============================================================================
# FORMAT — header, fields and footer from the quiz's QuizFormat. The nodes in Header/Footer
# are style samples: each kind of line copies one of them.
# ==============================================================================
const LINE_SAMPLES = {"small": "Header/Year", "text": "Header/SchoolName", "heading": "Header/Level",
	"title": "Header/SubjectTitle", "pair": "Header/Date", "emblem": "Header/Emblem", "bar": "Header/Bar"}
var field_edits: Dictionary = {}

func apply_format() -> void:
	var format = QuizFormat.find(quiz.format)
	for box in [$ScrollC/Elements/Header, $ScrollC/Elements/Footer]:
		for child in box.get_children():
			if child.has_meta("formatted"): child.queue_free()
			else: child.hide()
	field_edits = {}
	for line in format.header_lines: add_format_line($ScrollC/Elements/Header, line)
	for field in format.fields: add_format_line($ScrollC/Elements/Header, "field: " + field)
	for line in format.footer_lines: add_format_line($ScrollC/Elements/Footer, line)

## One line of the format; "field:" lines are blanks to write in.
func add_format_line(box: Control, line: String) -> void:
	var parsed = QuizFormat.parse(line)
	if parsed[0] != "field":
		box.add_child(make_format_line(line))
		return
	var field: String = parsed[1]
	# Hidden by the user's choice, unless something was already written there.
	if field.is_empty() || field_edits.has(field): return
	if Main.data.hide_quiz_fields && str(quiz.field_values.get(field, "")).is_empty(): return
	box.add_child(make_field(field))

func make_format_line(line: String) -> Control:
	var parsed = QuizFormat.parse(line)
	var node: Control = $ScrollC/Elements.get_node(LINE_SAMPLES[parsed[0]]).duplicate()
	node.set_meta("formatted", true)
	node.show()
	var text = QuizFormat.fill(parsed[1], quiz)
	match parsed[0]:
		"pair":
			node.get_node("Label").text = text.get_slice("|", 0).strip_edges()
			node.get_node("Duration").text = text.get_slice("|", 1).strip_edges() if text.contains("|") else ""
		"emblem", "bar": pass
		_: node.text = text
	return node

## "Label: ______" — what's written is saved with the quiz.
func make_field(field: String) -> Control:
	var row: HBoxContainer = $ScrollC/Elements/Header/Date.duplicate()
	row.set_meta("formatted", true)
	row.show()
	row.get_node("Label").text = field + ":"
	var sample: Label = row.get_node("Duration")
	var edit = LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text = str(quiz.field_values.get(field, ""))
	if sample.label_settings != null:
		edit.add_theme_font_override("font", sample.label_settings.font)
		edit.add_theme_font_size_override("font_size", sample.label_settings.font_size)
		edit.add_theme_color_override("font_color", sample.label_settings.font_color)
	edit.add_theme_color_override("caret_color", Color.BLACK)
	var style = StyleBoxFlat.new()
	style.draw_center = false
	style.border_width_bottom = 1
	style.border_color = Color(0, 0, 0, 0.5)
	for state in ["normal", "focus", "read_only"]: edit.add_theme_stylebox_override(state, style)
	row.add_child(edit)
	row.move_child(edit, sample.get_index())
	sample.queue_free()
	field_edits[field] = edit
	return row

func save_fields() -> void:
	for field in field_edits:
		quiz.field_values[field] = field_edits[field].text
		field_edits[field].editable = false

func make_new_quiz() -> bool:
	var next = Quiz.make(quiz.subject_id, quiz.level, {"format": quiz.format})
	if next == null: return false
	quiz = next
	streak += 1
	return true

# ==============================================================================
# PROFICIENCY GAUGE — how many of the test's questions reached the current tier.
# Tests 1 and 2 count their own level's questions; Exam, Recurrence and Extraordinary count
# levels 1, 2 and 4 (everything but dissertation questions). Other quizzes have no gauge.
# Once every question reached a tier, the gauge moves on to the next one.
# ==============================================================================
## [name, level that leaves the band]. The gauge is named after the band the questions are in
## and fills as they climb out of it: Initiation 1-3, Proficiency 4-6, Fluency 7-8,
## Expertise 9-10, Mastery 11-15 (full at 15).
const TIERS = [["Initiation", 4], ["Proficiency", 7], ["Fluency", 9], ["Expertise", 11], ["Mastery", 15]]
var tier:= 0

func gauge_levels() -> Array:
	match quiz.level:
		1: return [1]
		2: return [2]
		4, 5, 6: return [1, 2, 4]
	return []

func gauge_questions() -> Array:
	var subject = quiz.get_subject()
	if subject == null: return []
	var levels = gauge_levels()
	return subject.get_questions().filter(func (q: Question): return q.level in levels && !q.get_quiz_types().is_empty())

func count_at_tier(questions: Array, tier_index: int) -> int:
	return questions.filter(func (q: Question): return q.experience_level >= TIERS[tier_index][1]).size()

## The first tier not every question has reached (the last one if all are mastered).
func current_tier(questions: Array) -> int:
	for i in TIERS.size():
		if count_at_tier(questions, i) < questions.size(): return i
	return TIERS.size() - 1

func fetch_base_xp_measurements() -> void:
	var questions = gauge_questions()
	maximum_apprenticeship = questions.size()
	tier = current_tier(questions) if !questions.is_empty() else 0
	set_gauge(tier, count_at_tier(questions, tier))
	new_apprenticeship = 0.0

func set_gauge(tier_index: int, value: float) -> void:
	$ProficiencyPanel/ProficiencyV/Label.text = TIERS[tier_index][0]
	for bar in [$ProficiencyPanel/ProficiencyV/XP/New, $ProficiencyPanel/ProficiencyV/XP/Base]:
		bar.max_value = maxf(maximum_apprenticeship, 1)
		bar.value = value
	apprenticeship = value

func fetch_apprenticeship() -> float:
	return count_at_tier(gauge_questions(), tier)

func _on_button_pressed() -> void:
	if correcting || graded: return
	if ambush_pending && !rush_mode:
		$Timer.start(quiz.get_ambush_seconds() + 0.1)
		return
	if ambushing: return
	correcting = true
	get_viewport().gui_release_focus()
	$FocusLines.set_shown(false)
	$TimeBar.set_warning(false)

	might_mode = false
	rush_mode = false
	panic_mode = false
	panic_delay.stop()
	$RushArrowLoop.hide()
	$SkullRush.hide()
	$Blood2.hide()
	$RushArrowLoop/RushArrowAnim.stop()
	$RushLoop.stop()
	$Timer.stop()
	$TimeBar.stop()
	if !$Timer.is_stopped(): 
		return
	$MightTimer.stop()
	$MightTimer.wait_time = 0.01
	$MightBar.hide()
	$MightTransition.play("RESET")
	var grade = await correct_all()
	quiz.post_questions()
	quiz.saved_grade = grade
	save_fields()
	quiz.save()
	Main.report_quiz(quiz, grade, questions_corrected, questions_right)
	if quiz.is_in_journey():
		var journey = Main.data.get_journey(quiz.journey_id)
		if journey != null: journey.record(quiz, grade)
	Main.sync()
	show_grade(grade)
	if grade >= 19.995: Confetti.burst(self)
	$BGM.volume_db = bgm_volume
	$BGM.stream = load("res://audio/tracks/score_{rank}.ogg".format({"rank": rank_grade(grade)}))
	$BGM.play()
	
	$RushLight/Anim.play("RESET")
	show_break()
	
	# Proficiency
	new_apprenticeship = fetch_apprenticeship() if maximum_apprenticeship > 0 else apprenticeship
	print("Old proficiency is ", apprenticeship, " while new one is ", new_apprenticeship)
	if new_apprenticeship > apprenticeship:
		$ProficiencyAnimation.play("display")
		await $ProficiencyAnimation.animation_finished
		await get_tree().create_timer(2.0).timeout
		var tween = get_tree().create_tween()
		tween.tween_property($ProficiencyPanel/ProficiencyV/XP/New, "value", new_apprenticeship, 1.0)
		await tween.finished
		var tween2 = get_tree().create_tween()
		tween2.tween_property($ProficiencyPanel/ProficiencyV/XP/Base, "value", new_apprenticeship, 1.0)
		await tween2.finished
		tween.kill()
		tween2.kill()
		await get_tree().create_timer(2.0).timeout
		# Every question reached this tier: on to the next.
		if new_apprenticeship >= maximum_apprenticeship && tier < TIERS.size() - 1:
			tier += 1
			set_gauge(tier, fetch_apprenticeship())
			await get_tree().create_timer(2.0).timeout
		$ProficiencyAnimation.play("dispose")

# ==============================================================================
# LIVE CORRECTION — the music fades, then the pen corrects each question in turn (scrolling to
# it) and writes what it gave; the grade counts up as it goes. The score music plays at the end.
# ==============================================================================
var bgm_volume:= 0.0

## How the last correction went, for the learning report.
var questions_corrected:= 0
var questions_right:= 0

func correct_all() -> float:
	await fade_out_music()
	var grade = 0.0
	questions_corrected = 0
	questions_right = 0
	show_grade(0.0)
	var worth = question_points()
	for child in $ScrollC/Elements/Attempts.get_children():
		if !is_instance_valid(child) || !child.has_method("correct"): continue
		await scroll_to(child)
		var outcome: Dictionary = await child.correct(worth.get(child, -1.0))
		var points = worth.get(child, 0.0) * outcome.get("fraction", 1.0 if outcome["right"] else 0.0)
		questions_corrected += 1
		if outcome["right"]: questions_right += 1
		await child.write_score(points)
		grade += points
		show_grade(maxf(grade, 0.0))
		if !hurry: await get_tree().create_timer(0.2 / Main.data.correction_speed).timeout
	correcting = false
	graded = true
	PenMarks.speed_scale = 1.0
	return clampf(grade, 0.0, 20.0)

## What each question on the sheet is worth (of the 20): its weight's share, or an even share
## with the User setting off. The Extraordinary Exam is graded out of every question the
## subject has, so the ones not on the sheet keep their (average) share.
func question_points() -> Dictionary:
	var attempts = $ScrollC/Elements/Attempts.get_children().filter(func (child):
		return is_instance_valid(child) && !child.is_queued_for_deletion() && child.has_method("correct"))
	if attempts.is_empty(): return {}
	var weights = attempts.map(func (child): return child.weight() if Main.data.weighted_grades else 1.0)
	var total = 0.0
	for w in weights: total += w
	if quiz.is_extraordinary(): total *= maxf(quiz.total_questions, attempts.size()) / float(attempts.size())
	var res = {}
	for i in attempts.size(): res[attempts[i]] = 20.0 * weights[i] / maxf(total, 0.001)
	return res

## Writes each question's worth after its text (User setting), or takes it away.
func refresh_weights() -> void:
	var worth = question_points()
	for child in worth: child.show_weight(worth[child] if Main.data.show_question_weights else -1.0)

func fade_out_music() -> void:
	bgm_volume = $BGM.volume_db
	var might_volume = $MightBGM.volume_db
	var tween = create_tween().set_parallel()
	tween.tween_property($BGM, "volume_db", -40.0, MUSIC_FADE)
	tween.tween_property($MightBGM, "volume_db", -40.0, MUSIC_FADE)
	await tween.finished
	$BGM.stop()
	$MightBGM.stop()
	$BGM.volume_db = bgm_volume
	$MightBGM.volume_db = might_volume

func scroll_to(attempt: Control) -> void:
	var content: Control = $ScrollC/Elements
	var target = attempt.global_position.y - content.global_position.y - 60.0
	target = clampf(target, 0.0, maxf(content.size.y - $ScrollC.size.y, 0.0))
	if absf(target - $ScrollC.scroll_vertical) < 4.0: return
	if PenMarks.speed_scale > 50.0:
		$ScrollC.scroll_vertical = int(target)
		return
	var tween = create_tween()
	tween.tween_property($ScrollC, "scroll_vertical", int(target), 0.15 if hurry else 0.35 / Main.data.correction_speed)
	await tween.finished

func show_grade(grade: float) -> void:
	$Grade.text = ("%.2f" % grade).rstrip("0").rstrip(".").replace(".", ",")

func rank_grade(grade: float) -> String:
	if grade >= 19.9:
		return 's'
	elif grade >= 14.5:
		return 'a'
	elif grade >= 12.0:
		return 'b'
	elif grade >= 9.5:
		return 'c'
	elif grade >= 8.0:
		return 'd'
	elif grade >= 5.0:
		return 'e'
	elif grade >= 0.1:
		return 'f'
	else:
		return 'g'

func _on_timer_timeout() -> void:
	_on_button_pressed()

# ==============================================================================
# BREAK — after the correction. Freestyle counts down to the next quiz (or go now, or leave);
# a journey quiz is one shot, so it just offers the way back.
# ==============================================================================
func show_break() -> void:
	$Submit.hide()
	if quiz.is_in_journey():
		$EndBreak.text = "Back to Journey"
		$Countdown.hide()
		$Leave.hide()
		# On the phone the two share a row: alone, it takes the whole of it.
		if Main.is_mobile(): $EndBreak.offset_left = $Leave.offset_left
	else:
		$EndBreak.text = "Next Quiz"
		$BreakTimer.start(quiz.size() * 10.0)
		$Countdown.show()
		$Leave.show()
	$EndBreak.show()

func hide_break() -> void:
	$Submit.show()
	$EndBreak.hide()
	$Leave.hide()
	$Countdown.hide()

## System Back (Main.go_back): leaves once the quiz is graded; a quiz being taken stays.
func go_back() -> void:
	if graded && !correcting: _on_leave_pressed()
	else: Main.toast("Hand the quiz in first")

func _on_leave_pressed() -> void:
	$BreakTimer.stop()
	hide_break()
	Main.wipe_in()
	await Main.wipe_finished
	Main.go("journey" if quiz.is_in_journey() else "freestyle")

func stop_break() -> void:
	if quiz.is_in_journey():
		# A journey quiz is one shot: back to the journey.
		Main.wipe_in()
		await Main.wipe_finished
		Main.go("journey")
		return
	$Grade.text = ""
	hide_break()
	if !make_new_quiz():
		Main.wipe_in()
		await Main.wipe_finished
		Main.go("freestyle")
		return
	redo()

func _on_end_break_pressed() -> void:
	$BreakTimer.stop()
	$BreakTimer.timeout.emit()

func _on_might_timer_timeout() -> void:
	if panic_mode:
		_on_timer_timeout()
	elif might_mode && !rush_mode:
		$MightTransition.play("calm")
		$FocusLines.set_shown(false)
		might_mode = false
		$MightTimer.wait_time = 0.06


func _on_rush_loop_animation_finished(anim_name: StringName) -> void:
	$RushLoop.play(anim_name)


func _on_rush_arrow_anim_animation_finished(_anim_name: StringName) -> void:
	$RushArrowLoop/RushArrowAnim.play("loop")


func _on_anim_animation_finished(anim_name: StringName) -> void:
	if anim_name == "warn":
		$RushLight/Anim.play("warn")
