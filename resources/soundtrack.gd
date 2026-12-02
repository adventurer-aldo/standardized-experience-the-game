@tool
extends Resource
class_name Soundtrack

## A compilation of music for the whole game. Every place that plays background music
## asks the default soundtrack for a slot by key (Soundtrack.play(&"main_menu", $BGM)).
## No soundtrack, or an empty slot = silence.
##
## Edit soundtracks with res://scenes/dev/soundtrack_editor.tscn (run that scene directly).
##
## To add a new music category: add a line to `categories()` below. The editor picks it up
## on its own; then call Soundtrack.play(<key>, ...) wherever it should be heard.

## Where the game looks for its music when the player hasn't picked a soundtrack, in order.
const DEFAULT_PATHS = ["res://default_soundtrack.res", "user://default_soundtrack.res"]
## Folders scanned for soundtracks the player can pick (User menu).
const USER_DIRS = ["user://", "user://soundtracks/"]

enum Kind {
	TRACK,  ## stream + optional might
	QUIZ,   ## stream + might, plus optional own rush and ambush
	RUSH,   ## a single stream
	AMBUSH, ## prelude played once, then a loop
}

## Which SoundtrackTrack fields each kind uses (also what the editor shows).
const KIND_FIELDS = {
	Kind.TRACK: ["stream", "might"],
	Kind.QUIZ: ["stream", "might", "rush", "ambush_prelude", "ambush"],
	Kind.RUSH: ["stream"],
	Kind.AMBUSH: ["ambush_prelude", "ambush"],
}

const QUIZ_LEVELS = ["Practice", "1st Test", "2nd Test", "Dissertation", "Exam",
	"Recurrence Exam", "Extraordinary Exam"]
const JOURNEY_STAGES = ["Before the journey", "Test 1", "Test 2", "Dissertation", "Reposition",
	"Exam", "Recurrence Exam", "Extraordinary Exam", "Finished"]

@export var name:= "New Soundtrack"
## key -> Array of SoundtrackTrack. Slots that allow several tracks pick one at random.
@export var slots: Dictionary[StringName, Array] = {}
## Companion files baked in by save_bundled (the ranked x_s.ogg ... x_f.ogg versions), keyed by
## the path they came from, so a saved soundtrack never reaches back into res:// for them.
@export var extras: Dictionary[String, AudioStream] = {}

## Every category, in the order the editor lists them.
## { key, label, group, kind, multiple }
static func categories() -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		{key = &"intro", label = "Intro", group = "Menus", kind = Kind.TRACK, multiple = false},
		{key = &"main_menu", label = "Main Menu", group = "Menus", kind = Kind.TRACK, multiple = false},
		{key = &"freestyle", label = "Freestyle", group = "Menus", kind = Kind.TRACK, multiple = false},
		{key = &"data_question", label = "Manipulate Questions", group = "Menus", kind = Kind.TRACK, multiple = false},
		{key = &"sync", label = "Sync", group = "Menus", kind = Kind.TRACK, multiple = false},
		{key = &"rush", label = "Default Rush", group = "Quiz", kind = Kind.RUSH, multiple = true},
		{key = &"ambush", label = "Default Ambush", group = "Quiz", kind = Kind.AMBUSH, multiple = true},
	]
	for level in QUIZ_LEVELS.size():
		if level == EXTRAORDINARY_LEVEL:
			# Extraordinary moves on to the next track as each test's questions are all solved.
			for phase in EXTRAORDINARY_PHASES.size():
				list.push_back({key = extraordinary_key(phase), label = "%d - %s (%s)" % [level, QUIZ_LEVELS[level], EXTRAORDINARY_PHASES[phase]],
					group = "Quiz Levels", kind = Kind.QUIZ, multiple = true})
			continue
		list.push_back({key = quiz_key(level), label = "%d - %s" % [level, QUIZ_LEVELS[level]] + (" (default for every level)" if level == 0 else ""),
			group = "Quiz Levels", kind = Kind.QUIZ, multiple = true})
	for stage in JOURNEY_STAGES.size():
		var label = "%d - %s" % [stage, JOURNEY_STAGES[stage]]
		if stage == JOURNEY_STAGES.size() - 1:
			label += " (ranked: pick x.ogg, plays x_s / x_a / ... x_f by performance)"
		list.push_back({key = journey_key(stage), label = label,
			group = "Journey Stages", kind = Kind.TRACK, multiple = false})
	return list

