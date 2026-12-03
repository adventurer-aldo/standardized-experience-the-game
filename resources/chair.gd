@tool
extends Resource
class_name Chair

## One subject inside a Journey: its grades for every evaluation of the semester.
## Saved at user://journeys/<journey id>/<subject id>.tres

enum DissertationMode {
	NONE,       ## No dissertation; it doesn't count.
	QUESTIONS,  ## A quiz with the subject's level 3 (dissertation) questions.
	MINI_TESTS, ## Mini tests (questions tagged MT1/MT2, or MT + level 1/2) before each test; their average is the dissertation.
	SPEECH,     ## Level 3 questions tagged "speech": long typed answers with next-word hints.
}

# ==============================================================================
# RULES — change these to tune the grading.
# ==============================================================================
## Grades are out of 20.
const MAX_GRADE = 20.0
## An exam passes at this grade (9.5 rounds up to 10).
const PASS_GRADE = 9.5
## The average needed to be admitted to the exams (Exam and Recurrence). Below it, the subject
## is failed: no exam can save it.
const ADMISSION_GRADE = 9.5
## An average this high is exempt from the exams: passed with the average (14.5 rounds up to 15).
## Subjects can turn exemption off (Subject.allows_exemption).
const EXEMPT_GRADE = 14.5
## Only a perfect average opens the Extraordinary Exam.
const EXTRAORDINARY_AVERAGE = 20.0
## Used when the subject has none, or its formula can't be read.
const DEFAULT_FORMULA = "(T1 + T2) / 2"

## Every evaluation a chair can have. `stage` is the Journey.Stage it happens in,
## `level` the quiz level it's played at.
const TESTS = {
	&"mini_test_1": {label = "Mini Test 1", stage = 1, level = 3},
	&"first": {label = "1st Test", stage = 1, level = 1},
	&"mini_test_2": {label = "Mini Test 2", stage = 2, level = 3},
	&"second": {label = "2nd Test", stage = 2, level = 2},
	&"dissertation": {label = "Dissertation", stage = 3, level = 3},
	&"reposition": {label = "Reposition Test", stage = 4, level = 1},
	&"exam": {label = "Exam", stage = 5, level = 4},
	&"recurrence": {label = "Recurrence Exam", stage = 6, level = 5},
	&"extraordinary": {label = "Extraordinary Exam", stage = 7, level = 6},
}

@export_category("Identification")
@export var id: int
@export var subject_id: int
@export var journey_id: int
## Kept so the chair still has a name if the subject goes away.
@export var subject_title:= ""

@export_category("Setup")
## Decided when the journey is created, from the subject's questions.
@export var dissertation_mode:= DissertationMode.NONE
@export var has_mini_test_1:= false
@export var has_mini_test_2:= false
## Uses T1, T2 and D (dissertation). Copied from the subject when the journey starts.
@export var average_formula:= DEFAULT_FORMULA
## Copied from the subject when the journey starts (Subject.allows_exemption).
@export var allows_exemption:= true

@export_category("Grading")
## test -> grade (0-20). Absent = not done (yet).
@export var grades: Dictionary = {}
## test -> id of the quiz it was graded by.
@export var quiz_ids: Dictionary = {}

## Reads the subject to decide how its dissertation works.
func setup(subject: Subject) -> void:
	subject_id = subject.id
	id = subject.id
	subject_title = subject.title
	if !subject.average_formula.strip_edges().is_empty():
		average_formula = subject.average_formula
	allows_exemption = subject.allows_exemption
	var questions = subject.get_questions().filter(func (q: Question): return !q.get_quiz_types().is_empty())
	has_mini_test_1 = questions.any(func (q: Question): return q.is_mini_test(1))
	has_mini_test_2 = questions.any(func (q: Question): return q.is_mini_test(2))
	if has_mini_test_1 || has_mini_test_2:
		dissertation_mode = DissertationMode.MINI_TESTS
	elif questions.any(func (q: Question): return q.level == 3 && q.has_tag("speech")):
		dissertation_mode = DissertationMode.SPEECH
	elif questions.any(func (q: Question): return q.level == 3):
		dissertation_mode = DissertationMode.QUESTIONS
	else:
		dissertation_mode = DissertationMode.NONE

func get_subject() -> Subject:
	return ResourceLoader.load("user://subjects/" + str(subject_id).lpad(10, '0') + '.tres')

func get_journey() -> Journey:
	return ResourceLoader.load("user://journeys/" + str(journey_id).lpad(10, '0') + '.tres')

func get_file_path() -> String:
	return "user://journeys/" + str(journey_id).lpad(10, '0') + "/" + str(id).lpad(10, '0') + '.tres'

func save() -> void:
	ResourceSaver.save(self, get_file_path())

func erase() -> void:
	DirAccess.remove_absolute(get_file_path())

