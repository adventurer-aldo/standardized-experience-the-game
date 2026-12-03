class_name QuestionImporter
extends Node
## General question importer. Content scripts (one per slide deck) extend this
## and override get_subject_id(), get_base_tags() and get_sections().
##
## Usage from a parent node:
##   await $ImporterNode.run()        # local only (default)
##   await $ImporterNode.run(true)    # also lets Question.save() post to the cloud
##
## Safe to run more than once: questions whose text already exists in the
## subject are skipped, but still resolved as parents for later questions.
## The whole content file is validated before anything is created; structural
## errors abort the import, style issues are only printed as warnings.
##
## Section format (what content scripts return from get_sections()):
##   [{"tags": ["section tag"], "questions": [
##       {"key": "abc001", "q": "Pergunta?", "a": [["Resposta", "Alternativa"], ["Item 2"]], "p": ["abc000", 313]}
##   ]}]
##   "a": one inner array per required answer item, holding its accepted alternatives
##   "p": parents. A String is a key from the same content file (must appear
##        earlier), an int is an existing question id in the subject
##   "level": optional. 1 = test 1, 2 = test 2, 4 = exam (no other value is accepted).
##        On a section it applies to all its questions, on a question it overrides the
##        section. If absent: get_base_level() (default 1). This is the test the question
##        shows up on, NOT experience_level (study progress), which is never touched here.
##
## QUESTION TYPES (optional; without "type" a question is Open, exactly as before).
##   "type": "open" | "choice" | "match" | "table" | "schema", or ["open", "choice"]
##        (Open and Choice are the only types that combine; the quiz picks one at random).
##        "label" can't be imported: it needs an image, add it in the app.
##   "params": any of "strict", "order", "gap", "shuffle", "multichoice", "unit"
##        strict      every type: case-sensitive answers. On Choice: every option is marked V/F.
##        order       Open: the answer items must be written in their order.
##        gap         Open: "q" holds one "{_}" per blank, answer item i fills blank i
##                    (not with Choice). Table: the student builds the whole table from scratch.
##        shuffle     Match: column A is shuffled too. Table: rows/columns are shuffled.
##        multichoice Choice: more than one option may be picked even with one right answer
##                    (automatic with two or more right answers).
##        unit        Choice (V/F) and Table: graded as one whole (all right or wrong) instead
##                    of each V/F or open cell earning its own share.
##   Per type, what the entry carries (alternatives: an Array of Strings, or one String):
##   open    "a" as above.
##   choice  "a" = the right options (one item each), "wrong": [["Distractor", "alt"], ...]
##           (at least two options in all). An alternative of an option is just another way
##           it may be shown.
##   match   "pairs": [[["A", "alt A"], ["B", "alt B"]], ["A2", "B2"], ...] (at least two).
##   table   "table": rows of cells, first row and first column are headings. A String cell
##           is given; a cell written as ["text"] is open (the student writes it). Cells hold
##           one text, no alternatives. Without "gap" at least one cell must be open.
##   schema  "schema": {"t": ["Root", "alt"], "c": [{"t": "Child", "c": [...]}, ...]}
##           (a tree of at least two nodes; siblings may be written in any order).
##
## EDIT MODE (opt-in). Only when the content script overrides allows_edit() to
## return true. An entry with an "id" edits that existing question instead of
## creating one. Only the fields present are changed ("q", "a", "p", "tags", "level",
## "type", "params", "wrong", "pairs", "table", "schema"; "p", "tags", "type" and "params"
## replace the whole list). "key" is optional on edit entries; if given, later new
## questions can use it as a String parent.
##   {"id": 63, "q": "New text?"}
##   {"id": 63, "q": "New text?", "a": [["Resposta", "Alternativa"]], "p": [62], "tags": ["circulacao"]}
## Without allows_edit() == true, an entry with an "id" aborts the import.
## Editing is idempotent: running the same edit file twice gives the same result.
##
## DELETE MODE (opt-in). Only when the content script overrides allows_delete() to
## return true. An entry {"id": N, "delete": true} erases that existing question.
##   {"id": 3012, "delete": true}
## Delete entries carry no other fields. Safety checks (nothing is changed if one fails):
##   - no question that survives may keep a deleted id as parent; children of a
##     deleted question must be re-parented with an edit entry ({"id": C, "p": [...]})
##     in the same file, and the new parents must exist and must not be deleted
##   - a deleted id cannot also be edited, and cannot be a parent of a new question
##   - a delete of an id that no longer exists is only a warning (re-running is safe)
## Edits run first, then deletes, so re-parenting always happens before erasing.


