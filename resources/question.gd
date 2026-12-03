@tool
class_name Question
extends Resource

@export_category('Identifiers')
@export var id: int
@export var subject_id: int
@export var created_at: int
@export var last_time_edited: int
@export var tags: Array

@export_category('Sensory Add-Ons')
@export var mediaset_id: int
## Image the Label type draws its areas on.
@export var label_mediaset_id: int

@export_category('Data')
@export var question: PackedStringArray
@export var answer = [{"texts": [""]}]
@export var choices:= []
@export var columns: Array
@export var match_a: Dictionary
@export var match_b: Dictionary
@export var labels: Array
## Mindmap answer: [{"texts": [main, alts...], "parent": index or -1, "position": [x, y]}]. Root first.
@export var schema: Array = []
@export var variables:= []

@export var level: int = 1

@export_category('Question Types')
@export var is_open:= false
@export var is_choice:= false
@export var is_table:= false
@export var is_label:= false
@export var is_connect:= false
@export var is_schema:= false

@export_category('Question Add-Ons')
@export var is_order: bool = false
@export var is_strict: bool = false
@export var is_gap: bool = false
## Unused: Strict on a Choice question now does what Veracity did. Kept for the cloud payload.
@export var is_veracity: bool = false
## Unused: any number of alternatives can always be circled, as on paper (see allows_many_choices).
## Kept for the cloud payload and old saves.
@export var is_multichoice: bool = false
@export var is_shuffle: bool = false
## Choice (V/F) and Table: every V/F or open cell is still corrected on its own, but the
## question is graded as one unit — all of them right, or the question is wrong.
## Off: each one earns its own share of the question's points.
@export var is_unit: bool = false

@export_category('Experience')
@export var parents: Array
@export var experience_level:= 1
@export var experience: float
@export var is_level_up_queued: bool
@export_group("Streaks")
@export var appearances: int
@export var hits: int
@export var misses: int
@export var hit_streak: int
@export var miss_streak: int
@export var last_time_leveled: float

@export_group("Level History")
## experience_level -> {reached_at, time_spent, hits, misses, run, best_hit_streak, best_miss_streak}.
## `run` is the current streak at that level: +n hits in a row, -n misses in a row.
@export var level_history: Dictionary = {}
## Answer index (as text) -> {alt text -> {hits, last_hit}}. Which alternative of each answer
## was gotten right, so corrections can show the one being learned. Cleared when edited.
@export var alt_stats: Dictionary = {}

@export_category("Quiz Answer")
## What was answered, saved with the quiz's copy of the question.
@export var attempt := []
@export var attempt_correct:= false
@export var attempt_index:= 0
@export var formulated_variables := []
@export var attempt_type: String
@export var is_ambush:= false

## Gap + Open: the question's text holds this where each blank goes; answer i fills blank i.
const GAP_TOKEN = "{_}"

func is_gap_open() -> bool:
	return is_open && is_gap && !question.is_empty() && question[0].contains(GAP_TOKEN)

## The question text for lists and previews: blanks shown as lines.
func display_text(index:= 0) -> String:
	if index >= question.size(): return ""
	return question[index].replace(GAP_TOKEN, "____")

func get_types() -> Array:
	var types = []
	if is_open: types.push_back('open')
	if is_choice: types.push_back('choice')
	if is_table: types.push_back('table')
	if is_label: types.push_back('label')
	if is_connect: types.push_back('connect')
	if is_schema: types.push_back('schema')
	return types

func get_parameters() -> Array:
	var parameters = []
	if is_strict: parameters.push_back('strict')
	if is_shuffle: parameters.push_back('shuffle')
	if is_order: parameters.push_back('order')
	if is_gap: parameters.push_back('gap')
	if is_unit: parameters.push_back('unit')
	return parameters

# ==============================================================================
# TYPE DATA
# ==============================================================================
static func entry_has_content(entry) -> bool:
	if !(entry is Dictionary): return false
	if int(entry.get("mediaset_id", 0)) > 0: return true
	return Array(entry.get("texts", [])).any(func (text): return !str(text).strip_edges().is_empty())

func get_true_answers() -> Array:
	return answer.filter(entry_has_content)

func get_wrong_choices() -> Array:
	return choices.filter(entry_has_content)