# ==============================================================================
# TESTS
# ==============================================================================
func has_grade(test: StringName) -> bool:
	return grades.has(test)

## The grade, or -1 when not done.
func grade(test: StringName) -> float:
	return grades.get(test, -1.0)

## Whether this chair has to do `test` at all (done or not).
func needs(test: StringName) -> bool:
	match test:
		&"mini_test_1": return dissertation_mode == DissertationMode.MINI_TESTS && has_mini_test_1
		&"mini_test_2": return dissertation_mode == DissertationMode.MINI_TESTS && has_mini_test_2
		&"first", &"second": return true
		&"dissertation": return dissertation_mode in [DissertationMode.QUESTIONS, DissertationMode.SPEECH]
		&"reposition": return has_grade(&"reposition") || get_missing_tests().size() > 0
		&"exam": return is_admitted() && !is_exempt()
		&"recurrence": return needs(&"exam") && grade(&"exam") < PASS_GRADE
		# A bonus for a perfect average: every question of the subject.
		&"extraordinary": return get_average() >= EXTRAORDINARY_AVERAGE
	return false

## Tests of `stage` still to do, in the order they should be done.
func pending_tests(stage: int) -> Array[StringName]:
	var res: Array[StringName] = []
	for test in TESTS:
		if TESTS[test].stage == stage && needs(test) && !has_grade(test):
			res.push_back(test)
	return res

## Tests never done (no quiz submitted). The reposition test fills them.
func get_missing_tests() -> Array[StringName]:
	var res: Array[StringName] = []
	for test in [&"first", &"second"]:
		if !quiz_ids.has(test): res.push_back(test)
	return res

## The question levels a reposition covers: the missing tests' levels.
func get_reposition_levels() -> Array:
	return get_missing_tests().map(func (test): return TESTS[test].level)

func record(test: StringName, value: float, quiz_id: int) -> void:
	value = clampf(value, 0.0, MAX_GRADE)
	if test == &"reposition":
		# The reposition grade is split between the missing tests.
		var missing = get_missing_tests()
		for missing_test in missing:
			grades[missing_test] = value / missing.size()
	grades[test] = value
	quiz_ids[test] = quiz_id

# ==============================================================================
# RESULTS
# ==============================================================================
## Dissertation grade, or -1 when this chair has none.
func get_dissertation() -> float:
	match dissertation_mode:
		DissertationMode.MINI_TESTS:
			var done = [&"mini_test_1", &"mini_test_2"].filter(func (t): return needs(t))
			if done.is_empty(): return -1.0
			var total = 0.0
			for t in done: total += maxf(grade(t), 0.0)
			return total / done.size()
		DissertationMode.QUESTIONS, DissertationMode.SPEECH:
			return maxf(grade(&"dissertation"), 0.0)
	return -1.0

## Whether the average lets this chair sit the exams.
func is_admitted() -> bool:
	return get_average() >= ADMISSION_GRADE

## Passed on the average alone, no exam needed (a good thing).
func is_exempt() -> bool:
	return allows_exemption && get_average() >= EXEMPT_GRADE

## Average from the subject's formula. Undone evaluations count as 0.
func get_average() -> float:
	var dissertation = get_dissertation()
	var formula = average_formula
	# A formula using the dissertation makes no sense without one.
	if dissertation < 0.0 && formula.contains("D"):
		formula = DEFAULT_FORMULA
	var res = evaluate(formula, maxf(grade(&"first"), 0.0), maxf(grade(&"second"), 0.0), maxf(dissertation, 0.0))
	if is_nan(res):
		res = evaluate(DEFAULT_FORMULA, maxf(grade(&"first"), 0.0), maxf(grade(&"second"), 0.0), 0.0)
	return clampf(res, 0.0, MAX_GRADE)

## NAN if the formula can't be evaluated.
static func evaluate(formula: String, t1: float, t2: float, d: float) -> float:
	var expression = Expression.new()
	if expression.parse(formula, ["T1", "T2", "D"]) != OK: return NAN
	var res = expression.execute([t1, t2, d])
	if expression.has_execute_failed() || !(res is float || res is int): return NAN
	return float(res)

## The grade the subject ends with, or -1 while it's still being decided.
func get_final() -> float:
	if is_exempt(): return get_average()
	if !is_admitted(): return -1.0
	for test in [&"exam", &"recurrence"]:
		if grade(test) >= PASS_GRADE: return grade(test)
	return -1.0

## The best grade reached in any evaluation that decides passing (for performance ranking).
func get_best_attempt() -> float:
	var best = get_average()
	for test in [&"exam", &"recurrence"]:
		best = maxf(best, grade(test))
	return best

## True once passed (exempt or by an exam).
func is_passed() -> bool:
	return get_final() >= PASS_GRADE
