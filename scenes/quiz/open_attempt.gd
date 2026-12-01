extends VBoxContainer

@export var id:= 0
@export var question_id:= 0
@export var question: Question
@export var edit_shortcut: PackedScene

signal add_to_might(value: int)
## Compact mode: Enter was pressed to answer.
signal submitted
## Lock-in mode: this question was answered on its own (true if right).
signal locked(correct: bool)

## Practice (level 0): faintly show the next word while the answer is on the right track.
var next_word_hints:= false
## Journey quizzes level questions differently (see Question.hit/miss).
var in_journey:= false
## Off for surprise questions that shouldn't affect leveling.
var counts:= true
## Speech: one long answer, right when close enough rather than exact.
var speech:= false
const SPEECH_CLOSENESS = 0.85
## Small version (pop quiz): image behind a button, long questions cut with "...",
## Enter answers.
var compact:= false
## Each question gets its own button to answer it right away (Extraordinary Exam).
var lock_in:= false
## The tallest an image may be.
const MAX_IMAGE_HEIGHT = 620.0
## Lines of question shown in compact mode before "...".
const COMPACT_LINES = 2

## Non-open types are built in code and take the place of the written answer box.
const TYPE_WIDGETS = {
	"choice": preload("res://scenes/quiz/types/choice_attempt.gd"),
	"connect": preload("res://scenes/quiz/types/match_attempt.gd"),
	"table": preload("res://scenes/quiz/types/table_attempt.gd"),
	"label": preload("res://scenes/quiz/types/label_attempt.gd"),
	"schema": preload("res://scenes/quiz/types/schema_attempt.gd"),
}
var widget: Control
## null until solved, then the result (solving twice doesn't grade twice).
var result = null
## [answer index, alternative] gotten right, credited when graded.
var alt_hits: Array = []

func a_text_has_changed(difference: int) -> void:
	add_to_might.emit(difference)

func set_description(text: String) -> void:
	if question.is_ambush:
		$ID/Number.text = "X. "
	else:
		$ID/Number.text = str(question.attempt_index + 1) + ". "
	$ID/Description.text = text

func prepare(with_question: Question):
	question = with_question
	question_id = with_question.id
	var media = Question.load_mediaset(question.mediaset_id)
	var texture: Texture2D = media.images[0] if media != null && !media.images.is_empty() else null
	randomize()
	var questions = Array(with_question.question)
	questions.shuffle()
	set_description(questions[0])
	if compact:
		setup_compact(texture)
	elif texture != null:
		$Image.texture = texture
		$Image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		$Image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		resized.connect(fit_image)
	if media != null:
		add_media_controls(media)
	if TYPE_WIDGETS.has(question.attempt_type):
		$Attempt.hide()
		widget = TYPE_WIDGETS[question.attempt_type].new()
		widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(widget)
		move_child(widget, $Attempt.get_index() + 1)
		widget.setup(question)
		widget.add_to_might.connect(a_text_has_changed)
	else:
		if next_word_hints:
			add_next_word_hints()
		if question.is_order:
			OrderBadges.attach($Attempt/Text)
		if compact:
			$Attempt/Text.gui_input.connect(_on_compact_text_input)
	if lock_in:
		var lock_button = Button.new()
		lock_button.text = "Answer this one"
		lock_button.size_flags_horizontal = Control.SIZE_SHRINK_END
		lock_button.pressed.connect(func ():
			lock_button.disabled = true
			locked.emit(solve())
		)
		add_child(lock_button)

## Sounds get a play button; videos play inline (or in a modal when compact).
func add_media_controls(media: Mediaset) -> void:
	var box = HBoxContainer.new()
	for stream in media.sounds:
		if stream != null: box.add_child(MediaView.sound_button(stream))
	for video in media.videos:
		if video == null: continue
		if compact:
			var open = Button.new()
			open.text = "▶ Video"
			open.pressed.connect(func ():
				var modal = Modal.open(self, "Video")
				modal.body.add_child(MediaView.video_player(video, get_viewport_rect().size * 0.7)))
			box.add_child(open)
		else:
			box.add_child(MediaView.video_player(video, Vector2(size.x if size.x > 0 else 640, 360)))
	if box.get_child_count() == 0:
		box.queue_free()
		return
	if compact: $ID.add_child(box)
	else:
		add_child(box)
		move_child(box, $Image.get_index() + 1)

