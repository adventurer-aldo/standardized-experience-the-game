class_name LearningMaterial
extends RefCounted

## Learning material (phase 6): decks of pages made on the website, per subject. The app keeps a
## copy of each subject's decks and their images so they open offline, encrypted like shared
## subjects (SecureStore's key) — they're someone's work, not files to copy out.
##
## A deck: {id, title, tags, pages: [{id, blocks: [{type, …}], questions?: [question ids]}], seen: {last_page, finished}}.
## Block types: heading (text, level 1-3), paragraph (text), list (items, ordered), image
## (file_id, caption, full), callout (text, tone info/tip/warning), quote (text, cite), divider.
##
## Seen: which decks the learner went through, here or on the website. "Only quiz what I've read"
## (Data.quiz_seen_only for every subject, or the subject's own setting from the website) leaves
## out questions linked to pages not reached yet, or tagged like decks not finished yet.

const DIR = "user://material/"
const SEEN_FILE = DIR + "seen.json"
## The learner's own settings per subject, as set on the website: {"subject id": {seen_only, auto_update}}.
const PREFS_FILE = DIR + "prefs.json"

static var _decks: Dictionary = {} # subject id -> Array (cached in memory)
static var _seen: Dictionary = {}  # "subject id" -> {"deck id": {last_page, finished}}
static var _seen_loaded:= false
static var _prefs: Dictionary = {}
static var _prefs_loaded:= false

static func subject_dir(subject_id: int) -> String:
	return DIR + str(subject_id).lpad(10, "0") + "/"

## Where the subject's decks live in the cloud.
static func cloud_path(subject: Subject, rest: String) -> String:
	if subject.is_shared_copy():
		var sep = "&" if rest.contains("?") else "?"
		return "/api/subjects/%d/%s%sowner=%d" % [subject.cloud_subject_id, rest, sep, subject.cloud_owner_id]
	return "/api/subjects/%d/%s" % [subject.id, rest]

# ==============================================================================
# CACHE
# ==============================================================================
static func _write(path: String, bytes: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f = FileAccess.open_encrypted(path, FileAccess.WRITE, SecureStore.key())
	if f == null: return false
	f.store_buffer(bytes)
	f.close()
	return true

static func _read(path: String) -> PackedByteArray:
	if !FileAccess.file_exists(path): return PackedByteArray()
	var f = FileAccess.open_encrypted(path, FileAccess.READ, SecureStore.key())
	if f == null: return PackedByteArray()
	var bytes = f.get_buffer(f.get_length())
	f.close()
	return bytes

## The subject's decks as last downloaded (empty if never).
static func decks(subject_id: int) -> Array:
	if _decks.has(subject_id): return _decks[subject_id]
	var bytes = _read(subject_dir(subject_id) + "decks.sec")
	var list = bytes_to_var(bytes) if !bytes.is_empty() else []
	if !(list is Array): list = []
	_decks[subject_id] = list
	return list

static func has_material(subject_id: int) -> bool:
	return !decks(subject_id).is_empty()

static func image_path(subject_id: int, file_id: int) -> String:
	return subject_dir(subject_id) + "%d.img" % file_id

static func image(subject_id: int, file_id: int) -> Texture2D:
	var bytes = _read(image_path(subject_id, file_id))
	if bytes.is_empty(): return null
	var img = Image.new()
	var err = ERR_FILE_UNRECOGNIZED
	if bytes.size() > 4 && bytes[0] == 0x89 && bytes[1] == 0x50: err = img.load_png_from_buffer(bytes)
	elif bytes.size() > 2 && bytes[0] == 0xff && bytes[1] == 0xd8: err = img.load_jpg_from_buffer(bytes)
	else: err = img.load_webp_from_buffer(bytes)
	return ImageTexture.create_from_image(img) if err == OK else null

# ==============================================================================
# DOWNLOAD
# ==============================================================================
## Gets the subject's decks and any images not here yet. {ok, error?, decks, images}. Keeps the
## old copy when offline.
static func download(subject: Subject) -> Dictionary:
	var res = await Cloud.request(cloud_path(subject, "decks"), HTTPClient.METHOD_GET, null, PackedStringArray(), 30.0)
	if !res.ok || !(res.json is Dictionary): return {"ok": false, "error": res.get("error", "no answer"), "decks": decks(subject.id).size()}
	var list: Array = res.json.get("decks", [])
	var wanted = {}
	var fetched = 0
	for deck in list:
		for page in deck.get("pages", []):
			for block in page.get("blocks", []):
				if block.get("type") != "image": continue
				var fid = int(block.get("file_id", 0))
				if fid <= 0: continue
				wanted[fid] = true
				if FileAccess.file_exists(image_path(subject.id, fid)): continue
				var img = await Cloud.request(cloud_path(subject, "slides/%d" % fid), HTTPClient.METHOD_GET, null, PackedStringArray(), 60.0)
				if img.ok && _write(image_path(subject.id, fid), img.bytes): fetched += 1
		# What the server knows was read (maybe on the website) counts here too.
		var seen = deck.get("seen")
		if seen is Dictionary: _merge_seen(subject.id, int(deck.id), int(seen.get("last_page", 0)), bool(seen.get("finished", false)))
	_write(subject_dir(subject.id) + "decks.sec", var_to_bytes(list))
	# Images no deck uses any more go.
	for file in DirAccess.get_files_at(subject_dir(subject.id)):
		if file.get_extension() == "img" && !wanted.has(int(file.get_basename())):
			DirAccess.remove_absolute(subject_dir(subject.id) + file)
	_decks[subject.id] = list
	_save_seen()
	var prefs = res.json.get("prefs")
	if prefs is Dictionary: set_prefs(subject.id, prefs)
	return {"ok": true, "decks": list.size(), "images": fetched}

## Forgets a subject's material (when the subject goes).
static func remove(subject_id: int) -> void:
	var dir = subject_dir(subject_id)
	for file in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir + file)
	DirAccess.remove_absolute(dir)
	_decks.erase(subject_id)

