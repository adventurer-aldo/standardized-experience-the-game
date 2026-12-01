@tool
extends Resource
class_name Journey

## A simulated semester. Every journey-eligible subject gets a Chair; the journey walks
## through the stages below. A stage closes when every chair has done its part, or when
## its time runs out (whatever wasn't done by then is missed).

enum Stage { NOT_STARTED, TEST_1, TEST_2, DISSERTATION, REPOSITION, EXAM, RECURRENCE, EXTRAORDINARY, FINISHED }
const STAGE_NAMES = ["Not Started", "1st Test", "2nd Test", "Dissertation", "Reposition",
	"Exam", "Recurrence Exam", "Extraordinary Exam", "Finished"]

enum Mode {
	TIMED,     ## Each stage lasts a set time, then the next one opens (what wasn't done is missed).
	AUTOMATIC, ## The next stage opens once every evaluation of this one is done. No reposition.
}
const MODE_NAMES = ["Timed", "Automatic"]

@export var id: int
@export var mode:= Mode.TIMED
@export var start_time: float
@export var end_time: float
@export var stage:= Stage.NOT_STARTED
## When the current stage closes (unix time).
@export var stage_deadline: float

func create(with_mode:= Mode.TIMED) -> void:
	mode = with_mode
	DirAccess.make_dir_recursive_absolute(get_dir_path())
	for subject in Main.data.get_subjects():
		if subject.is_journey_eligible:
			var new_chair = Chair.new()
			new_chair.journey_id = id
			new_chair.setup(subject)
			new_chair.save()
	start_time = Time.get_unix_time_from_system()
	stage = Stage.NOT_STARTED
	open_stage(Stage.TEST_1, start_time)
	refresh()
	save()

func save() -> void:
	ResourceSaver.save(self, get_file_path())

func get_dir_path() -> String:
	return "user://journeys/" + str(id).lpad(10, '0') + '/'

func get_file_path() -> String:
	return "user://journeys/" + str(id).lpad(10, '0') + ".tres"

func is_finished() -> bool:
	return stage == Stage.FINISHED

func is_current() -> bool:
	return Main.data.last_journey_id == id

## Chairs whose subject still exists. In the current journey, chairs of deleted subjects are removed.
func get_chairs() -> Array[Chair]:
	var ret: Array[Chair] = []
	if !DirAccess.dir_exists_absolute(get_dir_path()): return ret
	for chair_filename in DirAccess.get_files_at(get_dir_path()):
		var chair: Chair = ResourceLoader.load(get_dir_path() + chair_filename, "", ResourceLoader.CACHE_MODE_IGNORE)
		if chair == null: continue
		if !FileAccess.file_exists("user://subjects/" + str(chair.subject_id).lpad(10, '0') + ".tres"):
			if is_current(): chair.erase()
			continue
		ret.push_back(chair)
	return ret

func get_chair(subject_id: int) -> Chair:
	for chair in get_chairs():
		if chair.subject_id == subject_id: return chair
	return null

# ==============================================================================
# STAGES
# ==============================================================================
## How long the current stage stays open (seconds): the time its quizzes take
## (Quiz.JOURNEY_MINUTES) times the number of subjects + 1. A stage with more than one kind of
## quiz (mini test + test) adds up the ones some subject has to do.
func get_stage_duration() -> float:
	var chairs = get_chairs()
	var minutes = 0
	for test in Chair.TESTS:
		if Chair.TESTS[test].stage != stage: continue
		if chairs.any(func (c: Chair): return c.needs(test)):
			minutes += Quiz.JOURNEY_MINUTES.get(test, Quiz.FREESTYLE_MINUTES)
	if minutes == 0:
		# Nobody has work here (it'll be skipped anyway): one regular quiz.
		minutes = Quiz.FREESTYLE_MINUTES
	return minutes * (chairs.size() + 1) * 60.0

func open_stage(to: int, from_time: float) -> void:
	# Automatic journeys have no reposition: every test was taken to get there.
	if mode == Mode.AUTOMATIC && to == Stage.REPOSITION: to += 1
	stage = to
	stage_deadline = from_time + get_stage_duration()
	if stage == Stage.FINISHED:
		end_time = from_time

func get_seconds_left() -> float:
	return maxf(stage_deadline - Time.get_unix_time_from_system(), 0.0)