## Image as wide as the question allows, never bigger than the image itself.
func fit_image() -> void:
	var texture = $Image.texture
	if texture == null || size.x <= 0: return
	var width = minf(texture.get_width(), size.x)
	var height = width * texture.get_height() / float(texture.get_width())
	height = minf(height, MAX_IMAGE_HEIGHT)
	if !is_equal_approx($Image.custom_minimum_size.y, height):
		$Image.custom_minimum_size = Vector2(0, height)

func setup_compact(texture: Texture2D) -> void:
	$Image.hide()
	var description: Label = $ID/Description
	description.max_lines_visible = COMPACT_LINES
	var more = Button.new()
	more.text = "..."
	more.tooltip_text = "Show the whole question"
	more.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	more.hide()
	more.pressed.connect(func ():
		description.max_lines_visible = -1
		more.hide()
	)
	$ID.add_child(more)
	# Line count is only known after layout.
	description.resized.connect(func ():
		more.visible = description.max_lines_visible > 0 && description.get_line_count() > COMPACT_LINES)
	if texture != null:
		var show_image = Button.new()
		show_image.text = "🖼 Image"
		show_image.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		show_image.pressed.connect(func (): Modal.show_texture(self, texture))
		$ID.add_child(show_image)

func _on_compact_text_input(event: InputEvent) -> void:
	if event is InputEventKey && event.pressed && !event.echo && !event.shift_pressed \
			&& event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		$Attempt/Text.accept_event()
		submitted.emit()

func add_next_word_hints() -> void:
	var text_edit: TextEdit = $Attempt/Text
	NextWordHint.attach(text_edit, func (line: int) -> Array:
		var answers: Array = question.answer.map(func (answer: Dictionary): return answer["texts"])
		if question.is_order:
			return answers[line] if line < answers.size() else []
		var all: Array = []
		for alts in answers: all.append_array(alts)
		return all
	)

func focus_answer() -> void:
	if widget == null: $Attempt/Text.grab_focus()

func solve() -> bool:
	if result != null: return result
	if widget != null:
		var widget_result: bool = widget.solve()
		var picked = widget.get_attempt() if widget.has_method("get_attempt") else []
		return finish(widget_result, picked)
	# Blank lines (e.g. a trailing newline) are not attempts.
	var attempts: Array = Array($Attempt.fetch()) \
		.map(func (attempt: String): return attempt.strip_edges()) \
		.filter(func (attempt: String): return !attempt.is_empty())
	# Each answer is a list of accepted alternatives, kept in their original case.
	var answers: Array = question.answer.map(func (answer: Dictionary): return answer["texts"])

	var res: bool
	if question.is_order:
		res = correct_in_order(attempts, answers)
	else:
		res = correct_in_any_order(attempts, answers)

	$Attempt/Text.hide()
	return finish(res, attempts)

## Grades, then keeps what was answered with the quiz's copy of the question.
func finish(res: bool, attempted: Array) -> bool:
	result = res
	grade(res)
	question.attempt = attempted
	question.attempt_correct = res
	if question.resource_path.begins_with("user://quizzes/"):
		ResourceSaver.save(question, question.resource_path, ResourceSaver.FLAG_COMPRESS)
	return res

func grade(res: bool) -> bool:
	$Edit.show()
	var original = question.get_subject().get_question(question.id) if counts && question.get_subject() != null else null
	if original != null:
		for alt_hit in alt_hits:
			original.record_alt_hit(alt_hit[0], alt_hit[1])
	if res:
		if original != null: original.hit(in_journey)
		$Correction/Tick.show()
	else:
		if original != null: original.miss(in_journey)
		$Correction/Cross.show()
	return res

func edit() -> void:
	var subject = question.get_subject()
	if subject == null: return
	var edit_scene = edit_shortcut.instantiate()
	edit_scene.subject_id = question.subject_id
	edit_scene.title = subject.title
	edit_scene.silence = true
	get_tree().current_scene.add_child(edit_scene)
	edit_scene.on_edit_pressed(question.id)

