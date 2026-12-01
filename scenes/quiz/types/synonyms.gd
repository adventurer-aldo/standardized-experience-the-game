class_name Synonyms
extends RefCounted

## Words that count as the same when correcting: global groups (Data.synonym_groups) plus the
## subject's own (Subject.synonym_groups). Two words match if they share any group, so
## ["da", "de", "do"] and ["do", "de"] can both exist (overlaps are only warned about).
## An attempt matches an alternative through synonyms when it has the same words in the same
## order, each word equal or a synonym: with ["da", "de"], "casa da Ana" = "casa de Ana".
## Only tried after the exact alternatives fail, and never for blank attempts.
##   Synonyms.for_subject(question.subject_id).phrase_match(attempt, alt, strict)
## Lookups are a dictionary hit per word, so thousands of groups cost nothing per answer;
## the index is built once per subject and kept until settings change (`invalidate`).

static var _cache:= {}

## word (lowercase) -> PackedInt32Array of the groups it's in.
var index:= {}

static func for_subject(subject_id: int) -> Synonyms:
	if _cache.has(subject_id): return _cache[subject_id]
	var synonyms = Synonyms.new()
	var groups: Array = []
	if Main != null && Main.data != null: groups.append_array(Main.data.synonym_groups)
	if Main != null && Main.data != null && subject_id > 0:
		var subject = Main.data.get_subject(subject_id)
		if subject != null: groups.append_array(subject.synonym_groups)
	synonyms.add_groups(groups)
	_cache[subject_id] = synonyms
	return synonyms

## Forget built indexes (after editing groups).
static func invalidate() -> void:
	_cache.clear()

func add_groups(groups: Array) -> void:
	for g in groups.size():
		for word in groups[g]:
			var key = str(word).strip_edges().to_lower()
			if key.is_empty(): continue
			var ids: PackedInt32Array = index.get(key, PackedInt32Array())
			if !ids.has(g): ids.append(g)
			index[key] = ids

func is_empty() -> bool:
	return index.is_empty()

func same_word(a: String, b: String, strict: bool) -> bool:
	if (a == b) if strict else (a.to_lower() == b.to_lower()): return true
	var groups_a: PackedInt32Array = index.get(a.to_lower(), PackedInt32Array())
	if groups_a.is_empty(): return false
	var groups_b: PackedInt32Array = index.get(b.to_lower(), PackedInt32Array())
	for g in groups_b:
		if groups_a.has(g): return true
	return false

## Whether `attempt` says `alt` with some words swapped for synonyms.
func phrase_match(attempt: String, alt: String, strict:= false) -> bool:
	if index.is_empty(): return false
	var a = split_words(attempt)
	var b = split_words(alt)
	if a.is_empty() || a.size() != b.size(): return false
	for i in a.size():
		if !same_word(a[i], b[i], strict): return false
	return true

## Words, with punctuation kept as its own token so "de," is "de" + ",".
static func split_words(text: String) -> PackedStringArray:
	var out:= PackedStringArray()
	for span in word_spans(text): out.append(text.substr(span.x, span.y - span.x))
	return out

## Where each word of `split_words` sits in `text`: Vector2i(start, end), end exclusive.
static func word_spans(text: String) -> Array:
	var out: Array = []
	var start = -1
	for i in text.length():
		var c = text[i]
		var space = c == " " || c == "\t" || c == "\n" || c == "\r"
		var punct = c in ".,;:!?()[]\"«»“”"
		if (space || punct) && start != -1:
			out.append(Vector2i(start, i))
			start = -1
		if punct: out.append(Vector2i(i, i + 1))
		elif !space && start == -1: start = i
	if start != -1: out.append(Vector2i(start, text.length()))
	return out

# ==============================================================================
# EDITING — groups as text: one group per line, words separated by commas.
# ==============================================================================
static func parse(text: String) -> Array:
	var groups: Array = []
	for line in text.split("\n"):
		var words = PackedStringArray()
		for word in line.split(","):
			word = word.strip_edges()
			if !word.is_empty() && !words.has(word): words.append(word)
		if words.size() >= 2: groups.append(words)
	return groups

static func format(groups: Array) -> String:
	return "\n".join(groups.map(func (g): return ", ".join(PackedStringArray(g))))

## Words found in more than one group: word -> [group numbers, 1-based].
static func overlaps(groups: Array) -> Dictionary:
	var seen = {}
	for g in groups.size():
		for word in groups[g]:
			var key = str(word).to_lower()
			if !seen.has(key): seen[key] = []
			if !seen[key].has(g + 1): seen[key].append(g + 1)
	var out = {}
	for key in seen:
		if seen[key].size() > 1: out[key] = seen[key]
	return out

## The groups editor (word chips, search, + Group). `on_change(groups)` gets every edit.
static func editor(groups: Array, on_change: Callable) -> Control:
	return SynonymsEditor.make(groups, on_change)