# ---- Overridden by content scripts -------------------------------------------
func get_subject_id() -> int:
	return 0

func get_base_tags() -> Array:
	return []

## Level given to new questions that have no "level" of their own and whose section has none.
## 1 = test 1, 2 = test 2, 4 = exam. Override to make a whole file one level.
func get_base_level() -> int:
	return 1

func get_sections() -> Array:
	return []

## Opt-in switch for editing existing questions. Leave false unless explicitly requested.
func allows_edit() -> bool:
	return false

## Opt-in switch for deleting existing questions. Leave false unless explicitly requested.
func allows_delete() -> bool:
	return false


# ---- Entry point -------------------------------------------------------------
func run(post_to_cloud := false) -> Array[Question]:
	return import_sections(get_subject_id(), get_base_tags(), get_sections(), post_to_cloud, allows_edit(), allows_delete(), get_base_level())


static func import_sections(subject_id: int, base_tags: Array, sections: Array, post_to_cloud := false, allow_edit := false, allow_delete := false, base_level := 1) -> Array[Question]:
	var created: Array[Question] = []
	var subject: Subject = ResourceLoader.load("user://subjects/" + str(subject_id).lpad(10, "0") + ".tres")
	if subject == null:
		push_error("Importer: subject %d not found" % subject_id)
		return created

	if not validate(subject, sections, allow_edit, allow_delete, base_level):
		push_error("Importer: aborted, fix the errors above. Nothing was created.")
		return created

	var existing_by_text := {}
	for existing in subject.get_questions():
		if existing and existing.question.size() > 0:
			existing_by_text[existing.question[0]] = existing.id

	var key_to_id := {}
	var skipped := 0
	var edited := 0
	var delete_ids := []
	var now := int(Time.get_unix_time_from_system())

	for section in sections:
		for data in section["questions"]:
			if data.has("id") and data.get("delete", false):
				delete_ids.push_back(int(data["id"]))
				continue
			if data.has("id"):
				var target: Question = subject.get_question(int(data["id"]))
				print("Importer: edit %d: %s" % [target.id, " ".join(target.question)])
				apply_content(target, data)
				if data.has("q"):
					print("   -> ", data["q"])
				if data.has("p"):
					var new_parents := []
					for parent in data["p"]:
						new_parents.push_back(key_to_id[parent] if parent is String else int(parent))
					target.parents = new_parents
				if data.has("tags"):
					target.tags = data["tags"].duplicate()
				if data.has("level"):
					target.level = int(data["level"])
				if data.has("q") or data.has("a"):
					target.alt_stats = {} # Like the app's editor: learned alternatives may have changed.
				target.last_time_edited = now
				target.save(post_to_cloud)
				if data.has("key"):
					key_to_id[data["key"]] = target.id
				edited += 1
				continue

			if existing_by_text.has(data["q"]):
				key_to_id[data["key"]] = existing_by_text[data["q"]]
				skipped += 1
				continue

			var q := new_question(subject_id, data)
			q.created_at = now
			q.last_time_edited = now
			q.tags = base_tags.duplicate() + section.get("tags", []).duplicate()
			q.level = int(data.get("level", section.get("level", base_level)))

			var parents := []
			for parent in data.get("p", []):
				parents.push_back(key_to_id[parent] if parent is String else int(parent))
			q.parents = parents

			q.id = subject.next_question_id(true)
			q.save(post_to_cloud)
			key_to_id[data["key"]] = q.id
			created.push_back(q)

	var deleted := 0
	for delete_id in delete_ids:
		if subject.has_question(delete_id):
			print("Importer: delete %d: %s" % [delete_id, " ".join(subject.get_question(delete_id).question)])
			subject.erase_question(delete_id, post_to_cloud)
			deleted += 1

	subject.update_experience()
	if created.size() + edited + deleted > 0:
		subject.touch()
		subject.save(false)
	if post_to_cloud:
		subject.save(true)
	print("Importer: created %d, edited %d, deleted %d, skipped %d already present" % [created.size(), edited, deleted, skipped])
	return created


