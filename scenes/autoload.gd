extends Control

var thread = Thread.new()
var data: Data

signal wipe_finished
signal update_finished
signal signal_sync

## Phone canvas: 720 px wide, portrait (the PC canvas is 1280x720 landscape).
const MOBILE_SIZE = Vector2i(720, 1280)

func _ready() -> void:
	if is_mobile(): get_window().content_scale_size = MOBILE_SIZE
	if FileAccess.file_exists("user://data.tres"):
		data = ResourceLoader.load("user://data.tres")
	else:
		data = Data.new()
		data.save()
	Soundtrack.choose(data.soundtrack_path)
	if !DirAccess.dir_exists_absolute("user://journeys"):
		DirAccess.make_dir_absolute("user://journeys")
	if !DirAccess.dir_exists_absolute("user://mediasets"):
		DirAccess.make_dir_absolute("user://mediasets")
	if !DirAccess.dir_exists_absolute("user://subjects"):
		DirAccess.make_dir_absolute("user://subjects")
	if !DirAccess.dir_exists_absolute("user://leveling_queues"):
		DirAccess.make_dir_absolute("user://leveling_queues")
	if !DirAccess.dir_exists_absolute("user://quizzes"):
		DirAccess.make_dir_absolute("user://quizzes")
	begin_update()
	pass
	for subject in data.get_subjects():
		subject.maximum_experience = subject.size() * 15
		subject.update_experience()

# ==============================================================================
# SUBJECT EXPERIENCE — question level changes add up here and are saved once per frame,
# so grading a whole quiz saves each subject once instead of once per question.
# ==============================================================================
var _pending_experience: Dictionary = {} # subject id -> Vector2i(xp delta, maximum delta)
var _experience_flush_queued:= false

func queue_experience(subject_id: int, xp_delta: int, max_delta:= 0) -> void:
	_pending_experience[subject_id] = _pending_experience.get(subject_id, Vector2i.ZERO) + Vector2i(xp_delta, max_delta)
	if !_experience_flush_queued:
		_experience_flush_queued = true
		flush_experience.call_deferred()

func flush_experience() -> void:
	_experience_flush_queued = false
	for subject_id in _pending_experience:
		var change: Vector2i = _pending_experience[subject_id]
		var subject = data.get_subject(subject_id)
		if subject != null && change != Vector2i.ZERO:
			subject.apply_experience(change.x, change.y)
	_pending_experience.clear()

# ==============================================================================
# SCENES — every screen has a PC (landscape) and a phone (portrait) layout using the same script.
# ==============================================================================
const SCENES = {
	"main": ["res://scenes/main.tscn", "res://scenes/mobile/main_mobile.tscn"],
	"library": ["res://scenes/data/data_subject.tscn", "res://scenes/mobile/subjects_mobile.tscn"],
	"freestyle": ["res://scenes/freestyle.tscn", "res://scenes/mobile/freestyle_mobile.tscn"],
	"quiz": ["res://scenes/quiz/quiz.tscn", "res://scenes/mobile/quiz_mobile.tscn"],
	"journey": ["res://scenes/journey/journey.tscn", "res://scenes/mobile/journey_mobile.tscn"],
	"sync": ["res://scenes/sync/sync_hub.tscn", "res://scenes/mobile/sync_hub_mobile.tscn"],
}

## Phone layouts on mobile devices (or when run with "-- --mobile" to try them on PC).
func is_mobile() -> bool:
	return OS.has_feature("mobile") || "--mobile" in OS.get_cmdline_user_args()

func scene_path(key: String) -> String:
	var paths: Array = SCENES[key]
	var path: String = paths[1] if is_mobile() else paths[0]
	return path if ResourceLoader.exists(path) else paths[0]

## Changes to a screen by name (see SCENES).
func go(key: String) -> void:
	get_tree().change_scene_to_file(scene_path(key))

func begin_update() -> void:
	thread.start(update)

func sync() -> void:
	var str_time = "https://standardized-experience-cloud.adventureraldo.workers.dev/api/sync/?last_sync_time="
	str_time += str(Time.get_unix_time_from_system())
	$HTTPRequest.request(str_time, [], HTTPClient.METHOD_POST)

func update() -> bool:
	var files = DirAccess.get_files_at("user://leveling_queues")
	var to_post:= []
	for file in files:
		var queue: LevelingQueue
		var file_path = "user://leveling_queues/" + file
		queue = ResourceLoader.load(file_path, "", ResourceLoader.CACHE_MODE_REPLACE)
		if queue.process_leveling(): 
			print(str(queue.id) + " has finished SR wait time.")
			to_post.push_back(queue.get_question().get_dictionary())
	if to_post.size() > 0:
		print("Size of questions to post: ", to_post, "\n", to_post)
		Main.post_questions(to_post)
	call_deferred("emit_signal", "update_finished")
	if files.size() > 0:
		return true
	else:
		return false

func wipe_in(to_color:= Color('ffb600')) -> void:
	$WipeAnim.play("wipe_in")
	await $WipeAnim.animation_finished
	var new_tween = get_tree().create_tween()
	new_tween.tween_property($LoadingWipe, 'color', to_color, 1.0)
	await new_tween.finished
	wipe_finished.emit()

func wipe_out() -> void:
	$WipeAnim.play("wipe_out")
	await $WipeAnim.animation_finished
	wipe_finished.emit()

func _on_update_finished() -> void:
	thread.wait_to_finish()
	print("Thread finished...?")
	thread = Thread.new()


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

func post_questions(questions: Array) -> void:
	$QuestionHTTP.request("https://standardized-experience-cloud.adventureraldo.workers.dev/api/question/", ["Content-type: application/json"], HTTPClient.METHOD_POST,
			JSON.stringify(questions))

func _on_http_request_request_completed(_result: int, _response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if headers.has("Content-Type: application/json"):
		var json: Dictionary = JSON.parse_string(body.get_string_from_utf8())
		if json.has("time"):
			data.last_sync_time = json["time"]
			print("The local sync time is ", Time.get_unix_time_from_system(), " and the server's is ", json["time"])
			data.save()


func _on_question_http_request_completed(_result: int, _response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	print("After querying question server on autoload: ", body.get_string_from_utf8())