## Whether a Choice attempt lets more than one option be picked: always, as on a paper test.
## How many are right is for the question's text to say (or for the student to work out).
func allows_many_choices() -> bool:
	return is_choice

## Choice with Strict: each option is marked true or false instead of picked.
func is_choice_marked() -> bool:
	return is_choice && is_strict

## Whether each V/F or open table cell earns its own share of the points (Unit off), rather
## than the question being right or wrong as a whole.
func is_itemized() -> bool:
	return !is_unit

## Match rows as [{"a": [alts], "b": [alts]}] in their authored order, empty rows dropped.
func get_match_pairs() -> Array:
	var keys = match_a.keys()
	keys.sort_custom(func (x, y): return int(x) < int(y))
	var pairs = []
	for key in keys:
		var a = Array(match_a[key])
		var b = Array(match_b.get(key, match_b.get(str(key), match_b.get(int(key), [""]))))
		if a.is_empty() || b.is_empty(): continue
		if str(a[0]).strip_edges().is_empty() && str(b[0]).strip_edges().is_empty(): continue
		pairs.push_back({"a": a, "b": b})
	return pairs

func has_open_table_cells() -> bool:
	for column in columns:
		for cell in column:
			if cell is Dictionary && cell.get("is_open", false): return true
	return false

## Types this question can actually be quizzed as, given what was filled in.
func get_quiz_types() -> Array:
	var types = []
	if is_open && !get_true_answers().is_empty(): types.push_back('open')
	if is_choice && (get_true_answers().size() + get_wrong_choices().size()) > 1: types.push_back('choice')
	if is_connect && get_match_pairs().size() > 1: types.push_back('connect')
	# With Gap the whole table is written from scratch, so it needs no open cells.
	if is_table && !columns.is_empty() && (has_open_table_cells() || is_gap): types.push_back('table')
	if is_label && !labels.is_empty() && get_label_texture() != null: types.push_back('label')
	if is_schema && schema.size() > 1: types.push_back('schema')
	return types

## Picks how this question will be asked and builds what that attempt shows.
## `only_types` limits the choice (falls back to every type that works).
func formulate(only_types: Array = []) -> void:
	randomize()
	var types = get_quiz_types()
	var limited = types.filter(func (t): return t in only_types)
	if !limited.is_empty(): types = limited
	if types.is_empty(): types = ['open']
	attempt_type = types.pick_random()
	formulated_variables = []
	match attempt_type:
		"choice":
			formulated_variables = build_choice_options()
		"connect":
			formulated_variables = [build_match_layout()]
		"table":
			formulated_variables = [{"table": build_table_layout()}]

## Every mediaset this question points at: id -> roles ("question", "answer", "choice", "label").
func get_media_uses() -> Dictionary:
	var uses = {}
	var add = func (media_id, role: String):
		media_id = int(media_id)
		if media_id <= 0: return
		if !uses.has(media_id): uses[media_id] = []
		if !(role in uses[media_id]): uses[media_id].push_back(role)
	add.call(mediaset_id, "question")
	add.call(label_mediaset_id, "label")
	for entry in answer:
		if entry is Dictionary: add.call(entry.get("mediaset_id", 0), "answer")
	for entry in choices:
		if entry is Dictionary: add.call(entry.get("mediaset_id", 0), "choice")
	return uses

func has_tag(tag: String) -> bool:
	return tags.any(func (t): return str(t).strip_edges().to_lower() == tag.to_lower())

## Mini test 1 or 2 question: tagged "MT1"/"MT2", or tagged "MT" with level 1/2.
func is_mini_test(which: int) -> bool:
	return has_tag("MT%d" % which) || (has_tag("MT") && level == which)

static func random_text(texts: Array) -> String:
	var filled = texts.filter(func (text): return !str(text).strip_edges().is_empty())
	if filled.is_empty(): return ""
	return str(filled.pick_random())

## The options a Choice attempt shows: every right answer and every wrong choice, shuffled.
func build_choice_options() -> Array:
	var options = []
	for entry in get_true_answers():
		options.push_back({"text": random_text(entry.get("texts", [])), "veracity": true,
			"mediaset_id": int(entry.get("mediaset_id", 0))})
	for entry in get_wrong_choices():
		options.push_back({"text": random_text(entry.get("texts", [])), "veracity": false,
			"mediaset_id": int(entry.get("mediaset_id", 0))})
	options.shuffle()
	return options