# ---- Building question data --------------------------------------------------
const TYPE_FLAGS := {"open": "is_open", "choice": "is_choice", "match": "is_connect", "table": "is_table", "schema": "is_schema"}
const PARAM_FLAGS := {"strict": "is_strict", "order": "is_order", "gap": "is_gap", "shuffle": "is_shuffle", "multichoice": "is_multichoice", "unit": "is_unit"}
## Which types each parameter does something for (same as the app's editor shows them).
const PARAM_TYPES := {"strict": ["open", "choice", "match", "table", "schema"], "order": ["open"],
	"gap": ["open", "table"], "shuffle": ["match", "table"], "multichoice": ["choice"],
	"unit": ["choice", "table"]}
## Fields that only make sense with a given type.
const TYPE_CONTENT := {"wrong": "choice", "pairs": "match", "table": "table", "schema": "schema"}
const SCHEMA_STEP := Vector2(230, 130)

## A fresh question with the empty placeholders the app's editor expects, then the entry's content.
static func new_question(subject_id: int, data: Dictionary) -> Question:
	var q := Question.new()
	q.subject_id = subject_id
	q.answer = [_entry([""], true)]
	q.choices = [_entry([""], false)]
	q.columns = [[{"is_open": false, "text": ""}]]
	q.match_a = {"0": [""]}
	q.match_b = {"0": [""]}
	q.is_open = true
	apply_content(q, data)
	return q

## Writes the entry's text, answer, type, parameters and type data onto `q`. Fields the entry
## doesn't have stay as they are. "type" and "params" replace the whole set of flags.
static func apply_content(q: Question, data: Dictionary) -> void:
	if data.has("q"):
		q.question = PackedStringArray([data["q"]])
	if data.has("a"):
		q.answer = data["a"].map(func (alternatives): return _entry(alternatives, true))
	if data.has("type"):
		var types := _types_of(data)
		for type in TYPE_FLAGS:
			q.set(TYPE_FLAGS[type], type in types)
		q.is_label = false
	if data.has("params"):
		for param in PARAM_FLAGS:
			q.set(PARAM_FLAGS[param], param in data["params"])
	if data.has("wrong"):
		q.choices = data["wrong"].map(func (alternatives): return _entry(alternatives, false))
	if data.has("pairs"):
		var match_a := {}
		var match_b := {}
		for i in data["pairs"].size():
			match_a[i] = PackedStringArray(_alts(data["pairs"][i][0]))
			match_b[i] = PackedStringArray(_alts(data["pairs"][i][1]))
		q.match_a = match_a
		q.match_b = match_b
	if data.has("table"):
		var rows: Array = data["table"]
		var columns := []
		for c in rows[0].size():
			columns.push_back(rows.map(func (row): return {"text": _cell_text(row[c]), "is_open": row[c] is Array}))
		q.columns = columns
	if data.has("schema"):
		q.schema = _flatten_schema(data["schema"])

static func _entry(alternatives, veracity: bool) -> Dictionary:
	return {"media": [], "texts": _alts(alternatives), "veracity": veracity}

## An alternatives field as an Array of Strings (one String is accepted too).
static func _alts(value) -> Array:
	if value is String:
		return [value]
	return Array(value).map(func (text): return str(text))

static func _cell_text(cell) -> String:
	return str(cell[0]) if cell is Array else str(cell)

static func _types_of(data: Dictionary) -> Array:
	var type = data.get("type", "open")
	return [type] if type is String else Array(type)

## Tree {"t", "c"} -> the app's flat list, root first, each parent before its children,
## laid out in layers so the editor shows it untangled.
static func _flatten_schema(root: Dictionary) -> Array:
	var flat := []
	var queue := [[root, -1, 0]]
	while not queue.is_empty():
		var item: Array = queue.pop_front()
		var index := flat.size()
		flat.push_back({"texts": _alts(item[0].get("t", [""])), "parent": item[1], "depth": item[2], "position": [0.0, 0.0]})
		for child in item[0].get("c", []):
			queue.push_back([child, index, item[2] + 1])
	var next_leaf := [0]
	_place_schema(flat, 0, next_leaf)
	for node in flat:
		node.erase("depth")
	return flat

