class_name SecureStore
extends RefCounted

## Questions of subjects that belong to someone else (downloaded shared copies, not made local)
## are kept encrypted on disk — in the subject's folder and in quizzes — as `.sec` files
## (AES-256 via FileAccess.open_encrypted), so they can't simply be copied out of user://.
##
## The key mixes a random per-install key (user://e2e/store.key) with a secret built into the
## app, so the files only open inside the app. This stops casual copying; someone who digs the
## secret out of the game's files could still decrypt them — exporting with an encrypted PCK
## (Project → Export → Encryption) makes that much harder.
##
## Subject files (.tres: title, description, look) stay plain: they hold no question content.

const EXT = ".sec"
const KEY_FILE = "user://e2e/store.key"
const PEPPER = "se5:local-store:v1:6b1f0c2e9d4a47e8b3c5a17f20d98e64"

static var _key:= PackedByteArray()
static var _cache: Dictionary = {} # path -> WeakRef(Question): one instance per file, like ResourceLoader
static var _secure_subjects: Dictionary = {} # subject id -> bool

static func key() -> PackedByteArray:
	if _key.is_empty():
		DirAccess.make_dir_recursive_absolute(KEY_FILE.get_base_dir())
		var raw: PackedByteArray
		if FileAccess.file_exists(KEY_FILE): raw = FileAccess.get_file_as_bytes(KEY_FILE)
		if raw.size() != 32:
			raw = Crypto.new().generate_random_bytes(32)
			var f = FileAccess.open(KEY_FILE, FileAccess.WRITE)
			f.store_buffer(raw)
			f.close()
		var ctx = HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(PEPPER.to_utf8_buffer())
		ctx.update(raw)
		_key = ctx.finish()
	return _key

## Whether a subject's questions are kept encrypted (a shared copy that isn't local).
static func is_secure_subject(subject_id: int) -> bool:
	if _secure_subjects.has(subject_id): return _secure_subjects[subject_id]
	var path = "user://subjects/%s.tres" % str(subject_id).lpad(10, "0")
	var secure = false
	if FileAccess.file_exists(path):
		var subject = ResourceLoader.load(path) as Subject
		secure = subject != null && subject.is_shared_copy()
	_secure_subjects[subject_id] = secure
	return secure

static func forget_subject(subject_id: int) -> void:
	_secure_subjects.erase(subject_id)

# ==============================================================================
# FILES
# ==============================================================================
## Writes a question encrypted. `track`: this object now lives at `path` (its own file, not a
## quiz copy of it).
static func save_question(question: Question, path: String, track:= true) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f = FileAccess.open_encrypted(path, FileAccess.WRITE, key())
	if f == null: return false
	f.store_buffer(var_to_bytes(SubjectArchive.properties_of(question)))
	f.close()
	if track:
		question.set_meta("secure_path", path)
		_cache[path] = weakref(question)
	return true

## The question in an encrypted file (the same instance while it's in use), or null.
static func load_question(path: String) -> Question:
	if _cache.has(path):
		var alive = _cache[path].get_ref()
		if alive != null: return alive
	if !FileAccess.file_exists(path): return null
	var f = FileAccess.open_encrypted(path, FileAccess.READ, key())
	if f == null: return null
	var values = bytes_to_var(f.get_buffer(f.get_length()))
	f.close()
	if !(values is Dictionary): return null
	var question = Question.new()
	SubjectArchive.apply_properties(question, values)
	question.set_meta("secure_path", path)
	_cache[path] = weakref(question)
	return question

## A question file by its path without extension: plain .tres or encrypted .sec.
static func load_any(base_path: String) -> Question:
	if FileAccess.file_exists(base_path + ".tres"): return ResourceLoader.load(base_path + ".tres") as Question
	return load_question(base_path + EXT)

static func exists_any(base_path: String) -> bool:
	return FileAccess.file_exists(base_path + ".tres") || FileAccess.file_exists(base_path + EXT)

static func remove_any(base_path: String) -> void:
	for ext in [".tres", EXT]:
		if FileAccess.file_exists(base_path + ext): DirAccess.remove_absolute(base_path + ext)
	_cache.erase(base_path + EXT)

# ==============================================================================
# CONVERTING
# ==============================================================================
## Encrypts a subject's plain question files (shared copies saved before encryption existed).
static func encrypt_subject_files(subject: Subject) -> int:
	var done = 0
	for file in DirAccess.get_files_at(subject.get_dir_path()):
		if file.get_extension() != "tres": continue
		var base = subject.get_dir_path() + "/" + file.get_basename()
		var question = ResourceLoader.load(base + ".tres", "", ResourceLoader.CACHE_MODE_IGNORE) as Question
		if question == null: continue
		if save_question(question, base + EXT):
			DirAccess.remove_absolute(base + ".tres")
			done += 1
	return done

## Turns a subject's encrypted question files back into ordinary ones (Make local).
static func decrypt_subject_files(subject: Subject) -> int:
	var done = 0
	for file in DirAccess.get_files_at(subject.get_dir_path()):
		if file.get_extension() != EXT.trim_prefix("."): continue
		var base = subject.get_dir_path() + "/" + file.get_basename()
		var question = load_question(base + EXT)
		if question == null: continue
		question.remove_meta("secure_path")
		if ResourceSaver.save(question, base + ".tres", ResourceSaver.FLAG_COMPRESS) == OK:
			question.take_over_path(base + ".tres")
			DirAccess.remove_absolute(base + EXT)
			_cache.erase(base + EXT)
			done += 1
	return done

## Startup: any shared copy still holding plain question files gets them encrypted.
static func secure_existing() -> void:
	for subject in Main.data.get_subjects():
		if subject == null || !subject.is_shared_copy(): continue
		var plain = Array(DirAccess.get_files_at(subject.get_dir_path())).any(func (f): return f.get_extension() == "tres")
		if plain: encrypt_subject_files(subject)

# ==============================================================================
# MAKE LOCAL — someone else's subject becomes this learner's own (local ownership)
# ==============================================================================
## {ok, error?, questions}. Asks the owner's current choice when online; offline, goes by what
## the subject said when it was downloaded.
static func make_local(subject: Subject) -> Dictionary:
	if !subject.is_shared_copy(): return {"ok": false, "error": "it's already yours"}
	var allowed = subject.cloud_allow_local
	var res = await Cloud.request("/api/subjects/%d?owner=%d" % [subject.cloud_subject_id, subject.cloud_owner_id], HTTPClient.METHOD_GET, null, PackedStringArray(), 10.0)
	if res.ok && res.json is Dictionary: allowed = bool(res.json.get("allow_local", allowed))
	if !allowed: return {"ok": false, "error": "its owner keeps it from being made local"}
	subject.origin_owner_id = subject.cloud_owner_id
	subject.origin_subject_id = subject.cloud_subject_id
	subject.made_local_at = Time.get_unix_time_from_system()
	subject.cloud_owner_id = 0
	subject.cloud_subject_id = 0
	subject.cloud_media_map = {}
	subject.save(false)
	return {"ok": true, "questions": decrypt_subject_files(subject)}
