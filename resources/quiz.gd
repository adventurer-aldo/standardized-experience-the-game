@tool
extends Resource
class_name Quiz

@export var id:= 0
@export var subject_id:= 0
@export var level:= 0
@export var start_time:= 0.0
@export var end_time:= 0.0
@export var journey_id:= 0
@export var saved_grade:= -1.0
@export var should_ambush:= true
@export var template:= 0
## Kept so the quiz still makes sense if the subject is deleted.
@export var subject_title:= ""
## Extraordinary Exam: every usable question of the subject (the grade is out of all of them).
@export var total_questions:= 0
## The sheet's look (a QuizFormat name) and what was written in its fields.
@export var format:= QuizFormat.DEFAULT
@export var field_values: Dictionary = {}

## Chance a quiz that allows it gets ambush questions.
const AMBUSH_CHANCE = 1.0 / 3.0
## The Recurrence Exam ambushes more often, with more questions, and earlier.
const RECURRENCE_AMBUSH_CHANCE = 2.0 / 3.0
const AMBUSH_SIZE = 4
## The Recurrence's ambush is part of its question count (QUESTION_COUNTS), not on top of it.
const RECURRENCE_AMBUSH_SIZE = Vector2i(10, 25)
## How many questions a quiz asks, by level: [fewest, most]. Ambush questions come on top,
## except in the Recurrence, whose ambush is part of the count.
const QUESTION_COUNTS = {0: Vector2i(5, 10), 1: Vector2i(9, 15), 2: Vector2i(9, 15),
	3: Vector2i(11, 20), 4: Vector2i(15, 30), 5: Vector2i(50, 75)}
const DEFAULT_QUESTION_COUNT = Vector2i(11, 20)
## Ambush questions planned when the quiz was made (Recurrence: taken out of its count).
var planned_ambush:= 0
## Seconds left when the rush (or the ambush) starts.
const RUSH_SECONDS = 90.0
const RECURRENCE_AMBUSH_SECONDS = 240.0
## An ambush needs at least this much quiet time before the rush; a shorter quiz (capped by the
## journey stage's deadline) gets its ambush questions from the start and a plain rush instead.
const AMBUSH_MIN_CALM = 30.0
## A journey quiz capped by its stage's deadline still lasts at least this long.
const MIN_DURATION = 10.0
## Practice (level 0) only asks questions below this experience_level.
const PRACTICE_MAX_EXPERIENCE = 3

## The one place quizzes are made (freestyle, the quiz's "next" loop and journeys).
## `options` sets any Quiz property (journey_id, journey_test, mini_test, question_levels,
## speech, format). Saved and made the last quiz, which the quiz scene plays. Null if the
## subject has nothing to ask at this level.
static func make(subject_id: int, quiz_level: int, options:= {}) -> Quiz:
	var quiz = Quiz.new()
	quiz.subject_id = subject_id
	quiz.level = quiz_level
	for key in options: quiz.set(key, options[key])
	if quiz.is_in_journey() && !options.has("format"): quiz.format = "exam_sheet"
	elif !options.has("format"): quiz.format = Main.data.quiz_format
	if quiz.get_subject() == null: return null
	if !quiz.is_extraordinary() && quiz.get_filtered_questions(!quiz.is_in_journey()).is_empty(): return null
	quiz.id = Main.data.next_quiz_id()
	quiz.create()
	var ambushed = quiz.allows_ambush() && randf() < quiz.get_ambush_chance()
	if ambushed: quiz.planned_ambush = quiz.roll_ambush_size()
	if !quiz.generate():
		quiz.delete()
		return null
	if ambushed:
		quiz.generate_ambush_questions(quiz.has_time_for_ambush())
	quiz.save()
	return quiz

@export_category("Journey")
## Which Chair test this quiz grades (see Chair.TESTS). Empty outside journeys.
@export var journey_test: StringName
## 1 or 2: only that mini test's questions (tagged MT1/MT2, or MT + that level).
@export var mini_test:= 0
## When not empty, overrides which question levels `level` picks from.
@export var question_levels: Array = []
## Speech dissertation: long typed answers, next-word hints, graded by closeness.
@export var speech:= false

func is_in_journey() -> bool:
	return journey_id > 0

## The name shown in the quiz header.
func get_title() -> String:
	if is_in_journey() && Chair.TESTS.has(journey_test):
		return Chair.TESTS[journey_test].label
	return Soundtrack.QUIZ_LEVELS[level] if level < Soundtrack.QUIZ_LEVELS.size() else "Quiz"

## Minutes a journey quiz lasts, by test. Freestyle quizzes last FREESTYLE_MINUTES.
const JOURNEY_MINUTES = {&"first": 9, &"second": 9, &"reposition": 9, &"mini_test_1": 12,
	&"mini_test_2": 12, &"dissertation": 12, &"exam": 15, &"recurrence": 10, &"extraordinary": 240}