## Leaves get consecutive columns; a parent sits centred over its children.
static func _place_schema(flat: Array, index: int, next_leaf: Array) -> float:
	var kids: Array = range(flat.size()).filter(func (i): return flat[i]["parent"] == index)
	var x: float
	if kids.is_empty():
		x = next_leaf[0] * SCHEMA_STEP.x
		next_leaf[0] += 1
	else:
		var xs: Array = kids.map(func (k): return _place_schema(flat, k, next_leaf))
		x = (xs[0] + xs[-1]) / 2.0
	flat[index]["position"] = [x + 140.0, flat[index]["depth"] * SCHEMA_STEP.y + 60.0]
	return x


# ---- Validation --------------------------------------------------------------
const LEADING_ARTICLES := ["É ", "Uma ", "Um ", "A ", "O ", "Os ", "As "]

const ISOLATION_PATTERN := "(?i)\\b(este|esta|estes|estas|isto|isso|esse|essa|esses|essas|nest[ea]s?|dest[ea]s?|dess[ea]s?|ness[ea]s?|aquel[ea]s?|acima|abaixo|anterior|anteriormente|supracitad[oa]s?|referid[oa]s?|segundo o slide|neste capítulo|outros?|outras?|também|de novo)\\b"
const CONTENT_FIELDS := ["q", "a", "type", "params", "wrong", "pairs", "table", "schema"]
const NEW_FIELDS := ["key", "p", "level"] + CONTENT_FIELDS
const EDIT_FIELDS := ["id", "key", "p", "tags", "level", "delete"] + CONTENT_FIELDS
const VALID_LEVELS := [1, 2, 4]  # 1 = test 1, 2 = test 2, 4 = exam

static func _isolation_check(key: String, text: String) -> void:
	var m := RegEx.create_from_string(ISOLATION_PATTERN).search(text.replace(Question.GAP_TOKEN, " "))
	if m:
		push_warning("Importer isolation (%s): question may depend on another ('%s'): \"%s\"" % [key, m.get_string(), text])


