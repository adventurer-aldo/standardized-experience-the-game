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
## Negative grading: a wrong (not blank) answer takes off what a right one gives. Set by the quiz.
var negative:= false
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
## Table with Gap: the table is built from scratch.
const GAP_TABLE = preload("res://scenes/quiz/types/gap_table_attempt.gd")
## Open with Gap: fill in the blanks of the question's sentence.
const GAP_OPEN = preload("res://scenes/quiz/types/gap_open_attempt.gd")
var widget: Control
## null until solved, then the result (solving twice doesn't grade twice).
var result = null
## [answer index, alternative] gotten right, credited when graded.
var alt_hits: Array = []
## Nothing was answered (no text, or the widget left as it started). Known after solve().
var blank:= false
## The written answer drawn by hand (null with Legacy typing, or for widget types).
var hand: Handwriting
## The teacher's pen for this question's tick/cross and score.
var marks: PenMarks
## Open answers, once solved: what was written and which TextEdit line each came from.
var written: Array = []
var written_lines: Array = []
## How many spaces each written answer had before it on its line (so columns map back).
var written_offsets: Array = []
## Handwriting corrections to draw: {"kind": "right"/"wrong"/"missing", "line", "text"}, plus
## "from" (the column the strike starts at) on wrong ones.
var pending: Array = []
var corrections_played:= false

func a_text_has_changed(difference: int) -> void:
	add_to_might.emit(difference)

func set_description(text: String) -> void:
	if question.is_ambush:
		$ID/Number.text = "X. "
	else:
		$ID/Number.text = str(question.attempt_index + 1) + ". "
	$ID/Description.text = text
	description_text = text

## The question's text as set (without the weight shown after it).
var description_text:= ""
var type_icon: TypeIcon

## Shows what the question is worth after its text, "(1,5V)"; negative hides it.
func show_weight(points: float) -> void:
	var text = description_text
	if points >= 0.0: text += " (%sV)" % ("%.2f" % points).rstrip("0").rstrip(".").replace(".", ",")
	if type_icon != null && is_instance_valid(type_icon):
		type_icon.base_text = text
		type_icon.place()
	else:
		$ID/Description.text = text

## How much this question is worth, in answers: its type says (see the widgets' weight()), and
## open answers by length (AnswerCheck.text_weight).
func weight() -> float:
	if widget != null && widget.has_method("weight"): return widget.weight()
	return AnswerCheck.text_weight(question.answer.map(func (entry):
		return AnswerCheck.shortest(Array(entry.get("texts", []))) if entry is Dictionary else ""))

## The share of its points this question earns, -1 to 1: all or nothing for most (a wrong,
## not blank, answer losing them under negative grading); V/F choices count each alternative.
func score_fraction() -> float:
	if widget != null && widget.has_method("score_fraction"): return widget.score_fraction(negative)
	if result: return 1.0
	return -1.0 if negative && !blank else 0.0

func prepare(with_question: Question):
	question = with_question
	question_id = with_question.id
	var media = Question.load_mediaset(question.mediaset_id)
	var texture: Texture2D = media.images[0] if media != null && !media.images.is_empty() else null
	randomize()
	var questions = Array(with_question.question)
	questions.shuffle()
	set_description(questions[0])
	if negative: add_negative_badge()
	marks = PenMarks.attach($Correction)
	if compact:
		setup_compact(texture)
	elif texture != null:
		$Image.texture = texture
		$Image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		$Image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		resized.connect(fit_image)
	if media != null:
		add_media_controls(media)
	var gap_open = question.attempt_type in ["open", ""] && question.is_gap_open()
	if gap_open: set_description("Fill in the blanks.")
	type_icon = TypeIcon.attach($ID/Description, question.attempt_type if TYPE_WIDGETS.has(question.attempt_type) else "open")
	if TYPE_WIDGETS.has(question.attempt_type) || gap_open:
		$Attempt.hide()
		var widget_script = GAP_OPEN if gap_open \
			else GAP_TABLE if question.attempt_type == "table" && question.is_gap \
			else TYPE_WIDGETS[question.attempt_type]
		widget = widget_script.new()
		if gap_open:
			widget.hints = next_word_hints
			widget.compact = compact
		widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if "negative" in widget: widget.negative = negative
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
		if Main.data.handwriting():
			hand = Handwriting.attach($Attempt/Text)
	if lock_in:
		var lock_button = Button.new()
		lock_button.text = "Answer this one"
		lock_button.size_flags_horizontal = Control.SIZE_SHRINK_END
		lock_button.pressed.connect(func ():
			lock_button.disabled = true
			locked.emit(solve())
			play_corrections()
		)
		add_child(lock_button)
	# The teacher's pen draws over everything the question holds (a table's opaque cells would
	# otherwise hide a score or tick that reaches over them). Its offsets account for where it is.
	move_child($Correction, -1)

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
	elif widget.has_method("focus_first"): widget.focus_first()