# ==============================================================================
# CORRECTION
# ==============================================================================
# Comparison form of a text. Only used to compare; never shown to the player.
func comparable(text: String) -> String:
	text = text.strip_edges()
	return text if question.is_strict else text.to_lower()

## The alternative `attempt` counts as, or "" if none.
func matched_alt(attempt: String, alts: Array) -> String:
	var target = comparable(attempt)
	if target.is_empty(): return ""
	for alt in alts:
		if comparable(alt) == target: return alt
	if speech:
		for alt in alts:
			if comparable(alt).similarity(target) >= SPEECH_CLOSENESS: return alt
	return ""

func is_match(attempt: String, alts: Array) -> bool:
	return !matched_alt(attempt, alts).is_empty()

func similarity(attempt: String, alt: String) -> float:
	return alt.to_lower().similarity(attempt.to_lower())

# The alternative (in its original case) that looks most like what was written.
func closest_alt(attempt: String, alts: Array) -> String:
	var best: String = alts[0]
	if attempt.is_empty(): return best
	for alt in alts:
		if similarity(attempt, alt) > similarity(attempt, best): best = alt
	return best

## What a correction shows for answer `j`: the alternative last gotten right (reinforcing what's
## being learned), else the one most like what was written.
func shown_alt(j: int, attempt: String, alts: Array) -> String:
	var preferred = question.preferred_alt(j, alts)
	return preferred if !preferred.is_empty() else closest_alt(attempt, alts)

# Attempt i must match answer i.
func correct_in_order(attempts: Array, answers: Array) -> bool:
	var all_right = attempts.size() == answers.size()
	for i in range(maxi(attempts.size(), answers.size())):
		var attempt: String = attempts[i] if i < attempts.size() else ""
		if i >= answers.size():
			$Attempt.cross(attempt, "")
		elif is_match(attempt, answers[i]):
			alt_hits.push_back([i, matched_alt(attempt, answers[i])])
			$Attempt.tick(attempt)
		else:
			all_right = false
			$Attempt.cross(attempt, shown_alt(i, attempt, answers[i]))
	return all_right

# Any attempt may match any answer, each answer used once.
func correct_in_any_order(attempts: Array, answers: Array) -> bool:
	# answer_owner[j] is the attempt matched to answer j, or -1.
	var answer_owner: Array = []
	answer_owner.resize(answers.size())
	answer_owner.fill(-1)
	for i in range(attempts.size()):
		assign_attempt(i, attempts, answers, answer_owner, {})
	for j in answers.size():
		if answer_owner[j] != -1:
			alt_hits.push_back([j, matched_alt(attempts[answer_owner[j]], answers[j])])

	var missing: Array = range(answers.size()).filter(func (j: int): return answer_owner[j] == -1)
	var all_right = missing.is_empty() && attempts.size() == answers.size()

	for i in range(attempts.size()):
		if answer_owner.has(i):
			$Attempt.tick(attempts[i])
		elif missing.is_empty():
			$Attempt.cross(attempts[i], "")
		else:
			# Show the unwritten answer this wrong attempt most resembles.
			var scores = missing.map(func (j: int): return similarity(attempts[i], closest_alt(attempts[i], answers[j])))
			var j: int = missing.pop_at(scores.find(scores.max()))
			$Attempt.cross(attempts[i], shown_alt(j, attempts[i], answers[j]))
	for j in missing:
		$Attempt.cross("", shown_alt(j, "", answers[j]))
	return all_right

# Bipartite matching step: try to give attempt i an answer, moving earlier
# attempts to their other matching answers if needed. Without this, an attempt
# matching an alt shared by two answers could steal the one another attempt needed.
func assign_attempt(i: int, attempts: Array, answers: Array, answer_owner: Array, visited: Dictionary) -> bool:
	for j in range(answers.size()):
		if visited.has(j) || !is_match(attempts[i], answers[j]): continue
		visited[j] = true
		if answer_owner[j] == -1 || assign_attempt(answer_owner[j], attempts, answers, answer_owner, visited):
			answer_owner[j] = i
			return true
	return false