static func validate(subject: Subject, sections: Array, allow_edit := false, allow_delete := false, base_level := 1) -> bool:
	var ok := true
	if not _level_check("base level", base_level):
		ok = false
	var key_levels := {}  # key -> level of new/edited entries seen so far
	var seen := {}
	var edited_ids := {}
	var delete_set := {}
	var new_parents := {}  # id -> parents after edits (only ids edited with "p")
	for section in sections:
		for data in section.get("questions", []):
			if data.has("id") and data.get("delete", false):
				var del_id := int(data["id"])
				var del_label := "id %d" % del_id
				if not allow_delete:
					push_error("Importer: delete entry (%s) but allows_delete() is false" % del_label)
					ok = false
				for field in data:
					if not field in ["id", "delete"]:
						push_error("Importer: %s is a delete entry and must not have field '%s'" % [del_label, field])
						ok = false
				if delete_set.has(del_id):
					push_error("Importer: %s deleted twice" % del_label)
					ok = false
				if not subject.has_question(del_id):
					push_warning("Importer: %s does not exist anymore, delete will be skipped" % del_label)
				delete_set[del_id] = true
			elif data.has("id") and data.has("p"):
				new_parents[int(data["id"])] = data["p"]
	for section in sections:
		if section.has("level") and not _level_check("section level", section["level"]):
			ok = false
		for data in section.get("questions", []):
			if data.has("id") and data.get("delete", false):
				continue
			if data.has("id"):
				var label := "id %s" % str(data["id"])
				if delete_set.has(int(data["id"])):
					push_error("Importer: %s is edited and deleted in the same file" % label)
					ok = false
					continue
				if not allow_edit:
					push_error("Importer: edit entry (%s) but allows_edit() is false" % label)
					ok = false
					continue
				for field in data:
					if not field in EDIT_FIELDS:
						push_error("Importer: %s has unknown field '%s'" % [label, field])
						ok = false
				var edit_id := int(data["id"])
				if not subject.has_question(edit_id):
					push_error("Importer: %s does not exist in the subject" % label)
					ok = false
					continue
				if edited_ids.has(edit_id):
					push_error("Importer: %s edited twice" % label)
					ok = false
				edited_ids[edit_id] = true
				if not (data.has("p") or data.has("tags") or data.has("level") or CONTENT_FIELDS.any(func (f): return data.has(f))):
					push_error("Importer: %s changes nothing" % label)
					ok = false
				if data.has("key"):
					if seen.has(data["key"]):
						push_error("Importer: duplicate key %s" % data["key"])
						ok = false
					seen[data["key"]] = true
				for parent in data.get("p", []):
					if parent is String and not seen.has(parent):
						push_error("Importer: %s has parent %s that is not defined earlier" % [label, parent])
						ok = false
					elif not parent is String and int(parent) == edit_id:
						push_error("Importer: %s is its own parent" % label)
						ok = false
					elif not parent is String and not subject.has_question(int(parent)):
						push_error("Importer: %s has existing parent %d that does not exist" % [label, int(parent)])
						ok = false
					elif not parent is String and delete_set.has(int(parent)):
						push_error("Importer: %s has parent %d that is being deleted" % [label, int(parent)])
						ok = false
				if data.has("level") and not _level_check(label, data["level"]):
					ok = false
				if data.has("level") or data.has("p"):
					var edit_level := int(data.get("level", subject.get_question(edit_id).level))
					if data.has("key"):
						key_levels[data["key"]] = edit_level
					_parent_level_check(label, edit_level, data.get("p", subject.get_question(edit_id).parents), subject, key_levels)
				if data.has("q"):
					_isolation_check(label, data["q"])
				if CONTENT_FIELDS.any(func (f): return data.has(f)):
					if not _content_check(label, data, subject.get_question(edit_id)):
						ok = false
				continue

			var key: String = data.get("key", "")
			if key == "" or not data.has("q"):
				push_error("Importer: entry missing key/q: %s" % str(data))
				ok = false
				continue
			if seen.has(key):
				push_error("Importer: duplicate key %s" % key)
				ok = false
			for field in data:
				if not field in NEW_FIELDS:
					push_error("Importer: %s has unknown field '%s'" % [key, field])
					ok = false
			for parent in data.get("p", []):
				if parent is String and not seen.has(parent):
					push_error("Importer: %s has parent %s that is not defined earlier" % [key, parent])
					ok = false
				elif not parent is String and not subject.has_question(int(parent)):
					push_error("Importer: %s has existing parent %d that does not exist" % [key, int(parent)])
					ok = false
				elif not parent is String and delete_set.has(int(parent)):
					push_error("Importer: %s has parent %d that is being deleted" % [key, int(parent)])
					ok = false
			seen[key] = true
			if data.has("level") and not _level_check(key, data["level"]):
				ok = false
			var new_level := int(data.get("level", section.get("level", base_level)))
			key_levels[key] = new_level
			_parent_level_check(key, new_level, data.get("p", []), subject, key_levels)
			_isolation_check(key, data["q"])
			if not _content_check(key, data, null):
				ok = false

	# No surviving question may keep a deleted id as parent (after applying edits).
	if not delete_set.is_empty():
		for existing in subject.get_questions():
			if existing == null or delete_set.has(existing.id):
				continue
			var effective_parents: Array = new_parents.get(existing.id, existing.parents)
			for parent in effective_parents:
				if not parent is String and delete_set.has(int(parent)):
					push_error("Importer: question %d would keep deleted question %d as parent, re-parent it with an edit entry" % [existing.id, int(parent)])
					ok = false
	return ok


