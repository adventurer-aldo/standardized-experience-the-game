@tool
class_name Data
extends Resource

@export_category("Player")
@export var first_name:= ""
@export var last_name:= ""
@export var timezone: Timezone.Zone = Timezone.Zone.UTC
@export var birthday:= 0.0
## Picture shown for the player (a square PNG); "" = their initials. Set in the Welcome flow.
@export var profile_picture_path:= ""
## One of the default avatars instead ("default:1" … "default:10", same as the website's;
## res://graphics/avatars/N.svg). Used when there's no profile picture.
@export var profile_avatar:= ""
## The Welcome flow (scenes/welcome) runs once, on the first start.
@export var has_welcomed:= false
@export_category("Cloud")
## The SERVER's time (unix seconds) at the last pull: send it back as ?since=. Never this device's clock.
@export var last_sync_time:= 0.0
## "" = Cloud.DEFAULT_SERVER.
@export var cloud_server:= ""
## Account the app syncs with. While accounts are being tried out: admin / password.
@export var cloud_username:= "admin"
@export var cloud_password:= "password"
## Set by signing in from Sync (a session token; the password isn't kept then).
## Empty = the username/password above, sent with each request.
@export var cloud_token:= ""
## The signed-in account's id on the server, to tell own subjects from shared ones.
@export var cloud_user_id:= 0
@export_category("IDs")
@export var last_journey_id:= 0
@export var last_subject_id := 0
@export var last_question_id := 0
@export var last_quiz_id := 0
@export var last_leveling_queue_id:= 0
@export var last_mediaset_id:= 0

@export var eligible_subject_ids:= []
@export_category("Settings")
@export var lenient:= true
@export var skip_dissertation:= true
@export var focus:= 0
@export var theme:= NORMAL
## How open answers are written: by a pen in cursive (HANDWRITING) or as plain typed text.
@export var writing_style: WritingStyle = WritingStyle.HANDWRITING
## Negative grading: a wrong answer takes off what a right one would give.
## 0 never; 1 a few questions, in subjects that allow it; 2 more of them, in subjects that allow
## it; 3 a few questions in every subject; 4 every question in every subject.
@export_range(0, 4) var negative_grade:= 0
## Gap + Open blanks: how wide the line to write on starts. 0 = as wide as one of the blank's
## answers picked at random, 1 = as wide as its longest answer (in between mixes the two).
## Writing more than fits makes it grow either way.
@export_range(0.0, 1.0, 0.05) var gap_size_bias:= 1.0
## How fast the pen corrects (1 = normal; 2 = twice as fast).
@export_range(0.5, 4.0, 0.25) var correction_speed:= 1.0
## The pen's ink when writing answers by hand: an index into PEN_COLORS (blues, greens, blacks;
## never red, which is the corrector's).
@export var pen_color:= 0
## How the next journey moves through its stages (a Journey.Mode): TIMED by the clock,
## AUTOMATIC once every evaluation of a stage is done (no Reposition).
@export var journey_mode:= 0
## Leave out the quiz sheet's blank fields to fill in (Name, Student number...): just the questions.
@export var hide_quiz_fields:= false
## A faint icon of each question's type after its text on quizzes (see TypeIcon).
@export var question_type_icons:= true
## Questions worth more the more they ask (see OpenAttempt.weight), instead of all the same.
@export var weighted_grades:= true
## Each question shows what it's worth after its text: "(1,5V)".
@export var show_question_weights:= true
## The soundtrack to play (a path from Soundtrack.list_available()); "" = the default one.
@export var soundtrack_path:= ""
## Light or dark look (see Appearance): 0 match the device, 1 light, 2 dark, 3 by the clock.
@export var appearance:= 0
## By the clock: dark from this hour PM until this hour AM (6 = 6 pm to 6 am).
@export_range(1, 11) var dark_hour:= 6
## Quiz events, by quiz level (0 Practice … 6 Extraordinary, see Soundtrack.QUIZ_LEVELS).
## Levels whose quizzes may get an ambush (Extraordinary never does).
@export var ambush_levels: Array = [0, 1, 2, 3, 5]
## Levels whose open questions show next-word hints.
@export var hint_levels: Array = [0, 3]
## Panic (stop typing too long and it hands itself in): the Exam after 7-10 minutes,
## the Recurrence Exam once its ambush time comes.
@export var panic_exam:= true
@export var panic_recurrence:= true
## The old ambush intro (banner sliding across) instead of the ink one.
@export var legacy_ambush:= false
## Words that count as the same in every subject: groups like ["da", "de", "do"].
## A word can be in more than one group (a warning shows when editing).
@export var synonym_groups: Array = []
## Question editor: a new question starts with the last saved question's media ("Use from last
## question"), until turned off. Kept between sessions.
@export var reuse_question_media:= false
## The quiz sheet's look for freestyle quizzes (a QuizFormat name: built-in or made on the website).
@export var quiz_format:= "standard"
## Freestyle quizzes leave out questions about learning material not read yet (LearningMaterial.filter_seen).
@export var quiz_seen_only:= false

enum {NORMAL = 0, RED = 1, GREEN = 2, BLUE = 3}
enum WritingStyle {HANDWRITING = 0, LEGACY = 1}