## Match display: one alt picked per side, rows shuffled by the Shuffle parameter.
func build_match_layout() -> Dictionary:
	var pairs = get_match_pairs().map(func (pair): return {
		"a": pair["a"], "b": pair["b"],
		"a_text": random_text(pair["a"]), "b_text": random_text(pair["b"])
	})
	if is_shuffle: pairs.shuffle()
	var b_order = range(pairs.size())
	for i in range(8): # A few tries so B doesn't start already solved.
		b_order.shuffle()
		if pairs.size() < 2 || b_order != range(pairs.size()): break
	return {"pairs": pairs, "b_order": b_order}

## Table display: with Shuffle on, rows or columns are reordered (whichever holds the blanks).
func build_table_layout() -> Array:
	var cols: Array = columns.duplicate(true)
	if !is_shuffle || cols.is_empty(): return cols
	var row_count: int = cols[0].size()
	# A row/column is "empty" when most of its cells are open. The first row and column are
	# headers, so their cells don't count in that judgement.
	var open_rows = 0
	for r in range(1, row_count):
		var opens = range(1, cols.size()).filter(func (c): return cols[c][r].get("is_open", false)).size()
		if opens * 2 > cols.size() - 1: open_rows += 1
	var open_columns = 0
	for c in range(1, cols.size()):
		var opens = range(1, row_count).filter(func (r): return cols[c][r].get("is_open", false)).size()
		if opens * 2 > row_count - 1: open_columns += 1
	if open_rows >= open_columns:
		var first = 0 if range(cols.size()).all(func (c): return cols[c][0].get("is_open", false)) else 1
		var order = range(first, row_count)
		order.shuffle()
		order = range(0, first) + order
		cols = cols.map(func (column): return order.map(func (r): return column[r]))
	else:
		var first = 0 if cols[0].all(func (cell): return cell.get("is_open", false)) else 1
		var order = range(first, cols.size())
		order.shuffle()
		order = range(0, first) + order
		cols = order.map(func (c): return cols[c])
	return cols

static func load_mediaset(id_to_load: int) -> Mediaset:
	if id_to_load <= 0: return null
	var path = "user://mediasets/" + str(id_to_load).lpad(10, '0') + ".res"
	if !FileAccess.file_exists(path): return SecureStore.load_media(id_to_load) # someone else's, encrypted
	if !ResourceLoader.exists(path): return null
	return ResourceLoader.load(path) as Mediaset

static func load_first_image(id_to_load: int) -> Texture2D:
	var media = load_mediaset(id_to_load)
	if media == null || media.images.is_empty(): return null
	return media.images[0]

func get_label_texture() -> Texture2D:
	return load_first_image(label_mediaset_id)

func get_subject() -> Subject:
	return ResourceLoader.load("user://subjects/" + str(subject_id).lpad(10, '0') + ".tres")

func get_mediaset() -> Mediaset:
	return load_mediaset(mediaset_id)

func get_or_create_mediaset() -> Mediaset:
	if has_media():
		return get_mediaset()
	else:
		var media = Mediaset.new()
		media.create()
		mediaset_id = media.id
		return media

## Its file without the extension: .tres normally, .sec (encrypted) in someone else's subject.
func get_base_path() -> String:
	return "user://subjects/" + str(subject_id).lpad(10, '0') + "/" + str(id).lpad(10, '0')

func get_file_path() -> String:
	return get_base_path() + (SecureStore.EXT if SecureStore.is_secure_subject(subject_id) else ".tres")

## The cloud's copy: every saved property (quiz scratch fields left out). See Cloud.
func get_dictionary() -> Dictionary:
	return {"subject_id": subject_id, "local_id": id, "data": Cloud.encode(self, Cloud.QUIZ_ONLY)}

## Takes the cloud's copy ({subject_id, local_id, data}) back in.
func absorb_dictionary(dict: Dictionary) -> void:
	var values: Dictionary = dict.get("data", dict)
	Cloud.decode(self, values)
	id = int(dict.get("local_id", values.get("id", id)))
	subject_id = int(dict.get("subject_id", values.get("subject_id", subject_id)))