## Checks an entry's question data: shapes first, then types and parameters, then (on a copy
## of the question as it would end up) that every type it has can really be quizzed.
## `existing` is the question being edited, null for a new one.
static func _content_check(label: String, data: Dictionary, existing: Question) -> bool:
	var errors := []
	if data.has("q") and (not data["q"] is String or data["q"].strip_edges().is_empty()):
		errors.push_back("'q' must be a non-empty String")
	# --- Shapes (so building the question below can't crash) ---
	if data.has("a"):
		if not data["a"] is Array:
			errors.push_back("'a' must be an Array of answer items")
		else:
			for alternatives in data["a"]:
				if not alternatives is Array or alternatives.is_empty():
					errors.push_back("'a' has an empty or malformed answer item")
	if data.has("wrong"):
		if not data["wrong"] is Array or data["wrong"].is_empty():
			errors.push_back("'wrong' must be a non-empty Array of wrong options")
		else:
			for alternatives in data["wrong"]:
				if not _is_alts(alternatives):
					errors.push_back("'wrong' has an empty or malformed option: %s" % str(alternatives))
	if data.has("pairs"):
		if not data["pairs"] is Array:
			errors.push_back("'pairs' must be an Array of [A, B]")
		else:
			for pair in data["pairs"]:
				if not pair is Array or pair.size() != 2 or not _is_alts(pair[0]) or not _is_alts(pair[1]):
					errors.push_back("'pairs' has a malformed pair (use [[\"A\", \"alt\"], [\"B\"]]): %s" % str(pair))
	if data.has("table"):
		var rows = data["table"]
		if not rows is Array or rows.is_empty() or not rows[0] is Array or rows[0].is_empty():
			errors.push_back("'table' must be a non-empty Array of rows")
		else:
			for row in rows:
				if not row is Array or row.size() != rows[0].size():
					errors.push_back("'table' rows must all have %d cells: %s" % [rows[0].size(), str(row)])
					continue
				for cell in row:
					if cell is Array:
						if cell.size() != 1 or not cell[0] is String or cell[0].strip_edges().is_empty():
							errors.push_back("'table' open cell must be [\"one non-empty text\"] (cells have no alternatives): %s" % str(cell))
					elif not cell is String:
						errors.push_back("'table' cell must be a String or [\"open text\"]: %s" % str(cell))
	if data.has("schema"):
		_schema_shape(data["schema"], errors)
	var types: Array = _types_of(data) if data.has("type") else (existing.get_types() if existing else ["open"])
	if data.has("type"):
		if types.is_empty():
			errors.push_back("'type' is empty")
		for type in types:
			if type == "label":
				errors.push_back("type 'label' needs an image and can't be imported, make it in the app")
			elif not type in TYPE_FLAGS:
				errors.push_back("unknown type '%s' (use %s)" % [str(type), ", ".join(TYPE_FLAGS.keys())])
		if types.size() > 1 and not types.all(func (t): return t in ["open", "choice"]):
			errors.push_back("only 'open' and 'choice' combine, got %s" % str(types))
	var params: Array = data.get("params", existing.get_parameters() if existing else [])
	if data.has("params"):
		if not params is Array:
			errors.push_back("'params' must be an Array")
			params = []
		for param in params:
			if not param in PARAM_FLAGS:
				errors.push_back("unknown param '%s' (use %s)" % [str(param), ", ".join(PARAM_FLAGS.keys())])
			elif not PARAM_TYPES[param].any(func (t): return t in types):
				errors.push_back("param '%s' does nothing for type %s (it works with %s)" % [param, str(types), ", ".join(PARAM_TYPES[param])])
	for field in TYPE_CONTENT:
		if data.has(field) and not TYPE_CONTENT[field] in types:
			errors.push_back("'%s' given but the type has no '%s'" % [field, TYPE_CONTENT[field]])
	if not errors.is_empty():
		for error in errors:
			push_error("Importer: %s: %s" % [label, error])
		return false

	# --- What the question would become ---
	var q: Question = existing.duplicate(true) if existing else new_question(0, data)
	if existing:
		apply_content(q, data)
	var gap_open: bool = q.is_open and q.is_gap
	if gap_open and q.is_choice:
		errors.push_back("Gap on an Open question can't be combined with Choice")
	if gap_open:
		var blanks: int = q.question[0].count(Question.GAP_TOKEN) if not q.question.is_empty() else 0
		if blanks == 0:
			errors.push_back("'gap' on Open needs one \"%s\" in 'q' per blank" % Question.GAP_TOKEN)
		elif blanks != q.get_true_answers().size():
			errors.push_back("'q' has %d blanks but 'a' has %d items (one per blank, in order)" % [blanks, q.get_true_answers().size()])
	elif not q.question.is_empty() and q.question[0].contains(Question.GAP_TOKEN):
		errors.push_back("'q' has \"%s\" blanks but is not Open with 'gap'" % Question.GAP_TOKEN)
	var quizzable: Array = q.get_quiz_types()
	var needs := {"open": "'a' with at least one item", "choice": "at least two options in all ('a' + 'wrong')",
		"connect": "'pairs' with at least two pairs", "table": "'table' with at least one open cell [\"...\"], or the 'gap' param",
		"schema": "'schema' with at least two nodes"}
	for type in q.get_types():
		if type in needs and not type in quizzable:
			errors.push_back("type '%s' can't be quizzed: it needs %s" % ["match" if type == "connect" else type, needs[type]])
	if not errors.is_empty():
		for error in errors:
			push_error("Importer: %s: %s" % [label, error])
		return false

	# --- Style (warnings only) ---
	for alternatives in data.get("a", []):
		for i in alternatives.size():
			_style_check(label, alternatives[i], i == 0)
	for alternatives in data.get("wrong", []):
		var alts := _alts(alternatives)
		for i in alts.size():
			_style_check(label, alts[i], i == 0)
	for pair in data.get("pairs", []):
		for side in pair:
			var alts := _alts(side)
			for i in alts.size():
				_style_check(label, alts[i], i == 0)
	for row in data.get("table", []):
		for cell in row:
			if not _cell_text(cell).is_empty():
				_style_check(label, _cell_text(cell), true)
	for node in (q.schema if data.has("schema") else []):
		for i in node["texts"].size():
			_style_check(label, node["texts"][i], i == 0)
	return true