func solve() -> bool:
	if result != null: return result
	AnswerCheck.synonyms = Synonyms.for_subject(question.subject_id)
	if widget != null:
		# Blank widgets still show their answers; their empty texts never reach alts or synonyms.
		blank = widget.has_method("is_blank") && widget.is_blank()
		var widget_result: bool = widget.solve() && !blank
		var picked = widget.get_attempt() if widget.has_method("get_attempt") else []
		if widget.has_method("get_alt_hits"): alt_hits = widget.get_alt_hits()
		return finish(widget_result, picked)
	# Blank lines (e.g. a trailing newline) are not attempts.
	written = []
	written_lines = []
	written_offsets = []
	var lines: PackedStringArray = $Attempt.fetch()
	for i in lines.size():
		if lines[i].strip_edges().is_empty(): continue
		written.append(lines[i].strip_edges())
		written_lines.append(i)
		written_offsets.append(lines[i].length() - lines[i].strip_edges(true, false).length())
	# Each answer is a list of accepted alternatives, kept in their original case.
	var answers: Array = question.answer.map(func (answer: Dictionary): return answer["texts"])
	pending = []
	blank = written.is_empty()

	var res: bool
	if blank:
		# Nothing to check: just show what the answers were.
		res = false
		for j in answers.size():
			mark_missing(shown_alt(j, "", answers[j]))
	elif question.is_order:
		res = correct_in_order(written, answers)
	else:
		res = correct_in_any_order(written, answers)

	if hand != null:
		$Attempt/Text.editable = false
		$Attempt/Text.release_focus()
	else:
		$Attempt/Text.hide()
	return finish(res, written)

## Whether nothing has been answered yet (before solving).
func is_blank() -> bool:
	if widget != null: return widget.has_method("is_blank") && widget.is_blank()
	return $Attempt/Text.text.strip_edges().is_empty()

# ------------------------------------------------------------------------------
# Marks: typed answers show them as text right away; handwritten ones are drawn by the pen.
# ------------------------------------------------------------------------------
func mark_right(i: int) -> void:
	if hand == null: $Attempt.tick(written[i])
	else: pending.append({"kind": "right", "line": written_lines[i], "text": ""})

## Strikes attempt i from its first word that fits none of `alts` (all of it with no alts).
func mark_wrong(i: int, right_text: String, alts: Array = []) -> void:
	if i >= written.size():
		mark_missing(right_text)
		return
	var from = AnswerCheck.wrong_from(written[i], alts, question.is_strict)
	if hand == null: $Attempt.cross(written[i], right_text, from)
	else: pending.append({"kind": "wrong", "line": written_lines[i], "text": right_text, "from": written_offsets[i] + from})

func mark_missing(right_text: String) -> void:
	if right_text.strip_edges().is_empty(): return
	if hand == null: $Attempt.cross("", right_text)
	else: pending.append({"kind": "missing", "line": -1, "text": right_text})

## Solves (if it wasn't yet) and draws the corrections. Returns {"right", "blank"}.
## `points`: what the question is worth, so itemized types can write each part's share.
func correct(points:= -1.0) -> Dictionary:
	if widget != null && "points" in widget: widget.points = points
	var right = solve()
	await play_corrections()
	return {"right": right, "blank": blank, "fraction": score_fraction()}

## The pen goes over the answer: ticks and strikes per line (handwriting), the right answers
## written underneath, then this question's tick or cross.
func play_corrections() -> void:
	if corrections_played || result == null: return
	corrections_played = true
	if hand != null:
		var scale = hand.px / Handwriting.BASE_PX
		var to_write: Array = []
		for item in pending:
			match item["kind"]:
				"right":
					await hand.marks.tick(hand.line_end(item["line"]) + Vector2(12, -6) * scale, 24.0 * scale)
				"wrong":
					for segment in hand.line_segments(item["line"], item["from"]):
						var lift = Vector2(0, -4.5 * hand.px)
						await hand.marks.strike(segment[0] + lift + Vector2(-3, 0), segment[1] + lift + Vector2(3, 0))
					if !item["text"].is_empty(): to_write.append(item["text"])
				"missing":
					to_write.append(item["text"])
		# Long answers wrap so they stay on the paper.
		var write_px = hand.px * 0.9
		var width = hand.right_edge() - hand.margin(SIDE_LEFT) - 12.0
		var lines: Array = []
		for text in to_write: lines.append_array(Hershey.wrap(text, write_px, width))
		var spots = hand.reserve_rows(lines.size())
		for k in lines.size():
			await hand.marks.write(lines[k], spots[k] + Vector2(6, 0), write_px)
	if widget != null && widget.has_method("play_marks"): await widget.play_marks()
	var spot = mark_spot()
	if result: await marks.tick(spot, 34.0, PenMarks.RED)
	# Partly right (V/F or table cells, each worth its share): no cross, the score says how much.
	elif score_fraction() <= 0.0: await marks.cross(spot, 30.0, PenMarks.RED)

