class_name AnswerCheck
extends RefCounted

## Text comparison shared by every question type, so Strict and similarity behave the same everywhere.

const HAND_FONT = preload("res://fonts/Allison-Regular.ttf")
const PRINT_FONT = preload("res://fonts/times.ttf")
const INK = Color(0, 0, 0.1647, 1)
const RIGHT = Color(0.05, 0.5, 0.15)
const WRONG = Color(0.85, 0.05, 0.05)

# Comparison form of a text. Only used to compare; never shown to the player.
static func comparable(text: String, strict: bool) -> String:
	text = text.strip_edges()
	return text if strict else text.to_lower()

## Synonyms of the question being corrected (set before solving it); null for none.
static var synonyms: Synonyms

static func is_match(attempt: String, alts: Array, strict: bool) -> bool:
	var target = comparable(attempt, strict)
	if target.is_empty(): return false
	if alts.any(func (alt): return comparable(str(alt), strict) == target): return true
	# Only when no alternative matched as written.
	return synonyms != null && !synonyms.is_empty() \
		&& alts.any(func (alt): return synonyms.phrase_match(attempt, str(alt), strict))

## Where a wrong attempt goes off track: the index in `attempt` of its first word that no
## alternative has at that spot (as written or as a synonym), checked word by word and
## stopping at the first miss. attempt.length() when every written word fits (only some are
## missing); 0 with no alternatives.
static func wrong_from(attempt: String, alts: Array, strict: bool) -> int:
	var spans = Synonyms.word_spans(attempt)
	var best = 0
	for alt in alts:
		var words = Synonyms.split_words(str(alt))
		var k = 0
		while k < spans.size() && k < words.size() \
				&& same_word(attempt.substr(spans[k].x, spans[k].y - spans[k].x), words[k], strict):
			k += 1
		best = maxi(best, k)
	return spans[best].x if best < spans.size() else attempt.length()

static func same_word(a: String, b: String, strict: bool) -> bool:
	if synonyms != null: return synonyms.same_word(a, b, strict)
	return a == b if strict else a.to_lower() == b.to_lower()

static func similarity(attempt: String, alt: String) -> float:
	return alt.to_lower().similarity(attempt.to_lower())

# The alternative (in its original case) that looks most like what was written.
static func closest_alt(attempt: String, alts: Array) -> String:
	var filled = alts.filter(func (alt): return !str(alt).strip_edges().is_empty())
	if filled.is_empty(): return ""
	var best: String = str(filled[0])
	if attempt.is_empty(): return best
	for alt in filled:
		if similarity(attempt, str(alt)) > similarity(attempt, best): best = str(alt)
	return best

## Pairs attempts with answers. `matches.call(i, j)` says whether attempt i fits answer j.
## Returns answer_owner: answer_owner[j] is the attempt index given answer j, or -1.
## Bipartite matching, so an attempt fitting two answers never steals one another attempt needed.
static func assign(attempt_count: int, answer_count: int, matches: Callable) -> Array:
	var answer_owner: Array = []
	answer_owner.resize(answer_count)
	answer_owner.fill(-1)
	for i in range(attempt_count):
		_assign_one(i, answer_count, matches, answer_owner, {})
	return answer_owner

static func _assign_one(i: int, answer_count: int, matches: Callable, answer_owner: Array, visited: Dictionary) -> bool:
	for j in range(answer_count):
		if visited.has(j) || !matches.call(i, j): continue
		visited[j] = true
		if answer_owner[j] == -1 || _assign_one(answer_owner[j], answer_count, matches, answer_owner, visited):
			answer_owner[j] = i
			return true
	return false

## After `assign`, pairs leftover attempts with leftover answers by best resemblance.
## Returns {attempt_index: answer_index} for those leftovers (only as many as there are answers).
static func pair_leftovers(leftover_attempts: Array, leftover_answers: Array, score: Callable) -> Dictionary:
	var res = {}
	var answers_left = leftover_answers.duplicate()
	for i in leftover_attempts:
		if answers_left.is_empty(): break
		var scores = answers_left.map(func (j): return score.call(i, j))
		res[i] = answers_left.pop_at(scores.find(scores.max()))
	return res

## How much a written answer is worth, in "answers": its texts' length (each the shortest of
## its accepted ways), one answer per CHARS_PER_ANSWER letters, never less than one.
const CHARS_PER_ANSWER = 12.0
static func text_weight(texts: Array) -> float:
	var total = 0
	for text in texts: total += str(text).strip_edges().length()
	return maxf(1.0, total / CHARS_PER_ANSWER)

## The shortest of an answer's accepted texts (empty ones aside).
static func shortest(alts: Array) -> String:
	var best = ""
	for alt in alts:
		var text = str(alt).strip_edges()
		if !text.is_empty() && (best.is_empty() || text.length() < best.length()): best = text
	return best

static func make_label(text: String, hand:= false, size:= 18, color:= Color.BLACK) -> Label:
	var label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", HAND_FONT if hand else PRINT_FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

static func make_button(text: String, tooltip:= "") -> Button:
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = tooltip
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button

static func box(bg: Color, border: Color, border_width:= 2, radius:= 8) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(6)
	return style

## "wrong → right" correction text in the same look as Open answers.
static func correction_bbcode(written: String, right: String) -> String:
	var res = ""
	if !written.is_empty():
		res += "[s][color=#d90d0d]" + escape(written) + "[/color][/s] " if !right.is_empty() else "[color=#d90d0d]" + escape(written) + "[/color]"
	if !right.is_empty():
		res += "[color=#d90d0d]" + escape(right) + "[/color]"
	return res

static func escape(text: String) -> String:
	return text.replace("[", "[lb]")

static func make_rich(bbcode: String, size:= 30) -> RichTextLabel:
	var rich = RichTextLabel.new()
	rich.bbcode_enabled = true
	rich.fit_content = true
	rich.scroll_active = false
	rich.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rich.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rich.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rich.add_theme_font_override("normal_font", HAND_FONT)
	rich.add_theme_font_size_override("normal_font_size", size)
	rich.add_theme_color_override("default_color", INK)
	rich.text = bbcode
	return rich

static func make_line_edit(placeholder:= "") -> LineEdit:
	var edit = LineEdit.new()
	edit.placeholder_text = placeholder
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_font_override("font", HAND_FONT)
	edit.add_theme_font_size_override("font_size", 30)
	edit.add_theme_color_override("font_color", INK)
	edit.add_theme_color_override("font_uneditable_color", INK)
	edit.add_theme_color_override("font_placeholder_color", Color(0.3, 0.3, 0.4, 0.6))
	edit.add_theme_color_override("caret_color", Color(0.174, 0.2947, 0.6))
	var line = StyleBoxFlat.new()
	line.bg_color = Color(0, 0, 0, 0)
	line.border_color = Color(0.2, 0.2, 0.3, 0.6)
	line.border_width_bottom = 2
	line.content_margin_left = 4
	edit.add_theme_stylebox_override("normal", line)
	edit.add_theme_stylebox_override("focus", line)
	edit.add_theme_stylebox_override("read_only", line)
	edit.context_menu_enabled = false
	return edit