static func _is_alts(value) -> bool:
	if value is String:
		return not value.strip_edges().is_empty()
	return value is Array and not value.is_empty() and value.all(func (t): return t is String) and not value[0].strip_edges().is_empty()


static func _schema_shape(node, errors: Array) -> void:
	if not node is Dictionary or not node.has("t") or not _is_alts(node["t"]):
		errors.push_back("'schema' node must be {\"t\": [\"text\", \"alt\"], \"c\": [children]}: %s" % str(node))
		return
	for field in node:
		if not field in ["t", "c"]:
			errors.push_back("'schema' node has unknown field '%s'" % field)
	var children = node.get("c", [])
	if not children is Array:
		errors.push_back("'schema' node 'c' must be an Array")
		return
	for child in children:
		_schema_shape(child, errors)


static func _level_check(label: String, level) -> bool:
	if (level is int or level is float) and int(level) in VALID_LEVELS:
		return true
	push_error("Importer: %s has invalid level %s (use 1 = test 1, 2 = test 2, 4 = exam)" % [label, str(level)])
	return false


## A question waits for its parents, so a parent that belongs to a later test than its child
## would hold the child back while the person studies only for the earlier test.
static func _parent_level_check(label: String, level: int, parents: Array, subject: Subject, key_levels: Dictionary) -> void:
	for parent in parents:
		var parent_level := 0
		if parent is String:
			parent_level = int(key_levels.get(parent, 0))
		elif subject.has_question(int(parent)):
			parent_level = subject.get_question(int(parent)).level
		if parent_level > level:
			push_warning("Importer level (%s): level %d question has parent %s of higher level %d, it will wait for a later test" % [label, level, str(parent), parent_level])


static func _style_check(key: String, text: String, is_primary: bool) -> void:
	var problems := []
	for article in LEADING_ARTICLES:
		if is_primary and text.begins_with(article):
			problems.push_back("leading article")
	if text.contains("(") or text.contains(")") or text.contains(":"):
		problems.push_back("parenthesis/colon")
	if text.ends_with("."):
		problems.push_back("full stop")
	if is_primary and (" " + text.to_lower() + " ").contains(" da "):
		problems.push_back("'da' in main answer")
	# Redundant articles and clitics are not allowed in ANY alternative, not only the main answer.
	if RegEx.create_from_string("(?i)(^|\\s)(o|a|os|as|um|uma)\\s").search(text):
		problems.push_back("possible redundant article (keep only prepositional 'a', todos os, numerals)")
	if RegEx.create_from_string("(?i)[a-záéíóúâêôãõç]-(o|a|os|as)\\b").search(text):
		problems.push_back("clitic pronoun (-o/-a/-os/-as)")
	if RegEx.create_from_string("\\d (mmHg|mmH2O|cmH2O|mL|ml|mm|cm|µm|kg|mg|g|mEq|mOsm|dL|L|%|mV|ms|s|min|bpm|mM|mmol|kcal)(?![A-Za-zÀ-ÿ])").search(text):
		problems.push_back("space between number and abbreviated unit")
	if not problems.is_empty():
		push_warning("Importer style (%s): \"%s\" -> %s" % [key, text, ", ".join(problems)])