## Questions of a shared subject's local copy don't go up by themselves (they'd land in the
## player's own library under the wrong subject).
func is_in_shared_copy() -> bool:
	if Engine.is_editor_hint() || Main == null: return false
	return SecureStore.is_secure_subject(subject_id)

func create() -> void:
	id = get_subject().next_question_id(true)
	save()

func erase(post:= true) -> void:
	SecureStore.remove_any(get_base_path())
	if post && !is_in_shared_copy():
		Cloud.send("/api/questions/%d/%d" % [subject_id, id], HTTPClient.METHOD_DELETE, null)
	elif post && get_subject() != null && get_subject().is_maintained_here():
		var s = get_subject()
		Cloud.send("/api/questions/%d/%d?owner=%d" % [s.cloud_subject_id, id, s.cloud_owner_id], HTTPClient.METHOD_DELETE, null)

func save(post:= true) -> void:
	if SecureStore.is_secure_subject(subject_id): SecureStore.save_question(self, get_file_path())
	else: ResourceSaver.save(self, get_file_path(), ResourceSaver.FLAG_COMPRESS)
	if post && !is_in_shared_copy():
		Cloud.send("/api/questions", HTTPClient.METHOD_POST, [get_dictionary()])
	elif post && get_subject() != null && get_subject().is_maintained_here():
		send_to_owner()

## A maintainer's edit, into the owner's library: with the owner's subject id and media ids (this
## device renumbered both), without this learner's progress (the server keeps the owner's).
func send_to_owner() -> void:
	var s = get_subject()
	var back = {}
	for theirs in s.cloud_media_map: back[int(s.cloud_media_map[theirs])] = int(theirs)
	var data = Cloud.encode(self, Cloud.QUIZ_ONLY)
	data.subject_id = s.cloud_subject_id
	# Media new on this device has no place in the owner's library: leave theirs as it was.
	for key in ["mediaset_id", "label_mediaset_id"]:
		if int(data.get(key, 0)) > 0:
			if back.has(int(data[key])): data[key] = back[int(data[key])]
			else: data.erase(key)
	for list_key in ["answer", "choices"]:
		for entry in data.get(list_key, []):
			if entry is Dictionary && int(entry.get("mediaset_id", 0)) > 0:
				entry.mediaset_id = back.get(int(entry.mediaset_id), 0)
	Cloud.send("/api/subjects/%d/questions/sync?owner=%d" % [s.cloud_subject_id, s.cloud_owner_id], HTTPClient.METHOD_POST,
		[{"local_id": id, "data": data}])

func save_to_quiz(quiz_id: int, attempt_id:= id):
	appearances += 1
	attempt_index = attempt_id
	save(false)
	
	var quiz_id_dir = str(quiz_id).lpad(10, '0') + '/'
	var base = "user://quizzes/" + quiz_id_dir + str(DirAccess.get_files_at("user://quizzes/" + quiz_id_dir).size()).lpad(10, '0')
	# Someone else's questions stay encrypted in quizzes too.
	if SecureStore.is_secure_subject(subject_id): SecureStore.save_question(self, base + SecureStore.EXT, false)
	else: ResourceSaver.save(self, base + ".tres", ResourceSaver.FLAG_COMPRESS)

# ==============================================================================
# LEVELING
# ==============================================================================
func hit(is_in_journey:= false) -> void:
	hits += 1
	hit_streak += 1
	note_result(true)
	if ((!is_in_journey && hit_streak > 1) || is_in_journey || experience_level > 4 && miss_streak < 1) && !is_level_up_queued:
		var next_level = experience_level + 1
		hit_streak = 0
		set_experience_level(next_level)
		queue_level_up(next_level)
	miss_streak = 0
	save(false)

func miss(is_in_journey:= false) -> void:
	misses += 1
	miss_streak += 1
	hit_streak = 0
	note_result(false)
	if ((!is_in_journey && miss_streak > 1) || is_in_journey) && !is_level_up_queued && experience_level > 1:
		miss_streak = 0
		set_experience_level(experience_level - 1)
	save(false)

## Changes the level, keeping the level history and the subject's experience in step.
func set_experience_level(to: int) -> void:
	to = clampi(to, 1, 15)
	if to == experience_level: return
	var now = Time.get_unix_time_from_system()
	var old = get_level_stats(experience_level)
	if old["reached_at"] > 0: old["time_spent"] += maxf(now - old["reached_at"], 0.0)
	var delta = to - experience_level
	experience_level = to
	var new = get_level_stats(to)
	new["reached_at"] = now
	new["run"] = 0
	if Main != null: Main.queue_experience(subject_id, delta)