const FREESTYLE_MINUTES = 10
## Exams (level 4) last this long in freestyle too.
const EXAM_MINUTES = 15
## Extraordinary starts with this many questions that have no parents.
const EXTRAORDINARY_START = 10

func is_extraordinary() -> bool:
	return level == Soundtrack.EXTRAORDINARY_LEVEL

func get_duration() -> float:
	if is_in_journey(): return JOURNEY_MINUTES.get(journey_test, FREESTYLE_MINUTES) * 60.0
	return (EXAM_MINUTES if level == 4 else FREESTYLE_MINUTES) * 60.0

## The full duration, cut short when a timed journey's stage closes before the quiz would end.
func get_capped_duration() -> float:
	var duration = get_duration()
	if !is_in_journey(): return duration
	var journey = Main.data.get_journey(journey_id)
	if journey == null || journey.mode != Journey.Mode.TIMED || journey.is_finished(): return duration
	return clampf(journey.get_seconds_left(), MIN_DURATION, duration)

## Whether there's calm enough before the rush for an ambush to surprise anyone.
func has_time_for_ambush() -> bool:
	return end_time - start_time >= get_ambush_seconds() + AMBUSH_MIN_CALM

func is_recurrence() -> bool:
	return level == 5 || journey_test == &"recurrence"

## Seconds left when the ambush comes.
func get_ambush_seconds() -> float:
	return RECURRENCE_AMBUSH_SECONDS if is_recurrence() else RUSH_SECONDS

func get_ambush_chance() -> float:
	return RECURRENCE_AMBUSH_CHANCE if is_recurrence() else AMBUSH_CHANCE

## Which levels ambush is set in the User screen (never the Extraordinary). Journey ambushes
## only bring questions of the tests seen so far, and mini tests / dissertations get none.
func allows_ambush() -> bool:
	if is_extraordinary() || !(level in Main.data.ambush_levels): return false
	return !is_in_journey() || !get_ambush_levels().is_empty()

func get_ambush_levels() -> Array:
	match journey_test:
		&"first": return [1]
		&"second": return [1, 2]
		&"reposition": return [1, 2] if 2 in question_levels else [1]
		&"exam", &"recurrence": return [1, 2, 4]
	return []

func get_subject() -> Subject:
	var path = "user://subjects/" + str(subject_id).lpad(10, '0') + ".tres"
	return ResourceLoader.load(path) if FileAccess.file_exists(path) else null

func get_subject_title() -> String:
	var subject = get_subject()
	return subject.title if subject != null else subject_title

func get_dir_path() -> String:
	return "user://quizzes/" + str(id).lpad(10, '0')

func get_file_path() -> String:
	return get_dir_path() + '.tres'

func create() -> void:
	start_time = Time.get_unix_time_from_system()
	end_time = start_time + get_capped_duration()
	if get_subject() != null: subject_title = get_subject().title
	DirAccess.make_dir_recursive_absolute(get_dir_path())
	save()

func delete() -> void:
	var one = DirAccess.remove_absolute(get_dir_path())
	var two = DirAccess.remove_absolute(get_file_path())
	print("Attempted deletion of Quiz ID#{id}. Codes: {one} | {two}".format({"id": id, "one": one, "two": two}))
	
func save() -> void:
	return ResourceSaver.save(self, get_file_path(), ResourceSaver.FLAG_COMPRESS)

func generate() -> bool:
	randomize()
	if is_extraordinary(): return generate_extraordinary()
	var questions = get_filtered_questions(!(journey_id > 0))
	
	# Give priority to questions with a miss streak
	questions.sort_custom(func (question_a: Question, question_b: Question):
		return question_a.miss_streak > question_b.miss_streak
	)
	var count: Vector2i = QUESTION_COUNTS.get(level, DEFAULT_QUESTION_COUNT)
	var amount = randi_range(count.x, count.y)
	# The Recurrence's ambush is part of its count.
	if is_recurrence(): amount = maxi(amount - planned_ambush, 1)
	if speech: amount = 1 + randi() % 3
	questions = questions.slice(0, amount)
	questions.shuffle()
	for question in questions:
		question.is_ambush = false
		move_question_to_quiz(question, questions.find(question))
	return questions.size() > 0

## Every question counts; it starts with the first ones that have no parents.
func generate_extraordinary() -> bool:
	var usable = get_subject().get_questions().filter(func (q: Question): return !q.get_quiz_types().is_empty())
	total_questions = usable.size()
	var roots = usable.filter(func (q: Question): return q.parents.is_empty())
	roots.sort_custom(func (a: Question, b: Question): return a.id < b.id)
	roots = roots.slice(0, EXTRAORDINARY_START)
	for i in roots.size():
		roots[i].is_ambush = false
		move_question_to_quiz(roots[i], i)
	save()
	return !roots.is_empty()

