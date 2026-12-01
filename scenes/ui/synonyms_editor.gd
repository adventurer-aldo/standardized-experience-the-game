class_name SynonymsEditor
extends VBoxContainer

## Edits synonym groups as cards of word chips: search, "+ Group", type a word and press Enter
## (or write several separated by commas) to add it, × on a chip removes it, 🗑 removes the group.
## A word that's in more than one group is shown red, and listed above. Only a page of groups is
## built at a time, so thousands of them stay quick.
##   SynonymsEditor.make(groups, func (groups): ...)
## `on_change` gets the groups (those with two or more words) after every edit.

const PAGE = 30
const CHIP_BG = Color("e8eefb")
const CHIP_CLASH = Color("fde2e2")

var groups: Array = []
var on_change: Callable
var search: LineEdit
var count_label: Label
var clash_label: Label
var list: VBoxContainer
var more_button: Button
var shown:= PAGE
## word (lowercase) -> how many groups it's in.
var word_counts:= {}

static func make(from_groups: Array, changed: Callable) -> SynonymsEditor:
	var editor = SynonymsEditor.new()
	# Plain arrays inside, so words can be changed in place.
	editor.groups = from_groups.map(func (g): return Array(g))
	editor.on_change = changed
	return editor

func _ready() -> void:
	add_theme_constant_override("separation", UI.GAP_S)
	var bar = UI.hbox(UI.GAP_S)
	search = UI.line_edit("Search words…")
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.clear_button_enabled = true
	search.text_changed.connect(func (_t):
		shown = PAGE
		rebuild())
	bar.add_child(search)
	bar.add_child(UI.button("+ Group", add_group))
	add_child(bar)
	count_label = UI.label("", 13, UI.MUTED)
	add_child(count_label)
	clash_label = UI.label("", 13, UI.DANGER)
	clash_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(clash_label)
	list = UI.vbox(UI.GAP_S)
	add_child(list)
	more_button = UI.button("Show more", func ():
		shown += PAGE
		rebuild(), UI.Kind.LINK)
	add_child(more_button)
	recount()
	rebuild()

func recount() -> void:
	word_counts = {}
	for g in groups:
		for word in g:
			var key = word.to_lower()
			word_counts[key] = word_counts.get(key, 0) + 1
	var clashes = word_counts.keys().filter(func (k): return word_counts[k] > 1)
	clashes.sort()
	clash_label.visible = !clashes.is_empty()
	clash_label.text = "In more than one group (allowed, but check it's meant): " \
		+ ", ".join(clashes.slice(0, 12).map(func (k): return "\"" + k + "\"")) + ("…" if clashes.size() > 12 else "")

func changed() -> void:
	recount()
	on_change.call(groups.filter(func (g): return g.size() >= 2).map(func (g): return PackedStringArray(g)))

func matching() -> Array:
	var query = search.text.strip_edges().to_lower()
	if query.is_empty(): return range(groups.size())
	return range(groups.size()).filter(func (i):
		return groups[i].any(func (word): return word.to_lower().contains(query)))

func rebuild() -> void:
	for child in list.get_children(): child.queue_free()
	var found = matching()
	for i in found.slice(0, shown): list.add_child(group_card(i))
	more_button.visible = found.size() > shown
	count_label.text = "%d group%s" % [groups.size(), "" if groups.size() == 1 else "s"] \
		+ ("" if search.text.strip_edges().is_empty() else ", %d matching" % found.size())

func add_group() -> void:
	groups.push_front([])
	search.text = ""
	shown = PAGE
	rebuild()
	changed()
	var card = list.get_child(0) if list.get_child_count() > 0 else null
	if card != null: card.get_meta("input").call_deferred("grab_focus")

func group_card(i: int) -> PanelContainer:
	var card = UI.card(Color.WHITE)
	var row = UI.hbox(UI.GAP_S)
	card.add_child(row)
	var chips = HFlowContainer.new()
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips.add_theme_constant_override("h_separation", 4)
	chips.add_theme_constant_override("v_separation", 4)
	row.add_child(chips)
	for word in groups[i]: chips.add_child(chip(i, word))
	var input = UI.line_edit("add word")
	input.custom_minimum_size = Vector2(120, 30)
	input.text_submitted.connect(func (text: String):
		add_words(i, text)
		refresh_card(card, i)
		card.get_meta("input").grab_focus())
	chips.add_child(input)
	card.set_meta("input", input)
	var delete = UI.button("🗑", func ():
		groups.remove_at(i)
		rebuild()
		changed(), UI.Kind.LINK)
	delete.tooltip_text = "Remove this group"
	delete.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(delete)
	return card

func add_words(i: int, text: String) -> void:
	for word in text.split(","):
		word = word.strip_edges()
		if !word.is_empty() && !groups[i].any(func (w): return w.to_lower() == word.to_lower()):
			groups[i].append(word)
	changed()

## Rebuilds one card in place (keeps the page and scroll where they are).
func refresh_card(card: PanelContainer, i: int) -> void:
	var fresh = group_card(i)
	list.add_child(fresh)
	list.move_child(fresh, card.get_index())
	card.queue_free()
	fresh.get_meta("input").call_deferred("grab_focus")

func chip(i: int, word: String) -> PanelContainer:
	var clash = word_counts.get(word.to_lower(), 0) > 1
	var box = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = CHIP_CLASH if clash else CHIP_BG
	style.border_color = UI.DANGER if clash else Color(UI.PRIMARY, 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10
	style.content_margin_right = 4
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	box.add_theme_stylebox_override("panel", style)
	var row = UI.hbox(2)
	box.add_child(row)
	row.add_child(UI.label(word, 15, UI.DANGER if clash else UI.INK))
	var remove = Button.new()
	remove.text = "×"
	remove.flat = true
	remove.focus_mode = Control.FOCUS_NONE
	remove.tooltip_text = "Remove \"%s\"" % word
	remove.add_theme_color_override("font_color", UI.MUTED)
	remove.pressed.connect(func ():
		var index = groups[i].find(word)
		if index >= 0: groups[i].remove_at(index)
		changed()
		var card = box.get_parent().get_parent().get_parent()
		refresh_card(card, i))
	row.add_child(remove)
	return box