# ---- Export for new chats ----------------------------------------------------
## Writes a compact list of a subject's questions, to attach to a new chat so the
## AI can pick existing parents. One line per question:
##   id | level | parents | tags | question | answer items (" ; ") with alternatives (" / ") | type
## level: 1 = test 1, 2 = test 2, 4 = exam. The file starts with a "# columns:" line saying so.
## The answer column also holds each type's data (see the "# answer:" line), and the last
## column the types and parameters ("open", "choice [strict]", "open+choice", "table [gap]").
static func export_compact(subject_id: int, path := "user://questions_export.txt") -> String:
	var subject: Subject = ResourceLoader.load("user://subjects/" + str(subject_id).lpad(10, "0") + ".tres")
	if subject == null:
		push_error("Importer: subject %d not found" % subject_id)
		return ""
	var questions := subject.get_questions().filter(func(q): return q != null)
	questions.sort_custom(func(a, b): return a.id < b.id)
	var lines := PackedStringArray([
		"# subject %d: %s" % [subject_id, subject.title],
		"# columns: id | level (1 = test 1, 2 = test 2, 4 = exam) | parents | tags | question | answer items (\" ; \") with alternatives (\" / \") | type [params]",
		"# answer: choice wrong options as \"✗ text\"; match pairs as \"A = B\"; table rows as \"cell, cell\" with open cells in [ ]; schema links as \"parent > child\"; \"{_}\" in a question is a gap blank"])
	for q in questions:
		var items := PackedStringArray()
		if q.is_open or q.is_choice or q.get_types().is_empty():
			for item in q.answer:
				if Question.entry_has_content(item) or q.get_types().is_empty():
					items.push_back(" / ".join(PackedStringArray(item.get("texts", []))))
		if q.is_choice:
			for item in q.get_wrong_choices():
				items.push_back("✗ " + " / ".join(PackedStringArray(item.get("texts", []))))
		if q.is_connect:
			for pair in q.get_match_pairs():
				items.push_back(" / ".join(PackedStringArray(pair["a"])) + " = " + " / ".join(PackedStringArray(pair["b"])))
		if q.is_table and not q.columns.is_empty():
			for r in q.columns[0].size():
				var cells := PackedStringArray()
				for column in q.columns:
					var cell: Dictionary = column[r] if r < column.size() else {}
					var text := str(cell.get("text", ""))
					cells.push_back("[%s]" % text if cell.get("is_open", false) else text)
				items.push_back(", ".join(cells))
		if q.is_schema:
			for node in q.schema:
				var parent := int(node.get("parent", -1))
				if parent >= 0 and parent < q.schema.size():
					items.push_back(str(Array(q.schema[parent].get("texts", [""]))[0]) + " > " + " / ".join(PackedStringArray(node.get("texts", []))))
		if q.is_label:
			items.push_back("%d labels on an image" % q.labels.size())
		var type_names := PackedStringArray(q.get_types().map(func (t): return "match" if t == "connect" else t))
		var type_text := "+".join(type_names) if not type_names.is_empty() else "open"
		var params := PackedStringArray(q.get_parameters())
		if not params.is_empty():
			type_text += " [%s]" % ", ".join(params)
		var parent_ids := PackedStringArray(q.parents.map(func(p): return str(int(p))))
		lines.push_back("%d | %d | %s | %s | %s | %s | %s" % [
			q.id, q.level, ",".join(parent_ids), ",".join(PackedStringArray(q.tags)),
			" ".join(q.question), " ; ".join(items), type_text])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	var absolute := ProjectSettings.globalize_path(path)
	print("Importer: exported %d questions to %s" % [questions.size(), absolute])
	return absolute