const EXTRAORDINARY_LEVEL = 6
## Slots played through play_ranked, whose x_<rank> versions get baked in too.
static var RANKED_KEYS: Array[StringName] = [journey_key(JOURNEY_STAGES.size() - 1)]
const EXTRAORDINARY_PHASES = ["1st Test questions", "2nd Test questions", "Exam questions"]
## Rank suffixes from best to worst, as in score_s ... score_f.
const RANKS = ["s", "a", "b", "c", "d", "e", "f"]

static func quiz_key(level: int) -> StringName:
	if level == EXTRAORDINARY_LEVEL: return extraordinary_key(0)
	return StringName("quiz_%d" % level)

static func extraordinary_key(phase: int) -> StringName:
	return StringName("quiz_6_%d" % (phase + 1))

static func journey_key(stage: int) -> StringName:
	return StringName("journey_%d" % stage)

# ==============================================================================
# DEFAULT SOUNDTRACK
# ==============================================================================
static var _default: Soundtrack
static var _default_looked_up:= false
## The soundtrack the player picked (Data.soundtrack_path); "" = the default one.
static var chosen_path:= ""

## The soundtrack the game plays: the player's pick, else the first of DEFAULT_PATHS that
## exists; null if none does.
static func get_default() -> Soundtrack:
	if !_default_looked_up:
		_default_looked_up = true
		var paths = DEFAULT_PATHS.duplicate()
		if !chosen_path.is_empty(): paths.push_front(chosen_path)
		for path in paths:
			if ResourceLoader.exists(path):
				_default = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Soundtrack
				if _default != null: break
	return _default

## Plays `path` from now on ("" = the default soundtrack).
static func choose(path: String) -> void:
	chosen_path = path
	reload_default()

## Every soundtrack the player can pick: [{path, name}] (name = file name), DEFAULT_PATHS first, then USER_DIRS.
static func list_available() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var paths: Array = DEFAULT_PATHS.duplicate()
	for dir in USER_DIRS:
		if !DirAccess.dir_exists_absolute(dir): continue
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() == "res" && !paths.has(dir + file): paths.push_back(dir + file)
	# Listed by file name: loading each one would read all its music.
	for path in paths:
		if ResourceLoader.exists(path, "Resource"): list.push_back({path = path, name = path.get_file().get_basename()})
	return list

## Forget the cached default (e.g. after the editor saved a new one).
static func reload_default() -> void:
	_default = null
	_default_looked_up = false

## Puts a track of `key` from the default soundtrack on `bgm` (and its might on
## `might_player`) and plays them. Stops both if there's nothing to play.
## Returns the chosen track (null if none), so callers can ask for its rush/ambush.
## `fallback` is used when the slot is empty.
static func play(key: StringName, bgm: AudioStreamPlayer, might_player: AudioStreamPlayer = null, from:= 0.0, fallback:= &"") -> SoundtrackTrack:
	var soundtrack = get_default()
	var track = soundtrack.pick(key) if soundtrack != null else null
	if track == null && !fallback.is_empty() && soundtrack != null:
		track = soundtrack.pick(fallback)
	_play_on(bgm, track.stream if track != null else null, from)
	if might_player != null:
		_play_on(might_player, track.get_might() if track != null else null, from)
	return track

## Quiz music: the level's tracks, else Practice's.
static func play_quiz(level: int, bgm: AudioStreamPlayer, might_player: AudioStreamPlayer = null) -> SoundtrackTrack:
	return play(quiz_key(level), bgm, might_player, 0.0, quiz_key(0))

## Plays the ranked version of the slot's track: x.ogg -> x_<rank>.ogg, else the closest rank
## that exists (worse first, then better), else x.ogg itself.
static func play_ranked(key: StringName, rank: String, bgm: AudioStreamPlayer) -> void:
	var soundtrack = get_default()
	var track = soundtrack.pick(key) if soundtrack != null else null
	_play_on(bgm, soundtrack.ranked(track.stream, rank) if track != null && track.stream != null else null)

