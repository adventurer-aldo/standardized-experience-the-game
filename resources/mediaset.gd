@tool
extends Resource
class_name Mediaset

## Media attached to a question (or an answer, choice or label): images, sounds, videos.
## Saved at user://mediasets/<id>.res, with a light MediasetInfo (thumbnail and details)
## at user://mediasets/info/<id>.res for lists. Videos are copied to user://mediasets/videos/.

const DIR = "user://mediasets/"
const INFO_DIR = "user://mediasets/info/"
const VIDEO_DIR = "user://mediasets/videos/"
## Longest side of a thumbnail.
const THUMBNAIL_SIZE = 192
const IMAGE_EXTENSIONS = ["png", "jpg", "jpeg", "webp", "svg", "bmp", "tga"]
const SOUND_EXTENSIONS = ["ogg", "wav", "mp3"]
const VIDEO_EXTENSIONS = ["ogv"]

@export var id: int

@export var images: Array[ImageTexture]
@export var sounds: Array[AudioStream]
@export var videos: Array[VideoStream]

@export_category("Details")
@export var created_at:= 0.0
## Where it was first attached. 0 when unknown (e.g. older media, answer images).
@export var subject_id:= 0
@export var question_id:= 0
@export var caption:= ""
## Questions using it: [{subject_id, question_id, role}] (role: question, answer, choice, label).
## Kept up to date when questions are saved in the editor; "Check usage" in the library prunes it.
@export var users: Array = []

func get_file_path() -> String:
	return path_for(id)

static func path_for(media_id: int) -> String:
	return DIR + str(media_id).lpad(10, '0') + '.res'

static func info_path_for(media_id: int) -> String:
	return INFO_DIR + str(media_id).lpad(10, '0') + '.res'

func create() -> void:
	id = Main.data.next_mediaset_id(true)
	created_at = Time.get_unix_time_from_system()
	save()

func add_image(image: ImageTexture) -> void:
	if !images.has(image):
		images.push_back(image)
		save()

## For media that only ever holds one picture (answer, choice and label images).
func set_single_image(image: ImageTexture) -> void:
	images = [image]
	save()

## Saves `texture` into the mediaset `current_id` (making one if 0) and returns its id.
## A null texture returns 0 so the owner drops its reference.
static func store_single(current_id: int, texture: Texture2D) -> int:
	if texture == null: return 0
	var media: Mediaset = null
	if current_id > 0: media = Question.load_mediaset(current_id)
	if media != null && !media.images.is_empty() && media.images[0] == texture: return current_id
	if media == null:
		media = Mediaset.new()
		media.create()
	var image_texture = texture as ImageTexture
	if image_texture == null: image_texture = ImageTexture.create_from_image(texture.get_image())
	media.set_single_image(image_texture)
	return media.id

# ==============================================================================
# MAKING FROM FILES
# ==============================================================================
static func is_supported(path: String) -> bool:
	var ext = path.get_extension().to_lower()
	return ext in IMAGE_EXTENSIONS || ext in SOUND_EXTENSIONS || ext in VIDEO_EXTENSIONS

## A new saved mediaset holding the file at `path` (an image, sound or .ogv video). Null if unreadable.
static func from_file(path: String) -> Mediaset:
	var ext = path.get_extension().to_lower()
	var media = Mediaset.new()
	if ext in IMAGE_EXTENSIONS:
		var image = Image.load_from_file(path)
		if image == null || image.is_empty(): return null
		media.images.assign([ImageTexture.create_from_image(image)])
	elif ext in SOUND_EXTENSIONS:
		var stream: AudioStream = null
		match ext:
			"ogg": stream = AudioStreamOggVorbis.load_from_file(path)
			"wav": stream = AudioStreamWAV.load_from_file(path)
			"mp3": stream = AudioStreamMP3.load_from_file(path)
		if stream == null: return null
		media.sounds.assign([stream])
	elif ext in VIDEO_EXTENSIONS:
		media.create()
		DirAccess.make_dir_recursive_absolute(VIDEO_DIR)
		var copy_path = VIDEO_DIR + str(media.id).lpad(10, '0') + "." + ext
		if DirAccess.copy_absolute(path, copy_path) != OK:
			media.erase()
			return null
		var video = VideoStreamTheora.new()
		video.file = copy_path
		media.videos.assign([video])
		media.save()
		return media
	else:
		return null
	media.create()
	return media

