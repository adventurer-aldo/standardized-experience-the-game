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

func get_subject() -> Subject:
	return ResourceLoader.load("user://subjects/" + str(subject_id).lpad(10, '0') + ".tres")

func get_dir_path() -> String:
	return "user://quizzes/" + str(id).lpad(10, '0')

func get_file_path() -> String:
	return get_dir_path() + '.tres'

func create() -> void:
	start_time = Time.get_unix_time_from_system()
	end_time = start_time + 600.0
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
	var questions = get_filtered_questions(!(journey_id > 0))
	
	# Give priority to questions with a miss streak
	questions.sort_custom(func (question_a: Question, question_b: Question):
		return question_a.miss_streak > question_b.miss_streak
	)
	var min_questions:= 11
	if level == 4:
		min_questions += 20
	questions = questions.slice(0, randi() % 10 + min_questions)
	questions.shuffle()
	for question in questions:
		var possible_types = question.get_types().filter(func (type: String): 
			return ['choice', 'open'].has(type)
		)
		possible_types.shuffle()
		question.attempt_type = possible_types[0]
		question.is_ambush = false
		move_question_to_quiz(question, questions.find(question))
	return questions.size() > 0

func generate_ambush_questions() -> void:
	var questions = get_ambush_questions()
	for question in questions:
		question.is_ambush = true
		move_question_to_quiz(question, randi() % size())
	
func get_questions() -> Array[Question]:
	var files = Array(DirAccess.get_files_at("user://quizzes/" + str(id).lpad(10, '0')))
	var res: Array[Question] = []
	for question_filename in files:
		res.push_back(ResourceLoader.load("user://quizzes/" + str(id).lpad(10, '0') + "/" + question_filename))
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
		match level:
			0, 4, 5, 6:
				return question.level != 3
			1:
				return question.level == 1
			2:
				return question.level == 2
			3:
				return question.level == 3
	)
	# Filter based on the parents having completed basic mastery
	if block_unsolved_parents:
		res = res.filter(func (question: Question):
			return question.are_parents_decent()
		)
	# Filter based on question type (This is only because other types haven't been properly implemented yet.)
	res = res.filter(func (question: Question): return (question.is_open || question.is_choice))
	# Filter based on not being in the leveling queue
	res = res.filter(func (question: Question): return !question.is_level_up_queued)
	return res

func get_ambush_questions() -> Array[Question]:
	print("Fetching Ambush questions")
	# Filter based on whether level up will be completed in midst of quiz
	var all_queued_questions = Main.data.get_questions_with_leveling_due_at(end_time)
	var questions = all_queued_questions.filter(func (question: Question):
		return question.subject_id == subject_id && (journey_id > 0 || question.are_parents_decent())
	)
	randomize()
	questions.shuffle()
	var chosen_ambush_questions = questions.slice(0, 4)
	for question: Question in chosen_ambush_questions:
		question.finish_level_up()
	return chosen_ambush_questions

func size() -> int:
	return DirAccess.get_files_at("user://quizzes/" + str(id).lpad(10, "0")).size()

func move_question_to_quiz(question: Question, positioning: int) -> void:
	randomize()
	var types = question.get_types()
	types.shuffle()
	question.attempt_type = types[0]
	match question.attempt_type:
		"choice":
			for i in question.answer:
				var shuffled_ans: Array = i["texts"].duplicate()
				shuffled_ans.shuffle()
				question.formulated_variables.push_back(shuffled_ans[0])
			var shuffled_choices: Array = question.choices.duplicate()
			question.choices.shuffle()
			for i in randi_range(0, shuffled_choices.size()):
				question.formulated_variables.push_back(shuffled_choices[i])
	question.save_to_quiz(id, positioning)
