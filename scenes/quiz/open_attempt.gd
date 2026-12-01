extends VBoxContainer

@export var id:= 0
@export var question_id:= 0
@export var question: Question
@export var edit_shortcut: PackedScene

signal add_to_might(value: int)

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
	if question.has_media(): 
		$Image.texture = question.get_mediaset().images[0]
	randomize()
	var questions = Array(with_question.question)
	questions.shuffle()
	set_description(questions[0])

func solve() -> bool:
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
	$Edit.show()
	if res:
		question.get_subject().get_question(question.id).hit()
		$Correction/Tick.show()
	else:
		question.get_subject().get_question(question.id).miss()
		$Correction/Cross.show()
	return res

func edit() -> void:
	var edit_scene = edit_shortcut.instantiate()
	edit_scene.subject_id = question.subject_id
	edit_scene.load_saved_questions = false
	edit_scene.silence = true
	add_child(edit_scene)
	edit_scene.on_edit_pressed(question.id)

# ==============================================================================
# CORRECTION
# ==============================================================================
# Comparison form of a text. Only used to compare; never shown to the player.
func comparable(text: String) -> String:
	text = text.strip_edges()
	return text if question.is_strict else text.to_lower()

func is_match(attempt: String, alts: Array) -> bool:
	var target = comparable(attempt)
	return alts.any(func (alt: String): return comparable(alt) == target)

func similarity(attempt: String, alt: String) -> float:
	return alt.to_lower().similarity(attempt.to_lower())

# The alternative (in its original case) that looks most like what was written.
func closest_alt(attempt: String, alts: Array) -> String:
	var best: String = alts[0]
	if attempt.is_empty(): return best
	for alt in alts:
		if similarity(attempt, alt) > similarity(attempt, best): best = alt
	return best

# Attempt i must match answer i.
func correct_in_order(attempts: Array, answers: Array) -> bool:
	var all_right = attempts.size() == answers.size()
	for i in range(maxi(attempts.size(), answers.size())):
		var attempt: String = attempts[i] if i < attempts.size() else ""
		if i >= answers.size():
			$Attempt.cross(attempt, "")
		elif is_match(attempt, answers[i]):
			$Attempt.tick(attempt)
		else:
			all_right = false
			$Attempt.cross(attempt, closest_alt(attempt, answers[i]))
	return all_right

# Any attempt may match any answer, each answer used once.
func correct_in_any_order(attempts: Array, answers: Array) -> bool:
	# answer_owner[j] is the attempt matched to answer j, or -1.
	var answer_owner: Array = []
	answer_owner.resize(answers.size())
	answer_owner.fill(-1)
	for i in range(attempts.size()):
		assign_attempt(i, attempts, answers, answer_owner, {})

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
			$Attempt.cross(attempts[i], closest_alt(attempts[i], answers[j]))
	for j in missing:
		$Attempt.cross("", answers[j][0])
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