## Ink the user can write with: [name, color]. Only blue, green and black shades.
const PEN_COLORS = [
	["Navy", Color(0.06, 0.1, 0.36)],
	["Royal blue", Color(0.1, 0.24, 0.66)],
	["Sky blue", Color(0.12, 0.42, 0.72)],
	["Forest green", Color(0.07, 0.32, 0.16)],
	["Green", Color(0.12, 0.48, 0.24)],
	["Teal", Color(0.05, 0.42, 0.42)],
	["Black", Color(0.04, 0.04, 0.05)],
	["Charcoal", Color(0.2, 0.21, 0.24)],
	["Graphite", Color(0.34, 0.35, 0.38)],
]

func get_pen_color() -> Color:
	return PEN_COLORS[clampi(pen_color, 0, PEN_COLORS.size() - 1)][1]

func handwriting() -> bool:
	return writing_style == WritingStyle.HANDWRITING

func increment_last_journey_id() -> void:
	last_journey_id += 1
	save()

func increment_last_subject_id() -> void:
	last_subject_id += 1
	save()

func increment_last_question_id() -> void:
	last_question_id += 1
	save()
	
func increment_last_quiz_id() -> void:
	last_quiz_id += 1
	save()

func increment_last_leveling_queue_id() -> void:
	last_leveling_queue_id += 1
	save()

func increment_last_mediaset_id() -> void:
	last_mediaset_id += 1
	save()

func next_mediaset_id(should_save:= true) -> int:
	var value_to_return = 0
	if should_save:
		last_mediaset_id += 1
		value_to_return = last_mediaset_id
		save()
	else:
		value_to_return = last_mediaset_id + 1
	return value_to_return

func next_journey_id(should_save:= true) -> int:
	var value_to_return = 0
	if should_save:
		last_journey_id += 1
		value_to_return = last_journey_id
		save()
	else:
		value_to_return = last_journey_id + 1
	return value_to_return

func next_subject_id(should_save:= true) -> int:
	var value_to_return = 0
	if should_save:
		last_subject_id += 1
		value_to_return = last_subject_id
		save()
	else:
		value_to_return = last_subject_id + 1
	return value_to_return

func next_question_id(should_save:= true) -> int:
	var value_to_return = 0
	if should_save:
		last_question_id += 1
		value_to_return = last_question_id
		save()
	else:
		value_to_return = last_question_id + 1
	return value_to_return

func next_quiz_id(should_save:= true) -> int:
	var value_to_return = 0
	if should_save:
		last_quiz_id += 1
		value_to_return = last_quiz_id
		save()
	else:
		value_to_return = last_quiz_id + 1
	return value_to_return

func next_leveling_queue_id(should_save:= true) -> int:
	var value_to_return = 0
	if should_save:
		last_leveling_queue_id += 1
		value_to_return = last_leveling_queue_id
		save()
	else:
		value_to_return = last_leveling_queue_id + 1
	return value_to_return

func get_journey(journey_id: int) -> Journey:
	return ResourceLoader.load("user://journeys/" + str(journey_id).lpad(10, "0") + ".tres")

func get_last_journey() -> Journey:
	return ResourceLoader.load("user://journeys/" + str(last_journey_id).lpad(10, "0") + ".tres")

func get_leveling_queues() -> Array[LevelingQueue]:
	var leveling_queues: Array[LevelingQueue]
	for filename in DirAccess.get_files_at("user://leveling_queues"):
		leveling_queues.push_back(ResourceLoader.load("user://leveling_queues/" + filename))
	return leveling_queues

func get_leveling_queues_due_at(time: float) -> Array[LevelingQueue]:
	var leveling_queues: Array[LevelingQueue]
	for filename in DirAccess.get_files_at("user://leveling_queues"):
		var res: LevelingQueue = ResourceLoader.load("user://leveling_queues/" + filename)
		if res.check(time):
			leveling_queues.push_back(res)
	return leveling_queues

func get_questions_with_leveling_due_at(time: float) -> Array[Question]:
	var res: Array[Question]
	for leveling_queue in get_leveling_queues_due_at(time):
		res.push_back(leveling_queue.get_question())
	return res

func get_subjects() -> Array[Subject]:
	var subjects: Array[Subject]
	for filename in DirAccess.get_files_at("user://subjects"):
		subjects.push_back(ResourceLoader.load("user://subjects/" + filename))
	return subjects

## Subjects ordered by last edit (newest first), ties broken by id.
func get_subjects_by_last_edit() -> Array[Subject]:
	var subjects := get_subjects()
	subjects.sort_custom(func (a: Subject, b: Subject):
		if a.last_time_saved != b.last_time_saved:
			return a.last_time_saved > b.last_time_saved
		return a.id > b.id
	)
	return subjects

func get_subject(subject_id: int) -> Subject:
	return ResourceLoader.load("user://subjects/" + str(subject_id).lpad(10, "0") + ".tres")

func get_quizzes() -> Array[Quiz]:
	var quizzes: Array[Quiz]
	for filename in DirAccess.get_files_at("user://quizzes"):
		quizzes.push_back(ResourceLoader.load("user://quizzes/" + filename))
	return quizzes

func get_quiz(quiz_id: int) -> Quiz:
	return ResourceLoader.load("user://quizzes/" + str(quiz_id).lpad(10, "0") + ".tres")

func get_last_quiz() -> Quiz:
	return ResourceLoader.load("user://quizzes/" + str(last_quiz_id).lpad(10, "0") + ".tres")

func get_timezone_offset_seconds() -> int:
	return Timezone.get_offset_seconds(timezone)

func save() -> void:
	ResourceSaver.save(self, "user://data.tres", ResourceSaver.FLAG_COMPRESS)