func ranked(stream: AudioStream, rank: String) -> AudioStream:
	var index = maxi(RANKS.find(rank), 0)
	for i in range(index, RANKS.size()) + range(index - 1, -1, -1):
		var found = find_companion(stream, "_" + RANKS[i])
		if found != null: return found
	return stream

## The file a stream came from: its path, or for music baked into a soundtrack, the path it
## was baked from (kept in its name).
static func source_path(stream: AudioStream) -> String:
	if stream == null: return ""
	return stream.resource_path if !stream.resource_path.is_empty() else stream.resource_name

## <stream>`suffix`.<ext> (as in x.ogg -> x_s.ogg): baked into this soundtrack, else (only if
## it wasn't baked, e.g. added to the project since) from the project; null if neither has it.
func find_companion(stream: AudioStream, suffix: String) -> AudioStream:
	var source = source_path(stream)
	if source.is_empty(): return null
	var path = "%s%s.%s" % [source.get_basename(), suffix, source.get_extension()]
	if extras.has(path): return extras[path]
	if ResourceLoader.exists(path): return load(path)
	return null

static func _play_on(player: AudioStreamPlayer, stream: AudioStream, from:= 0.0) -> void:
	player.stop()
	player.stream = stream
	if stream != null: player.play(from)

# ==============================================================================
# LOOKUP
# ==============================================================================
func get_tracks(key: StringName) -> Array:
	return slots.get(key, []).filter(func (t): return t != null && !t.is_empty())

## A random track of the slot, or null.
func pick(key: StringName) -> SoundtrackTrack:
	var tracks = get_tracks(key)
	return null if tracks.is_empty() else tracks[randi() % tracks.size()]

## The track's own rush, else a default rush, else null.
func get_rush(track: SoundtrackTrack = null) -> AudioStream:
	if track != null && track.rush != null: return track.rush
	var fallback = pick(&"rush")
	return fallback.stream if fallback != null else null

## [prelude, loop] — the track's own ambush if it has one, else a default one. Either may be null.
func get_ambush(track: SoundtrackTrack = null) -> Array:
	var source = track if track != null && (track.ambush != null || track.ambush_prelude != null) else pick(&"ambush")
	if source == null: return [null, null]
	return [source.ambush_prelude, source.ambush]

# ==============================================================================
# SAVING
# ==============================================================================
## Saves a self-contained copy with every music file baked into the .res itself, so playing
## it never loads the .ogg files. Companions found by name are baked too: x_might.ogg as
## the track's might, and x_s.ogg ... x_f.ogg for ranked slots.
## (ResourceSaver's FLAG_BUNDLE_RESOURCES writes files that don't load back, so each stream
## is copied without its path instead, which makes it get saved inside the file.)
func save_bundled(path: String) -> Error:
	var copy: Soundtrack = duplicate()
	copy.slots = {}
	copy.extras = {}
	var baked = {} # original stream -> pathless copy, so a reused file is stored once
	var bake = func (stream: AudioStream) -> AudioStream:
		if stream == null: return null
		if stream.resource_path.is_empty(): return stream # already baked
		if !baked.has(stream):
			baked[stream] = stream.duplicate()
			# Remember the original file, so the editor can show and re-save it.
			baked[stream].resource_name = stream.resource_path
		return baked[stream]
	for key in slots:
		copy.slots[key] = slots[key].map(func (track: SoundtrackTrack):
			var t: SoundtrackTrack = track.duplicate()
			t.might = t.get_might()
			for field in ["stream", "might", "rush", "ambush_prelude", "ambush"]:
				t.set(field, bake.call(t.get(field)))
			return t
		)
	for key in RANKED_KEYS:
		for track in get_tracks(key):
			for rank in RANKS:
				var stream = find_companion(track.stream, "_" + rank)
				if stream != null: copy.extras[source_path(stream)] = bake.call(stream)
	var err = ResourceSaver.save(copy, path, ResourceSaver.FLAG_COMPRESS)
	if err == OK: reload_default()
	return err
