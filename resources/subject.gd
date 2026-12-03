@tool 
class_name Subject
extends Resource

@export var id := 0
@export var mediaset_id: int
@export var title := ""
@export var description := ""
@export var last_question_id:= 0

@export var is_journey_eligible:= false
## How a journey averages this subject: T1, T2 (tests) and D (dissertation).
## Empty = Chair.DEFAULT_FORMULA, "(T1 + T2) / 2". E.g. "(T1 + T2) * 0.4 + D * 0.2".
## Local only for now (not synced with the cloud).
@export var average_formula:= ""
## Negative grading levels 1 and 2 (see Data.negative_grade) only apply to subjects allowing it.
## Local only for now.
@export var allows_negative_grade:= false
## Journeys: an average of Chair.EXEMPT_GRADE or more skips the exam. Off: everyone admitted sits
## the exam (they can still fail admission). Local only for now.
@export var allows_exemption:= true
## Words that count as the same in this subject only, on top of the global ones (see Synonyms).
## Local only for now.
@export var synonym_groups: Array = []

## Its look: a built-in icon (res:// path; "" = the default), or an image of its own from the
## media library (icon_mediaset_id), and a base color (fully transparent = picked for it).
## Local only for now.
@export var icon_path:= ""
@export var icon_mediaset_id:= 0
@export var color:= Color(0, 0, 0, 0)

@export_category("Cloud")
## A copy of a subject someone shared: whose library it lives in and its id there (0 = it's
## this player's own subject). Shared copies are only downloaded; they never upload by themselves.
@export var cloud_owner_id:= 0
@export var cloud_subject_id:= 0
## Their mediaset ids -> ours, so media downloaded with a shared subject never overwrites our own.
@export var cloud_media_map: Dictionary = {}
## Whose subject it is (their display name at download) and whether they let learners make it
## their own — remembered so it works offline. Checked again with the server when online.
@export var cloud_owner_name:= ""
@export var cloud_allow_local:= true
## This learner's role on it ("maintainer" or "contributor"). Maintainers may edit it in the app;
## their changes go to the owner's library (see Question.send_to_owner).
@export var cloud_role:= ""

func is_maintained_here() -> bool:
	return is_shared_copy() && cloud_role == "maintainer"
## Where a subject made local came from (kept for credit): its owner's id, its id there, when.
@export var origin_owner_id:= 0
@export var origin_subject_id:= 0
@export var made_local_at:= 0.0

@export_category("Experience")
@export var level:= 0
@export var experience:= 0.0
@export var maximum_experience:= 0

@export_category("Stats")
@export var last_time_saved:= Time.get_unix_time_from_system()

## The cloud's copy: every saved property. See Cloud.
func get_dictionary() -> Dictionary:
	return {"local_id": id, "data": Cloud.encode(self, ["cloud_owner_id", "cloud_subject_id", "cloud_media_map", "cloud_owner_name", "cloud_allow_local", "cloud_role"])}

## A downloaded copy of someone else's shared subject (not the player's own).
func is_shared_copy() -> bool:
	return cloud_owner_id > 0 && cloud_owner_id != Main.data.cloud_user_id

## The icon chosen for it, or null for the default.
func get_icon() -> Texture2D:
	if icon_mediaset_id > 0:
		var image = Question.load_first_image(icon_mediaset_id)
		if image != null: return image
	if !icon_path.is_empty() && ResourceLoader.exists(icon_path): return load(icon_path)
	return null

func has_color() -> bool:
	return color.a > 0.0

func get_dir_path() -> String:
	return "user://subjects/" + str(id).lpad(10, '0')

func get_file_path() -> String:
	return "user://subjects/" + str(id).lpad(10, '0') + ".tres"

func create() -> void:
	id = Main.data.next_subject_id()
	save()

func erase() -> void:
	# Its chair in the current journey goes with it.
	if Main.data.last_journey_id > 0:
		var journey = Main.data.get_last_journey()
		if journey != null:
			var chair = journey.get_chair(id)
			if chair != null: chair.erase()
	DirAccess.remove_absolute(get_file_path())
	DirAccess.remove_absolute(get_dir_path())