## Where the question's tick/cross goes, in $Correction's coordinates (types may override it
## with mark_position(), in this attempt's coordinates).
func mark_spot() -> Vector2:
	var at = Vector2(size.x - 130, $ID.position.y + 14)
	if widget != null && widget.has_method("mark_position"): at = widget.mark_position()
	return at - $Correction.position

## Where the score is written (its baseline's left end), in $Correction's coordinates.
## Types may say otherwise with score_position(), in this attempt's coordinates.
func score_spot() -> Vector2:
	var at = Vector2(size.x - 80, $ID.position.y + 26)
	if widget != null && widget.has_method("score_position"): at = widget.score_position()
	return at - $Correction.position

## Writes how much this question gave ("+1,33", "−1,33" or "0") and circles it.
func write_score(points: float) -> void:
	var text = PenMarks.points_text(points)
	var at = score_spot()
	await marks.write(text, at, 1.3)
	var width = PenMarks.text_width(text, 1.3)
	await marks.circle(Rect2(at + Vector2(0, -16), Vector2(width, 22)))

## Negative grading: a small red "!" jotted by hand, hovering at the question number's corner
## (it takes no room in the line).
func add_negative_badge() -> void:
	var badge = NegativeMark.new()
	badge.tooltip_text = "Negative grading: a wrong answer here takes points off (a blank one doesn't)."
	badge.seed_value = question.id
	$ID/Number.add_child(badge)
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.position = Vector2(-4, -10)

class NegativeMark extends Control:
	var seed_value:= 0
	var strokes: Array = []

	func _ready() -> void:
		size = Vector2(16, 28)
		custom_minimum_size = size
		mouse_filter = Control.MOUSE_FILTER_PASS
		var rng = RandomNumberGenerator.new()
		rng.seed = hash(seed_value)
		# A quick downstroke, a little bowed and slanted, and the dot under it.
		var lean = rng.randf_range(1.5, 4.0)
		var bow = rng.randf_range(-1.2, 1.2)
		var bar = PackedVector2Array()
		for k in 6:
			var t = k / 5.0
			bar.append(Vector2(8.0 + lean * (1.0 - t) + sin(t * PI) * bow, 2.0 + t * 15.0))
		strokes = [bar]
		var dot = Vector2(8.0 + rng.randf_range(-0.8, 0.8), 23.5)
		strokes.append(PackedVector2Array([dot, dot + Vector2(rng.randf_range(0.6, 1.4), rng.randf_range(0.3, 1.0))]))

	func _draw() -> void:
		var bar: PackedVector2Array = strokes[0]
		# Pressed harder at the top, lifting off toward the bottom.
		for k in bar.size() - 1:
			draw_line(bar[k], bar[k + 1], PenMarks.RED, lerpf(3.4, 1.6, k / float(bar.size() - 1)), true)
		draw_polyline(strokes[1], PenMarks.RED, 3.2, true)
		draw_circle(strokes[1][0], 1.7, PenMarks.RED)

## Grades, then keeps what was answered with the quiz's copy of the question.
func finish(res: bool, attempted: Array) -> bool:
	result = res
	grade(res)
	question.attempt = attempted
	question.attempt_correct = res
	var copy_path: String = question.get_meta("secure_path", question.resource_path)
	if copy_path.begins_with("user://quizzes/"):
		if copy_path.ends_with(SecureStore.EXT): SecureStore.save_question(question, copy_path)
		else: ResourceSaver.save(question, copy_path, ResourceSaver.FLAG_COMPRESS)
	return res

func grade(res: bool) -> bool:
	$Edit.show()
	var original = question.get_subject().get_question(question.id) if counts && question.get_subject() != null else null
	if original != null:
		for alt_hit in alt_hits:
			original.record_alt_hit(alt_hit[0], alt_hit[1])
	if res:
		if original != null: original.hit(in_journey)
	else:
		if original != null: original.miss(in_journey)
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
	# Synonyms only once no alternative matched as written.
	var synonyms = AnswerCheck.synonyms
	if synonyms != null && !synonyms.is_empty():
		for alt in alts:
			if synonyms.phrase_match(attempt, alt, question.is_strict): return alt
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
			mark_wrong(i, "")
		elif is_match(attempt, answers[i]):
			alt_hits.push_back([i, matched_alt(attempt, answers[i])])
			mark_right(i)
		else:
			all_right = false
			mark_wrong(i, shown_alt(i, attempt, answers[i]), answers[i])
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
			mark_right(i)
		elif missing.is_empty():
			mark_wrong(i, "")
		else:
			# Show the unwritten answer this wrong attempt most resembles.
			var scores = missing.map(func (j: int): return similarity(attempts[i], closest_alt(attempts[i], answers[j])))
			var j: int = missing.pop_at(scores.find(scores.max()))
			mark_wrong(i, shown_alt(j, attempts[i], answers[j]), answers[j])
	for j in missing:
		mark_missing(shown_alt(j, "", answers[j]))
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
