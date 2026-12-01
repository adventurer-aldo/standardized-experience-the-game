@tool
extends Resource
class_name QuizFormat

## How a quiz sheet looks above and below its questions. Each line is "kind: text"; texts can use
## placeholders that get the quiz's data. Input fields are written in by the player and saved
## with the quiz (Quiz.field_values).
##
## Kinds: small, text, heading, title (font sizes, small to big), pair ("left | right", like
## "Examination Time: | {start} — {end}"), emblem (the school emblem, no text), bar (a rule).
## Placeholders: {subject} {level} {school} {year} {date} {start} {end} {duration} {questions}
##   {quiz_id} {journey_id} {journey_stage}
## Formats live in res://resources/quiz_formats/<name>.tres.

const DIR = "res://resources/quiz_formats/"
const DEFAULT = "standard"

@export var title:= "Standard"
@export var header_lines: PackedStringArray = []
## Labels of the fields to fill in (e.g. "Name", "Student number").
@export var fields: PackedStringArray = []
@export var footer_lines: PackedStringArray = []

static func find(format_name: String) -> QuizFormat:
	for candidate in [format_name, DEFAULT]:
		var path = DIR + candidate + ".tres"
		if ResourceLoader.exists(path): return load(path) as QuizFormat
	return QuizFormat.new()

static func list_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for file in DirAccess.get_files_at(DIR):
		file = file.trim_suffix(".remap")
		if file.get_extension() == "tres": names.push_back(file.get_basename())
	return names

## Splits "kind: text" (a line without a known kind is plain text).
static func parse(line: String) -> Array:
	var kind = line.get_slice(":", 0).strip_edges()
	if kind in ["small", "text", "heading", "title", "pair", "emblem", "bar"]:
		return [kind, line.substr(line.find(":") + 1).strip_edges()]
	return ["text", line]

static func fill(template: String, quiz: Quiz) -> String:
	var offset = Main.data.get_timezone_offset_seconds()
	var start = Time.get_datetime_dict_from_unix_time(int(quiz.start_time) + offset)
	var end = Time.get_datetime_dict_from_unix_time(int(quiz.end_time) + offset)
	var journey = Main.data.get_journey(quiz.journey_id) if quiz.is_in_journey() else null
	var values = {
		"subject": quiz.get_subject_title(),
		"level": quiz.get_title(),
		"school": "Standardized School",
		"year": str(end.year),
		"date": "%02d/%02d/%d" % [start.day, start.month, start.year],
		"start": "%02d:%02d" % [start.hour, start.minute],
		"end": "%02d:%02d" % [end.hour, end.minute],
		"duration": "%d min" % roundi((quiz.end_time - quiz.start_time) / 60.0),
		"questions": str(quiz.size()),
		"quiz_id": str(quiz.id),
		"journey_id": str(quiz.journey_id) if quiz.is_in_journey() else "—",
		"journey_stage": Journey.STAGE_NAMES[journey.stage] if journey != null else "—",
	}
	return template.format(values)