# ==============================================================================
# SEEN
# ==============================================================================
static func _load_seen() -> void:
	if _seen_loaded: return
	_seen_loaded = true
	if !FileAccess.file_exists(SEEN_FILE): return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SEEN_FILE))
	if parsed is Dictionary: _seen = parsed

static func _save_seen() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f = FileAccess.open(SEEN_FILE, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify(_seen))
	f.close()

static func _merge_seen(subject_id: int, deck_id: int, page: int, finished: bool) -> void:
	_load_seen()
	var by_deck: Dictionary = _seen.get(str(subject_id), {})
	var was: Dictionary = by_deck.get(str(deck_id), {"last_page": 0, "finished": false})
	by_deck[str(deck_id)] = {"last_page": maxi(int(was.last_page), page), "finished": bool(was.finished) || finished}
	_seen[str(subject_id)] = by_deck

static func seen_of(subject_id: int, deck_id: int) -> Dictionary:
	_load_seen()
	return _seen.get(str(subject_id), {}).get(str(deck_id), {})

## The learner reached `page` of a deck (finished when it's the last). Told to the cloud too.
static func mark_seen(subject: Subject, deck: Dictionary, page: int) -> void:
	var finished = page >= deck.get("pages", []).size() - 1
	_merge_seen(subject.id, int(deck.id), page, finished)
	_save_seen()
	if Cloud.auth_header().is_empty(): return
	Cloud.send(cloud_path(subject, "decks/%d/seen" % int(deck.id)), HTTPClient.METHOD_POST, {"page": page, "finished": finished})

# ==============================================================================
# PREFS — the learner's settings for a subject (made on the website, kept here for offline)
# ==============================================================================
static func _load_prefs() -> void:
	if _prefs_loaded: return
	_prefs_loaded = true
	if !FileAccess.file_exists(PREFS_FILE): return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PREFS_FILE))
	if parsed is Dictionary: _prefs = parsed

static func set_prefs(subject_id: int, prefs: Dictionary) -> void:
	_load_prefs()
	_prefs[str(subject_id)] = {"seen_only": bool(prefs.get("seen_only", false)), "auto_update": bool(prefs.get("auto_update", true))}
	DirAccess.make_dir_recursive_absolute(DIR)
	var f = FileAccess.open(PREFS_FILE, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify(_prefs))
	f.close()

## Whether quizzes on this subject only ask what was read (the subject's own setting).
static func seen_only(subject_id: int) -> bool:
	_load_prefs()
	return bool(_prefs.get(str(subject_id), {}).get("seen_only", false))

## Question ids linked to pages reached, and to any page at all, for one subject.
static func question_sets(subject_id: int) -> Array:
	var reached = {}
	var linked = {}
	for deck in decks(subject_id):
		var seen = seen_of(subject_id, int(deck.id))
		var finished = bool(seen.get("finished", false))
		var last = int(seen.get("last_page", -1)) if !seen.is_empty() else -1
		var pages: Array = deck.get("pages", [])
		for i in pages.size():
			var page = pages[i]
			if !(page is Dictionary): continue
			for id in page.get("questions", []):
				linked[int(id)] = true
				if finished || i <= last: reached[int(id)] = true
	return [reached, linked]

## Tags of decks finished, and tags of every deck, for one subject.
static func tag_sets(subject_id: int) -> Array:
	var read = {}
	var all = {}
	for deck in decks(subject_id):
		var done = bool(seen_of(subject_id, int(deck.id)).get("finished", false))
		for t in deck.get("tags", []):
			var tag = str(t).to_lower()
			all[tag] = true
			if done: read[tag] = true
	return [read, all]

## Questions the learner may be asked when only quizzing on what they've read: a question linked
## to pages is asked once one of those pages was reached; one tagged like some deck once one of
## those decks was finished; questions no page or deck covers are always fair game.
static func filter_seen(subject_id: int, questions: Array) -> Array:
	if !has_material(subject_id): return questions
	var sets = tag_sets(subject_id)
	var read: Dictionary = sets[0]
	var all: Dictionary = sets[1]
	var ids = question_sets(subject_id)
	var reached: Dictionary = ids[0]
	var linked: Dictionary = ids[1]
	return questions.filter(func (q):
		if reached.has(q.id): return true
		var covered = linked.has(q.id)
		for t in q.tags:
			var tag = str(t).to_lower()
			if read.has(tag): return true
			if all.has(tag): covered = true
		return !covered)
