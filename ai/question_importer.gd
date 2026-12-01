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
## EDIT MODE (opt-in). Only when the content script overrides allows_edit() to
## return true. An entry with an "id" edits that existing question instead of
## creating one. Only the fields present are changed ("q", "a", "p", "tags", "level";
## "p" and "tags" replace the whole list). "key" is optional on edit entries; if
## given, later new questions can use it as a String parent.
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
				if data.has("q"):
					target.question = PackedStringArray([data["q"]])
					print("   -> ", data["q"])
				if data.has("a"):
					var new_answer := []
					for alternatives in data["a"]:
						new_answer.push_back({"media": [], "texts": alternatives.duplicate(), "veracity": true})
					target.answer = new_answer
				if data.has("p"):
					var new_parents := []
					for parent in data["p"]:
						new_parents.push_back(key_to_id[parent] if parent is String else int(parent))
					target.parents = new_parents
				if data.has("tags"):
					target.tags = data["tags"].duplicate()
				if data.has("level"):
					target.level = int(data["level"])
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

			var q := Question.new()
			q.subject_id = subject_id
			q.created_at = now
			q.last_time_edited = now
			q.tags = base_tags.duplicate() + section.get("tags", []).duplicate()
			q.level = int(data.get("level", section.get("level", base_level)))
			q.question = PackedStringArray([data["q"]])

			var answer := []
			for alternatives in data["a"]:
				answer.push_back({"media": [], "texts": alternatives.duplicate(), "veracity": true})
			q.answer = answer
			q.choices = [{"media": [], "texts": [""], "veracity": false}]
			q.columns = [[{"is_open": false, "text": ""}]]
			q.match_a = {"0": [""]}
			q.match_b = {"0": [""]}
			q.is_open = true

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


# ---- Validation --------------------------------------------------------------
const LEADING_ARTICLES := ["É ", "Uma ", "Um ", "A ", "O ", "Os ", "As "]

const ISOLATION_PATTERN := "(?i)\\b(este|esta|estes|estas|isto|isso|esse|essa|esses|essas|nest[ea]s?|dest[ea]s?|dess[ea]s?|ness[ea]s?|aquel[ea]s?|acima|abaixo|anterior|anteriormente|supracitad[oa]s?|referid[oa]s?|segundo o slide|neste capítulo|outros?|outras?|também|de novo)\\b"
const EDIT_FIELDS := ["id", "key", "q", "a", "p", "tags", "level", "delete"]
const VALID_LEVELS := [1, 2, 4]  # 1 = test 1, 2 = test 2, 4 = exam

static func _isolation_check(key: String, text: String) -> void:
	var m := RegEx.create_from_string(ISOLATION_PATTERN).search(text)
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
				if not (data.has("q") or data.has("a") or data.has("p") or data.has("tags") or data.has("level")):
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
				for alternatives in data.get("a", []):
					for i in alternatives.size():
						_style_check(label, alternatives[i], i == 0)
				continue

			var key: String = data.get("key", "")
			if key == "" or not data.has("q") or not data.has("a"):
				push_error("Importer: entry missing key/q/a: %s" % str(data))
				ok = false
				continue
			if seen.has(key):
				push_error("Importer: duplicate key %s" % key)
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

			if data["a"].is_empty():
				push_error("Importer: %s has no answers" % key)
				ok = false
			for alternatives in data["a"]:
				if alternatives.is_empty():
					push_error("Importer: %s has an empty answer item" % key)
					ok = false
				for i in alternatives.size():
					_style_check(key, alternatives[i], i == 0)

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
##   id | level | parents | tags | question | answer items (" ; ") with alternatives (" / ")
## level: 1 = test 1, 2 = test 2, 4 = exam. The file starts with a "# columns:" line saying so.
static func export_compact(subject_id: int, path := "user://questions_export.txt") -> String:
	var subject: Subject = ResourceLoader.load("user://subjects/" + str(subject_id).lpad(10, "0") + ".tres")
	if subject == null:
		push_error("Importer: subject %d not found" % subject_id)
		return ""
	var questions := subject.get_questions().filter(func(q): return q != null)
	questions.sort_custom(func(a, b): return a.id < b.id)
	var lines := PackedStringArray([
		"# subject %d: %s" % [subject_id, subject.title],
		"# columns: id | level (1 = test 1, 2 = test 2, 4 = exam) | parents | tags | question | answer items (\" ; \") with alternatives (\" / \")"])
	for q in questions:
		var items := PackedStringArray()
		for item in q.answer:
			items.push_back(" / ".join(PackedStringArray(item.get("texts", []))))
		var parent_ids := PackedStringArray(q.parents.map(func(p): return str(int(p))))
		lines.push_back("%d | %d | %s | %s | %s | %s" % [
			q.id, q.level, ",".join(parent_ids), ",".join(PackedStringArray(q.tags)),
			" ".join(q.question), " ; ".join(items)])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	var absolute := ProjectSettings.globalize_path(path)
	print("Importer: exported %d questions to %s" % [questions.size(), absolute])
	return absolute