static func from_image(image: Image) -> Mediaset:
	if image == null || image.is_empty(): return null
	var media = Mediaset.new()
	media.images.assign([ImageTexture.create_from_image(image)])
	media.create()
	return media

# ==============================================================================
# DETAILS
# ==============================================================================
func get_kind() -> String:
	if !images.is_empty(): return "image"
	if !videos.is_empty(): return "video"
	if !sounds.is_empty(): return "sound"
	return "empty"

## Records which question uses it (first use only, unless `force`).
func set_owner_question(question: Question, force:= false) -> void:
	if question_id != 0 && !force: return
	subject_id = question.subject_id
	question_id = question.id
	caption = question.display_text(0)
	save()

# ==============================================================================
# USERS — which questions point at this media.
# ==============================================================================
func has_user(subject: int, question: int, role: String) -> bool:
	return users.any(func (u): return u.subject_id == subject && u.question_id == question && u.role == role)

## Updates every mediaset a question used before (`before`: id -> roles, from
## Question.get_media_uses()) and uses now. Only files whose list changes are written.
## `erased`: the question is being deleted, so it uses nothing now.
static func update_users(question: Question, before: Dictionary, erased:= false) -> void:
	var now = {} if erased else question.get_media_uses()
	for media_id in before.keys() + now.keys():
		var media = Question.load_mediaset(media_id)
		if media == null: continue
		var changed = false
		for role in before.get(media_id, []):
			if !(role in now.get(media_id, [])) && media.has_user(question.subject_id, question.id, role):
				media.users = media.users.filter(func (u): return !(u.subject_id == question.subject_id && u.question_id == question.id && u.role == role))
				changed = true
		for role in now.get(media_id, []):
			if !media.has_user(question.subject_id, question.id, role):
				media.users.push_back({"subject_id": question.subject_id, "question_id": question.id, "role": role})
				changed = true
		if changed: media.save()

## Drops users whose question is gone or no longer points here. Returns how many were dropped.
func verify_users() -> int:
	var kept = users.filter(func (u):
		var question = SecureStore.load_any("user://subjects/%s/%s" % [str(u.subject_id).lpad(10, "0"), str(u.question_id).lpad(10, "0")])
		return question != null && u.role in question.get_media_uses().get(id, []))
	var dropped = users.size() - kept.size()
	if dropped > 0:
		users = kept
		save()
	return dropped

func make_info() -> MediasetInfo:
	var info = MediasetInfo.new()
	info.id = id
	info.kind = get_kind()
	info.created_at = created_at
	info.subject_id = subject_id
	info.question_id = question_id
	info.caption = caption
	if !images.is_empty() && images[0] != null:
		var image: Image = images[0].get_image().duplicate()
		info.full_size = image.get_size()
		var scale = minf(1.0, float(THUMBNAIL_SIZE) / maxi(image.get_width(), image.get_height()))
		if scale < 1.0:
			image.resize(maxi(1, int(image.get_width() * scale)), maxi(1, int(image.get_height() * scale)), Image.INTERPOLATE_BILINEAR)
		info.thumbnail = ImageTexture.create_from_image(image)
	return info

## The info file, made (from the full media) if it's missing.
static func load_info(media_id: int) -> MediasetInfo:
	var path = info_path_for(media_id)
	if FileAccess.file_exists(path):
		return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as MediasetInfo
	# Someone else's media (encrypted) gets no thumbnail lying around.
	if !FileAccess.file_exists(path_for(media_id)): return null
	var media = Question.load_mediaset(media_id)
	if media == null: return null
	media.save_info()
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as MediasetInfo

## Every mediaset id, newest first.
static func list_ids() -> Array[int]:
	var ids: Array[int] = []
	for file in DirAccess.get_files_at(DIR):
		if file.get_extension() == "res" && file.get_basename().is_valid_int():
			ids.push_back(int(file.get_basename()))
	ids.sort()
	ids.reverse()
	return ids

func erase() -> void:
	DirAccess.remove_absolute(get_file_path())
	DirAccess.remove_absolute(info_path_for(id))
	for video in videos:
		if video is VideoStreamTheora && video.file.begins_with(VIDEO_DIR):
			DirAccess.remove_absolute(video.file)

func save() -> void:
	ResourceSaver.save(self, get_file_path(), ResourceSaver.FLAG_COMPRESS)
	save_info()

func save_info() -> void:
	DirAccess.make_dir_recursive_absolute(INFO_DIR)
	ResourceSaver.save(make_info(), info_path_for(id), ResourceSaver.FLAG_COMPRESS)