func get_questions() -> Array[Question]:
	var files = Array(DirAccess.get_files_at("user://subjects/" + str(id).lpad(10, '0')))
	var questions: Array[Question] = []
	for question_filename in files:
		var file_path = "user://subjects/" + str(id).lpad(10, '0') + "/" + question_filename
		# Someone else's subject keeps its questions encrypted (see SecureStore).
		if question_filename.ends_with(SecureStore.EXT): questions.push_back(SecureStore.load_question(file_path))
		else: questions.push_back(ResourceLoader.load(file_path))
	return questions

func get_question(question_id: int) -> Question:
	return SecureStore.load_any(get_dir_path() + "/" + str(question_id).lpad(10, '0'))

func has_question(question_id: int) -> bool:
	return SecureStore.exists_any(get_dir_path() + "/" + str(question_id).lpad(10, '0'))

func erase_question(question_id: int, post:= true) -> void:
	var question = get_question(question_id)
	if question:
		question.erase(post)
	# DirAccess.remove_absolute(get_dir_path() + '/' + str(question_id).lpad(10, "0") + '.tres')

func get_quizzes() -> Array[Quiz]:
	var quizzes: Array[Quiz]
	for filename in DirAccess.get_files_at("user://quizzes"):
		var res: Quiz = ResourceLoader.load("user://quizzes/" + filename)
		if res.subject_id == id:
			quizzes.push_back(res)
	return quizzes

func size() -> int:
	return DirAccess.get_files_at(get_dir_path()).size()

func save(post:= true) -> void:
	if !DirAccess.dir_exists_absolute(get_dir_path()):
		DirAccess.make_dir_recursive_absolute(get_dir_path())
	ResourceSaver.save(self, get_file_path(), ResourceSaver.FLAG_COMPRESS)
	SecureStore.forget_subject(id)
	if post && !is_shared_copy():
		Cloud.send("/api/subjects", HTTPClient.METHOD_POST, [get_dictionary()])

## Marks the subject as just edited (a question was created, edited or deleted).
## Only call this for real content edits: it decides the "last edited" sort order.
func touch() -> void:
	last_time_saved = Time.get_unix_time_from_system()

## Sets last_time_saved to the newest question edit, if any question has one.
func recompute_last_edit(questions: Array[Question]) -> void:
	var latest := 0
	for question in questions:
		latest = maxi(latest, question.last_time_edited)
	if latest > 0:
		last_time_saved = latest

## Takes the cloud's copy ({local_id, data}) back in. Experience is worked out again here.
func absorb_dictionary(dict: Dictionary) -> void:
	var values: Dictionary = dict.get("data", dict)
	Cloud.decode(self, values)
	id = int(dict.get("local_id", values.get("id", id)))

func update_experience() -> void:
	var questions := get_questions()
	recompute_last_edit(questions)
	var levels = questions.map(func (question: Question): return question.experience_level)
	if !(levels.size() > 0): return
	print(maximum_experience)
	maximum_experience = levels.size() * 15
	var xp:= 0
	for question_level in levels:
		xp += question_level
	experience = xp
	print(experience)
	level = int((float(experience) / float(maximum_experience)) * 15.0)
	save(false)

## Applies a change in experience (sum of question levels) and maximum, and saves.
func apply_experience(xp_delta: int, max_delta:= 0) -> void:
	experience = maxf(experience + xp_delta, 0.0)
	maximum_experience = maxi(maximum_experience + max_delta, 0)
	if maximum_experience > 0:
		level = clampi(int(experience / float(maximum_experience) * 15.0), 0, 15)
	save(false)

func update_level() -> void:
	var exper = experience
	var max_exp = size() * 15
	print("The current subject is: " + title + " with the ID " + str(id))
	var lvl = (exper / max_exp) * 15
	level = clampi(lvl, 0, 15)
	if max_exp > 0: 
		level = clampi(lvl, 1, 15)
	print("Finished dealing with " + title)
	save(false)

func next_question_id(should_save:= true) -> int:
	var value_to_return = 0
	if should_save:
		last_question_id += 1
		value_to_return = last_question_id
		save(false)
	else:
		value_to_return = last_question_id + 1
	return value_to_return