## The history entry of a level (made on first use).
func get_level_stats(lvl: int) -> Dictionary:
	if !level_history.has(lvl):
		var reached = 0.0
		if lvl == experience_level:
			reached = last_time_leveled if last_time_leveled > 0 else float(created_at)
		level_history[lvl] = {"reached_at": reached, "time_spent": 0.0, "hits": 0, "misses": 0,
			"run": 0, "best_hit_streak": 0, "best_miss_streak": 0}
	return level_history[lvl]

func note_result(right: bool) -> void:
	var stats = get_level_stats(experience_level)
	if right:
		stats["hits"] += 1
		stats["run"] = stats["run"] + 1 if stats["run"] > 0 else 1
		stats["best_hit_streak"] = maxi(stats["best_hit_streak"], stats["run"])
	else:
		stats["misses"] += 1
		stats["run"] = stats["run"] - 1 if stats["run"] < 0 else -1
		stats["best_miss_streak"] = maxi(stats["best_miss_streak"], -stats["run"])

## Seconds spent at a level, counting the time so far if it's the current one.
func get_time_at_level(lvl: int) -> float:
	if !level_history.has(lvl) && lvl != experience_level: return 0.0
	var stats = get_level_stats(lvl)
	var spent: float = stats["time_spent"]
	if lvl == experience_level && stats["reached_at"] > 0:
		spent += Time.get_unix_time_from_system() - stats["reached_at"]
	return spent

func record_alt_hit(answer_index: int, alt: String) -> void:
	var key = str(answer_index)
	var alts: Dictionary = alt_stats.get(key, {})
	var entry: Dictionary = alts.get(alt, {"hits": 0, "last_hit": 0.0})
	entry["hits"] += 1
	entry["last_hit"] = Time.get_unix_time_from_system()
	alts[alt] = entry
	alt_stats[key] = alts

## The alternative of answer `answer_index` last gotten right, if it's still one of `alts`.
func preferred_alt(answer_index: int, alts: Array) -> String:
	var best = ""
	var best_time = -1.0
	var stats: Dictionary = alt_stats.get(str(answer_index), {})
	for alt in stats:
		if alt in alts && stats[alt]["last_hit"] > best_time:
			best = alt
			best_time = stats[alt]["last_hit"]
	return best

func queue_level_up(to_level: int) -> void:
	is_level_up_queued = true
	var due_time:= 0.0
	match to_level:
		2: due_time = 15 * 60
		3: due_time = 1 * 60 * 60
		4: due_time = 8 * 60 * 60
		5: due_time = 24 * 60 * 60
		6: due_time = 3 * 24 * 60 * 60
		7: due_time = 6 * 24 * 60 * 60
		8: due_time = 12 * 24 * 60 * 60
		9: due_time = 19 * 24 * 60 * 60
		10: due_time = 31 * 24 * 60 * 60
		11: due_time = 62 * 24 * 60 * 60
		12: due_time = 124 * 24 * 60 * 60
		13: due_time = 248 * 24 * 60 * 60
		14: due_time = 365 * 24 * 60 * 60

	var level_queue = LevelingQueue.new()
	level_queue.id = Main.data.next_leveling_queue_id()
	level_queue.subject_id = subject_id
	level_queue.question_id = id
	level_queue.due_time = due_time + Time.get_unix_time_from_system()
	level_queue.save()

func finish_level_up() -> void:
	var leveling_queues: Array[LevelingQueue] = Main.data.get_leveling_queues()
	leveling_queues = leveling_queues.filter(func (queue: LevelingQueue):
		return queue.question_id == id
	)
	for leveling_queue in leveling_queues:
		leveling_queue.process_leveling(9999999999.9)
# ==============================================================================
# OTHERS
# ==============================================================================
func are_parents_decent() -> bool:
	var subject = get_subject()
	var verdicts:= parents.map(func (parent_id):
		var parent = subject.get_question(parent_id)
		return parent.experience_level > 3 || parent.is_level_up_queued
	)
	return !verdicts.has(false)

func has_media() -> bool:
	return ![0, null].has(mediaset_id)