## How far along the current stage is, 0..1: time used (Timed) or evaluations done (Automatic).
func get_stage_progress() -> float:
	if is_finished(): return 1.0
	if mode == Mode.TIMED:
		var duration = get_stage_duration()
		return clampf(1.0 - get_seconds_left() / duration, 0.0, 1.0) if duration > 0.0 else 0.0
	var total = 0
	var done = 0
	for chair in get_chairs():
		for test in Chair.TESTS:
			if Chair.TESTS[test].stage != stage || !chair.needs(test): continue
			total += 1
			if chair.has_grade(test): done += 1
	return float(done) / total if total > 0 else 0.0

## [chair, test] pairs still to do in the current stage.
func pending_tests() -> Array:
	var res = []
	for chair in get_chairs():
		for test in chair.pending_tests(stage):
			res.push_back([chair, test])
	return res

## Moves through every stage that's done or out of time. Returns true if the stage changed.
func refresh() -> bool:
	var before = stage
	var now = Time.get_unix_time_from_system()
	while stage != Stage.FINISHED:
		if mode == Mode.AUTOMATIC:
			if !pending_tests().is_empty(): break
			open_stage(stage + 1, now)
		elif now >= stage_deadline:
			# Ran out of time: the next stage's clock starts when this one should have closed.
			open_stage(stage + 1, stage_deadline)
		elif !stage_has_work():
			# Nobody has anything to do here: no point waiting for the clock.
			open_stage(stage + 1, now)
		else:
			break
	if stage != before: save()
	return stage != before

## Whether any chair has (or had) an evaluation in the current stage.
func stage_has_work() -> bool:
	for chair in get_chairs():
		for test in Chair.TESTS:
			if Chair.TESTS[test].stage == stage && chair.needs(test): return true
	return false

# ==============================================================================
# PERFORMANCE — for the finale music (x_s ... x_f).
# ==============================================================================
## 0 to 1. Mixes the grades with how many subjects passed and how many were bombed, so one
## brilliant subject can't hide four failures, and one disaster doesn't sink a good semester.
func get_performance() -> float:
	var chairs = get_chairs()
	if chairs.is_empty(): return 0.0
	var total = 0.0
	var passed = 0
	var bombed = 0
	var bonus = 0.0
	for chair in chairs:
		# Failed subjects count with their best try, capped below a pass.
		var value = chair.get_final() if chair.is_passed() else minf(chair.get_best_attempt(), Chair.PASS_GRADE - 0.5)
		total += value
		if chair.is_passed(): passed += 1
		if value < BOMBED_GRADE: bombed += 1
		if chair.grade(&"extraordinary") >= Chair.PASS_GRADE: bonus += 0.02
	var n = float(chairs.size())
	var mean = total / n / Chair.MAX_GRADE
	return clampf(0.45 * mean + 0.4 * passed / n + 0.15 * (1.0 - bombed / n) + bonus, 0.0, 1.0)

## Below this a subject counts as bombed.
const BOMBED_GRADE = 5.0
## Lowest performance for each rank, best first (S also needs every subject passed).
const RANK_THRESHOLDS = {"s": 0.92, "a": 0.8, "b": 0.68, "c": 0.56, "d": 0.45, "e": 0.3, "f": 0.0}

func get_rank() -> String:
	var performance = get_performance()
	var all_passed = get_chairs().all(func (c: Chair): return c.is_passed())
	for rank in RANK_THRESHOLDS:
		if rank == "s" && !all_passed: continue
		if performance >= RANK_THRESHOLDS[rank]: return rank
	return "f"

# ==============================================================================
# QUIZZES
# ==============================================================================
## Builds the quiz for a chair's test and makes it the last quiz. Null if there's nothing to ask.
func make_quiz(chair: Chair, test: StringName) -> Quiz:
	var options = {"journey_id": id, "journey_test": test}
	var quiz_level: int = Chair.TESTS[test].level
	match test:
		&"mini_test_1": options.mini_test = 1
		&"mini_test_2": options.mini_test = 2
		&"reposition":
			options.question_levels = chair.get_reposition_levels()
			quiz_level = options.question_levels.max()
		&"dissertation":
			if chair.dissertation_mode == Chair.DissertationMode.SPEECH: options.speech = true
	return Quiz.make(chair.subject_id, quiz_level, options)

## Stores a finished journey quiz's grade in its chair.
func record(quiz: Quiz, grade: float) -> void:
	var chair = get_chair(quiz.subject_id)
	if chair == null || quiz.journey_test.is_empty() || chair.has_grade(quiz.journey_test): return
	chair.record(quiz.journey_test, grade, quiz.id)
	chair.save()
	refresh()
	save()