## Questions not in the quiz yet whose parents were all solved (ids in `solved_ids`).
func get_unlocked_children(solved_ids: Array, in_quiz_ids: Array) -> Array[Question]:
	var res: Array[Question] = []
	for q in get_subject().get_questions():
		if q.parents.is_empty() || q.id in in_quiz_ids || q.get_quiz_types().is_empty(): continue
		if q.parents.all(func (p): return int(p) in solved_ids): res.push_back(q)
	res.sort_custom(func (a: Question, b: Question): return a.id < b.id)
	return res

## `hidden` false: too little time for an ambush, so its questions are there from the start
## (and the quiz gets a plain rush).
func generate_ambush_questions(hidden:= true) -> void:
	if !allows_ambush(): return
	var questions = get_ambush_questions()
	# The Recurrence's ambush is part of its count: too few level-ups due, and other questions
	# of the subject make up the rest.
	if is_recurrence() && questions.size() < planned_ambush:
		var taken = get_questions().map(func (q: Question): return q.id) + questions.map(func (q: Question): return q.id)
		var extra = get_filtered_questions(!is_in_journey()).filter(func (q: Question): return !(q.id in taken))
		extra.shuffle()
		questions.append_array(extra.slice(0, planned_ambush - questions.size()))
	for question in questions:
		question.is_ambush = hidden
		move_question_to_quiz(question, randi() % size())
	
func get_questions() -> Array[Question]:
	var files = Array(DirAccess.get_files_at("user://quizzes/" + str(id).lpad(10, '0')))
	var res: Array[Question] = []
	for question_filename in files:
		var path = "user://quizzes/" + str(id).lpad(10, '0') + "/" + question_filename
		if question_filename.ends_with(SecureStore.EXT): res.push_back(SecureStore.load_question(path))
		else: res.push_back(ResourceLoader.load(path))
	# Sort by attempt ID
	res.sort_custom(func (question_a: Question, question_b: Question):
		return question_a.attempt_index < question_b.attempt_index
	)
	return res

func post_questions() -> void:
	var subject = get_subject()
	var questions = get_questions().map(func (question: Question): 
		return subject.get_question(question.id).get_dictionary()
	)
	Main.post_questions(questions)

func has_ambush_questions() -> bool:
	var ambush_questions = get_questions().filter(func (question: Question):
		return question.is_ambush
	)
	return ambush_questions.size() > 0

func get_filtered_questions(block_unsolved_parents:= true) -> Array[Question]:
	var res:= get_subject().get_questions()
	# Filter based on quiz's level
	res = res.filter(func (question: Question):
		if mini_test > 0:
			return question.is_mini_test(mini_test)
		if speech:
			return question.level == 3 && question.has_tag("speech")
		if !question_levels.is_empty():
			return question.level in question_levels
		match level:
			0:
				# Practice leans on hints; questions past PRACTICE_MAX_EXPERIENCE no longer need them.
				return question.level != 3 && question.experience_level < PRACTICE_MAX_EXPERIENCE
			4, 5, 6:
				return question.level != 3
			1:
				return question.level == 1
			2:
				return question.level == 2
			3:
				return question.level == 3
		return false
	)
	# Filter based on the parents having completed basic mastery
	if block_unsolved_parents:
		res = res.filter(func (question: Question):
			return question.are_parents_decent()
		)
	# Filter out questions with no type that has enough data filled in to be asked.
	res = res.filter(func (question: Question): return !question.get_quiz_types().is_empty())
	# Filter based on not being in the leveling queue
	res = res.filter(func (question: Question): return !question.is_level_up_queued)
	# Only what the learner has read (freestyle, when they ask for it: everywhere, or for this subject).
	if (Main.data.quiz_seen_only || LearningMaterial.seen_only(subject_id)) && !is_in_journey():
		res.assign(LearningMaterial.filter_seen(subject_id, res))
	return res

func get_ambush_questions() -> Array[Question]:
	print("Fetching Ambush questions")
	# Filter based on whether level up will be completed in midst of quiz
	var all_queued_questions = Main.data.get_questions_with_leveling_due_at(end_time)
	var questions = all_queued_questions.filter(func (question: Question):
		return question.subject_id == subject_id && (journey_id > 0 || question.are_parents_decent())
	)
	if is_in_journey():
		var levels = get_ambush_levels()
		questions = questions.filter(func (question: Question): return question.level in levels)
	randomize()
	questions.shuffle()
	var chosen_ambush_questions = questions.slice(0, planned_ambush if planned_ambush > 0 else roll_ambush_size())
	for question: Question in chosen_ambush_questions:
		question.finish_level_up()
	return chosen_ambush_questions

func roll_ambush_size() -> int:
	if is_recurrence(): return randi_range(RECURRENCE_AMBUSH_SIZE.x, RECURRENCE_AMBUSH_SIZE.y)
	return AMBUSH_SIZE

func size() -> int:
	return DirAccess.get_files_at("user://quizzes/" + str(id).lpad(10, "0")).size()

func move_question_to_quiz(question: Question, positioning: int) -> void:
	# What the attempt shows is decided once here, so it's stored with the quiz.
	question.formulate(["open"] if speech else [])
	question.save_to_quiz(id, positioning)
