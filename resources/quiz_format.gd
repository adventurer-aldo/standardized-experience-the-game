@tool
extends Resource
class_name QuizFormat

## How a quiz sheet looks above and below its questions. Each line is "kind: text"; texts can use
## placeholders that get the quiz's data. Input fields are written in by the player and saved
## with the quiz (Quiz.field_values).
##
## Kinds: small, text, heading, title (font sizes, small to big), pair ("left | right", like
## "Examination Time: | {start} — {end}"), emblem (the school emblem, no text), bar (a rule),
## field ("field: Name" — a blank the player writes in, anywhere in the header or footer).
## Placeholders: {subject} {level} {school} {year} {date} {start} {end} {duration} {questions}
##   {quiz_id} {journey_id} {journey_stage}
## Built-in formats live in res://resources/quiz_formats/<name>.tres; the learner's own, made on
## the website's format maker, are downloaded into user://quiz_formats/ (see sync_from_cloud) and
## win over a built-in one of the same name.

const DIR = "res://resources/quiz_formats/"
const USER_DIR = "user://quiz_formats/"
const DEFAULT = "standard"

@export var title:= "Standard"
@export var header_lines: PackedStringArray = []
## Labels of the fields to fill in (e.g. "Name", "Student number").
@export var fields: PackedStringArray = []
@export var footer_lines: PackedStringArray = []

static func find(format_name: String) -> QuizFormat:
	for candidate in [format_name, DEFAULT]:
		if candidate.is_empty(): continue
		for dir in [USER_DIR, DIR]:
			var path = dir + candidate + ".tres"
			if ResourceLoader.exists(path): return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as QuizFormat
	return QuizFormat.new()

static func list_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for dir in [DIR, USER_DIR]:
		for file in DirAccess.get_files_at(dir):
			file = file.trim_suffix(".remap")
			if file.get_extension() == "tres" && !names.has(file.get_basename()): names.push_back(file.get_basename())
	return names

## [[name, title], …] for a picker: built-in first, then the learner's own.
static func choices() -> Array:
	var out = []
	for name in list_names():
		var format = find(name)
		var own = FileAccess.file_exists(USER_DIR + name + ".tres")
		out.push_back([name, format.title + (" (yours)" if own else "")])
	return out

## A format from the website's blocks: everything before the one "questions" block is the
## header, everything after it the footer.
static func from_blocks(format_title: String, blocks: Array) -> QuizFormat:
	var format = QuizFormat.new()
	format.title = format_title
	var footer = false
	for b in blocks:
		if !(b is Dictionary): continue
		var line = ""
		match str(b.get("type", "")):
			"questions":
				footer = true
				continue
			"small", "text", "heading", "title": line = "%s: %s" % [b.type, str(b.get("text", ""))]
			"pair": line = "pair: %s | %s" % [str(b.get("left", "")), str(b.get("right", ""))]
			"field": line = "field: " + str(b.get("label", ""))
			"emblem", "bar": line = b.type + ":"
			_: continue
		if footer: format.footer_lines.push_back(line)
		else: format.header_lines.push_back(line)
	return format

## Downloads the learner's formats. Their own formats on this device are replaced by what the
## cloud has (formats deleted on the website go). {ok, error?, count}.
static func sync_from_cloud() -> Dictionary:
	var res = await Cloud.request("/api/formats", HTTPClient.METHOD_GET, null, PackedStringArray(), 20.0)
	if !res.ok || !(res.json is Dictionary): return {"ok": false, "error": res.get("error", "no answer")}
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	var keep = {}
	for f in res.json.get("formats", []):
		var name = str(f.get("name", "")).validate_filename()
		if name.is_empty(): continue
		keep[name] = true
		ResourceSaver.save(from_blocks(str(f.get("title", name)), f.get("blocks", [])), USER_DIR + name + ".tres")
	for file in DirAccess.get_files_at(USER_DIR):
		if file.get_extension() == "tres" && !keep.has(file.get_basename()): DirAccess.remove_absolute(USER_DIR + file)
	return {"ok": true, "count": keep.size()}

## Splits "kind: text" (a line without a known kind is plain text).
static func parse(line: String) -> Array:
	var kind = line.get_slice(":", 0).strip_edges()
	if kind in ["small", "text", "heading", "title", "pair", "emblem", "bar", "field"]:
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
