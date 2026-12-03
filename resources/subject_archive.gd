class_name SubjectArchive
extends RefCounted

## A subject as one file, to carry it to another device (or keep a backup) without the cloud.
## Unlike the cloud, which only knows the synced fields, this is a carbon copy: every saved
## property of the subject and of each question (parents, level history, stats, look…), the
## media they use (images, sounds, videos) and their pending level-ups.
##
##   var path = SubjectArchive.export_subject(subject_id)   # -> user://exports/<title> (<id>) <date>.sesubject
##   var info = SubjectArchive.read(path)                    # {ok, error, archive, title, subject_id, questions, media}
##   SubjectArchive.import_archive(info.archive, 0)           # 0: as a new subject
##   SubjectArchive.import_archive(info.archive, 12)          # replaces subject 12, keeping its id
##
## Question ids are kept as they are, so parents keep pointing at the right questions. Media
## always gets fresh ids on import (ids differ between devices) and every reference is rewritten.
## Nothing here talks to the cloud.
##
## File: MAGIC, uint32 format version, uint32 raw size, then var_to_bytes(archive) compressed
## with zstd. Plain values only (no objects), so reading a file can't run anything.

const DIR = "user://exports/"
const EXTENSION = "sesubject"
const FILTER = "*.sesubject ; Standardized Experience subject"
const MAGIC = "SESUBJ"
const VERSION = 1

# ==============================================================================
# EXPORT
# ==============================================================================
## Writes the subject to DIR and returns the file's user:// path ("" if it failed).
static func export_subject(subject_id: int) -> String:
	# Someone else's subject (not made local) can't leave the app as a plain file.
	if SecureStore.is_secure_subject(subject_id): return ""
	var archive = build(subject_id)
	if archive.is_empty(): return ""
	DirAccess.make_dir_recursive_absolute(DIR)
	var stamp = Time.get_datetime_string_from_system(false, true).replace(":", "").replace(" ", "_")
	var file_name = ("%s (%d) %s" % [archive.subject.get("title", "Subject"), subject_id, stamp]).validate_filename()
	var path = DIR + file_name + "." + EXTENSION
	return path if write(archive, path) else ""

## The archive Dictionary for a subject ({} if it doesn't exist).
static func build(subject_id: int) -> Dictionary:
	var subject_path = "user://subjects/%s.tres" % str(subject_id).lpad(10, "0")
	if !FileAccess.file_exists(subject_path): return {}
	var subject: Subject = ResourceLoader.load(subject_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if subject == null: return {}
	var questions: Array = []
	var media_ids: Dictionary = {}
	for media_id in [subject.icon_mediaset_id, subject.mediaset_id]:
		if int(media_id) > 0: media_ids[int(media_id)] = true
	for question in subject.get_questions():
		if question == null: continue
		questions.push_back(properties_of(question))
		for media_id in question.get_media_uses().keys(): media_ids[int(media_id)] = true
	questions.sort_custom(func (a, b): return a.get("id", 0) < b.get("id", 0))

	var media: Dictionary = {}
	for media_id in media_ids.keys():
		var path = Mediaset.path_for(media_id)
		if !FileAccess.file_exists(path): continue
		var entry = {"res": FileAccess.get_file_as_bytes(path), "videos": []}
		var loaded = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Mediaset
		if loaded != null:
			for i in loaded.videos.size():
				var video = loaded.videos[i] as VideoStreamTheora
				if video != null && FileAccess.file_exists(video.file):
					entry.videos.push_back({"index": i, "extension": video.file.get_extension(),
						"bytes": FileAccess.get_file_as_bytes(video.file)})
		media[media_id] = entry

	var queues: Array = []
	if DirAccess.dir_exists_absolute("user://leveling_queues"):
		for queue in Main.data.get_leveling_queues():
			if queue != null && queue.subject_id == subject_id:
				queues.push_back({"question_id": queue.question_id, "due_time": queue.due_time})

	return {
		"format": MAGIC, "version": VERSION,
		"app_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"exported_at": Time.get_unix_time_from_system(),
		"device": OS.get_name(),
		"subject": properties_of(subject),
		"questions": questions,
		"media": media,
		"leveling_queues": queues,
	}

static func write(archive: Dictionary, path: String) -> bool:
	var raw = var_to_bytes(archive)
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(MAGIC.to_ascii_buffer())
	file.store_32(VERSION)
	file.store_32(raw.size())
	file.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	file.close()
	return true

## Every saved script property (the @export vars), so new fields come along without edits here.
static func properties_of(object: Object) -> Dictionary:
	var out = {}
	for property in object.get_property_list():
		var usage: int = property.usage
		if !(usage & PROPERTY_USAGE_SCRIPT_VARIABLE) || !(usage & PROPERTY_USAGE_STORAGE): continue
		var value = object.get(property.name)
		if value is Object: continue
		out[property.name] = value.duplicate(true) if (value is Array || value is Dictionary) else value
	return out

static func apply_properties(object: Object, values: Dictionary) -> void:
	var known = {}
	for property in object.get_property_list(): known[property.name] = true
	for key in values.keys():
		if known.has(key) && !(values[key] is Object): object.set(key, values[key])

## Exports already made, newest first (user:// paths).
static func list_exports() -> Array:
	var files = Array(DirAccess.get_files_at(DIR)).filter(func (f): return f.get_extension() == EXTENSION)
	var paths = files.map(func (f): return DIR + f)
	paths.sort_custom(func (a, b): return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	return paths

# ==============================================================================
# READ
# ==============================================================================
## {ok, error, archive, title, subject_id, questions, media, exported_at}
static func read(path: String) -> Dictionary:
	var bytes = FileAccess.get_file_as_bytes(path)
	if bytes.size() < MAGIC.length() + 8: return {"ok": false, "error": "not a subject file"}
	if bytes.slice(0, MAGIC.length()).get_string_from_ascii() != MAGIC: return {"ok": false, "error": "not a subject file"}
	var version = bytes.decode_u32(MAGIC.length())
	if version > VERSION: return {"ok": false, "error": "made by a newer version of the app"}
	var raw_size = bytes.decode_u32(MAGIC.length() + 4)
	var raw = bytes.slice(MAGIC.length() + 8).decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size: return {"ok": false, "error": "the file is damaged"}
	var archive = bytes_to_var(raw)
	if !(archive is Dictionary) || !(archive.get("subject") is Dictionary) || !(archive.get("questions") is Array):
		return {"ok": false, "error": "the file is damaged"}
	return {"ok": true, "archive": archive,
		"title": str(archive.subject.get("title", "?")),
		"subject_id": int(archive.subject.get("id", 0)),
		"questions": archive.questions.size(),
		"media": archive.get("media", {}).size(),
		"exported_at": float(archive.get("exported_at", 0.0))}

# ==============================================================================
# IMPORT
# ==============================================================================
## Brings an archive in. `target_id` 0 makes a new subject; otherwise that subject is replaced
## by the copy (same id, so its journeys, quizzes and chairs still point at it). Returns the
## subject's id.
static func import_archive(archive: Dictionary, target_id:= 0) -> int:
	var subject_id = target_id if target_id > 0 else Main.data.next_subject_id(true)
	var dir = "user://subjects/" + str(subject_id).lpad(10, "0")
	var old_media: Array = []
	if target_id > 0: old_media = clear_subject(target_id)

	# Media first: fresh ids, then every reference is rewritten.
	var media_map: Dictionary = {}
	var media: Dictionary = archive.get("media", {})
	DirAccess.make_dir_recursive_absolute(Mediaset.DIR)
	for old_id in media.keys():
		var new_id = import_media(media[old_id], subject_id)
		if new_id > 0: media_map[int(old_id)] = new_id
	var remap = func (media_id) -> int: return media_map.get(int(media_id), 0) if int(media_id) > 0 else 0

	var subject = Subject.new()
	apply_properties(subject, archive.subject)
	subject.id = subject_id
	subject.icon_mediaset_id = remap.call(subject.icon_mediaset_id)
	subject.mediaset_id = remap.call(subject.mediaset_id)
	DirAccess.make_dir_recursive_absolute(dir)
	# Take over the cached copy, or the old subject would keep showing until a restart.
	subject.take_over_path(subject.get_file_path())
	subject.save(false)

	var questions: Array[Question] = []
	for values in archive.questions:
		var question = Question.new()
		apply_properties(question, values)
		question.subject_id = subject_id
		question.mediaset_id = remap.call(question.mediaset_id)
		question.label_mediaset_id = remap.call(question.label_mediaset_id)
		for list in [question.answer, question.choices]:
			for entry in list:
				if entry is Dictionary && entry.has("mediaset_id"): entry["mediaset_id"] = remap.call(entry["mediaset_id"])
		question.take_over_path(question.get_file_path())
		question.save(false)
		questions.push_back(question)
	if subject.last_question_id < questions.reduce(func (m, q): return maxi(m, q.id), 0):
		subject.last_question_id = questions.reduce(func (m, q): return maxi(m, q.id), 0)
		subject.save(false)

	# Pending level-ups come along; a question flagged without one here would stay stuck.
	DirAccess.make_dir_recursive_absolute("user://leveling_queues")
	var queued = {}
	for entry in archive.get("leveling_queues", []):
		var queue = LevelingQueue.new()
		queue.id = Main.data.next_leveling_queue_id()
		queue.subject_id = subject_id
		queue.question_id = int(entry.get("question_id", 0))
		queue.due_time = float(entry.get("due_time", 0.0))
		queue.save()
		queued[queue.question_id] = true
	for question in questions:
		if question.is_level_up_queued && !queued.has(question.id):
			question.is_level_up_queued = false
			question.save(false)

	release_media(old_media, subject_id, media_map.values())
	return subject_id

## A mediaset from the archive, saved under a new id. 0 if it couldn't be read.
static func import_media(entry: Dictionary, subject_id: int) -> int:
	var bytes: PackedByteArray = entry.get("res", PackedByteArray())
	if bytes.is_empty(): return 0
	var new_id = Main.data.next_mediaset_id(true)
	var path = Mediaset.path_for(new_id)
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file == null: return 0
	file.store_buffer(bytes)
	file.close()
	var media = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Mediaset
	if media == null:
		DirAccess.remove_absolute(path)
		return 0
	media.id = new_id
	if media.subject_id != 0: media.subject_id = subject_id
	# Only this subject's users mean anything here; the rest are other subjects on the old device.
	media.users = media.users.filter(func (u): return u is Dictionary).map(func (u):
		var copy = u.duplicate()
		copy.subject_id = subject_id
		return copy)
	for video_entry in entry.get("videos", []):
		var index = int(video_entry.get("index", -1))
		if index < 0 || index >= media.videos.size(): continue
		DirAccess.make_dir_recursive_absolute(Mediaset.VIDEO_DIR)
		var video_path = Mediaset.VIDEO_DIR + str(new_id).lpad(10, "0") + "." + str(video_entry.get("extension", "ogv"))
		var video_file = FileAccess.open(video_path, FileAccess.WRITE)
		if video_file == null: continue
		video_file.store_buffer(video_entry.get("bytes", PackedByteArray()))
		video_file.close()
		var video = VideoStreamTheora.new()
		video.file = video_path
		media.videos[index] = video
	media.save()
	return new_id

## Removes a subject's questions and level-ups (not the subject file itself) before it's replaced.
## Returns the media ids it used, to let go of once the copy is in.
static func clear_subject(subject_id: int) -> Array:
	var used = {}
	var subject = Main.data.get_subject(subject_id)
	if subject != null:
		for media_id in [subject.icon_mediaset_id, subject.mediaset_id]:
			if int(media_id) > 0: used[int(media_id)] = true
		for question in subject.get_questions():
			if question == null: continue
			for media_id in question.get_media_uses().keys(): used[int(media_id)] = true
		for file in DirAccess.get_files_at(subject.get_dir_path()):
			DirAccess.remove_absolute(subject.get_dir_path() + "/" + file)
	if DirAccess.dir_exists_absolute("user://leveling_queues"):
		for queue in Main.data.get_leveling_queues():
			if queue != null && queue.subject_id == subject_id: queue.erase()
	return used.keys()

## Media the replaced subject used: drops this subject from their users, and erases those only
## it was using (so re-importing doesn't pile up copies). Media with unknown users is kept.
static func release_media(media_ids: Array, subject_id: int, keep: Array) -> void:
	for media_id in media_ids:
		if media_id in keep: continue
		var media = Question.load_mediaset(media_id)
		if media == null || media.users.is_empty(): continue
		var others = media.users.filter(func (u): return int(u.get("subject_id", 0)) != subject_id)
		if others.is_empty(): media.erase()
		elif others.size() != media.users.size():
			media.users = others
			media.save()
