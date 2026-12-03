extends Control

## Someone else's subject, read-only: what each question asks, its answers and alternatives, its
## types, level and tags — but no editor. Opened from the Library instead of the question editor
## when the subject is a shared copy (see Subject.is_shared_copy). Its owner may allow "Make it
## mine", which turns it into an ordinary subject of this learner's (SecureStore.make_local).
## Built in code; the same script serves the PC and the phone.

const PAGE = 60

var subject_id: int
var title:= "" # set by the opener, like the editor
var subject: Subject
var list: VBoxContainer
var search: LineEdit
var questions: Array = []
var shown:= 0

func _ready() -> void:
	subject = Main.data.get_subject(subject_id)
	build()
	questions = subject.get_questions().filter(func (q): return q != null)
	questions.sort_custom(func (a, b): return a.id < b.id)
	fill()

func build() -> void:
	var bg = ColorRect.new()
	bg.color = Color("f2f2f7") if UI.IOS else Color(0.93, 0.95, 0.99)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var page = UI.page(Vector4(UI.GAP_L, UI.GAP_L * (2.4 if UI.IOS else 1.0), UI.GAP_L, UI.GAP_L))
	add_child(page)
	var root = UI.vbox(UI.GAP)
	page.add_child(root)

	# PC: one row (back, title, button). Phones: stacked, so nothing runs off the screen.
	var phone = Main.is_mobile() && !Main.is_desktop_next()
	var bar = UI.vbox(UI.GAP_S) if phone else UI.hbox()
	root.add_child(bar)
	var back = UI.button("Library" if UI.IOS else "← Library", close, UI.Kind.SECONDARY)
	if UI.IOS:
		back.theme_type_variation = &"BackPill"
		back.icon = load("res://graphics/mobile/chevron_left.svg")
	if phone: back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bar.add_child(back)
	var heading = UI.vbox(0)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_label = UI.label(subject.title, 26, UI.INK)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(name_label)
	var owner = subject.cloud_owner_name if !subject.cloud_owner_name.is_empty() else "another learner"
	var subtitle = UI.label("Read-only · %s's subject · %d questions" % [owner, subject.size()], 14, UI.MUTED)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(subtitle)
	bar.add_child(heading)
	bar.add_child(UI.button("Read" if LearningMaterial.has_material(subject_id) else "Material", open_material, UI.Kind.SECONDARY))
	if subject.is_maintained_here():
		bar.add_child(UI.button("Edit", open_editor, UI.Kind.PRIMARY))
	if subject.cloud_allow_local:
		bar.add_child(UI.button("Make it mine", confirm_make_local, UI.Kind.SECONDARY if subject.is_maintained_here() else UI.Kind.PRIMARY))

	if !subject.description.is_empty():
		var about = UI.label(subject.description, 15, UI.MUTED)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		root.add_child(about)
	search = UI.line_edit("Search questions, answers or tags…")
	search.text_changed.connect(func (_t): fill())
	root.add_child(search)

	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	list = UI.vbox(UI.GAP_S)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

func matches(q: Question, needle: String) -> bool:
	if needle.is_empty(): return true
	var hay = " ".join(Array(q.question)) + " " + " ".join(q.tags.map(str))
	for list_ in [q.answer, q.choices]:
		for e in list_:
			if e is Dictionary: hay += " " + " ".join(Array(e.get("texts", [])).map(str))
	return hay.to_lower().contains(needle)

func fill(more:= false) -> void:
	if !more:
		for c in list.get_children(): c.queue_free()
		shown = 0
	var needle = search.text.strip_edges().to_lower()
	var picked = questions.filter(func (q): return matches(q, needle))
	if picked.is_empty():
		list.add_child(UI.label("No questions match.", 15, UI.MUTED))
		return
	for q in picked.slice(shown, shown + PAGE): list.add_child(card(q))
	shown = mini(shown + PAGE, picked.size())
	if shown < picked.size():
		list.add_child(UI.button("Show more (%d left)" % (picked.size() - shown), func ():
			list.get_child(-1).queue_free()
			fill(true), UI.Kind.LINK))

func chip(text: String, color: Color) -> Label:
	var l = UI.label(text, 12, color)
	var st = StyleBoxFlat.new()
	st.bg_color = Color(color, 0.12)
	st.set_corner_radius_all(40)
	st.content_margin_left = 8 * UI.TYPE_SCALE
	st.content_margin_right = 8 * UI.TYPE_SCALE
	st.content_margin_top = 1 * UI.TYPE_SCALE
	st.content_margin_bottom = 1 * UI.TYPE_SCALE
	l.add_theme_stylebox_override("normal", st)
	return l

func entries_text(entries: Array) -> Array:
	var out = []
	for e in entries:
		if !(e is Dictionary): continue
		var texts = Array(e.get("texts", [])).map(str).filter(func (t): return !t.strip_edges().is_empty())
		if !texts.is_empty(): out.push_back(" / ".join(texts))
		elif int(e.get("mediaset_id", 0)) > 0: out.push_back("(a picture)")
	return out

func card(q: Question) -> Control:
	var panel = UI.card()
	var box = UI.vbox(UI.GAP_S)
	panel.add_child(box)

	var top = HFlowContainer.new()
	top.add_theme_constant_override("h_separation", UI.GAP_S)
	top.add_child(UI.label("#%d" % q.id, 13, UI.MUTED))
	for t in q.get_types(): top.add_child(chip(t, UI.PRIMARY))
	top.add_child(chip("Lv %d" % q.experience_level, UI.SUCCESS))
	if q.level > 1: top.add_child(chip("difficulty %d" % q.level, UI.SECONDARY))
	for p in q.get_parameters(): top.add_child(chip(p, UI.SECONDARY))
	if q.has_media(): top.add_child(chip("media", UI.SECONDARY))
	box.add_child(top)

	var texts = Array(q.question).filter(func (t): return !str(t).strip_edges().is_empty())
	var main = UI.label(q.display_text(0) if !texts.is_empty() else "(no text)", 17, UI.INK)
	main.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(main)
	if texts.size() > 1:
		var alts = UI.label("Also asked as: " + " · ".join(range(1, texts.size()).map(func (i): return q.display_text(i))), 14, UI.MUTED)
		alts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(alts)

	var answers = entries_text(q.get_true_answers())
	if !answers.is_empty():
		var a = UI.label(("Answer: " if answers.size() == 1 else "Answers: ") + "  ·  ".join(answers), 15, UI.SUCCESS)
		a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(a)
	var wrong = entries_text(q.get_wrong_choices())
	if !wrong.is_empty():
		var w = UI.label("Wrong choices: " + "  ·  ".join(wrong), 14, UI.MUTED)
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(w)
	var extra = []
	if q.is_connect: extra.push_back("%d pairs to connect" % q.get_match_pairs().size())
	if q.is_table: extra.push_back("a table of %d columns" % q.columns.size())
	if q.is_label: extra.push_back("%d labels on a picture" % q.labels.size())
	if q.is_schema: extra.push_back("a mind map of %d ideas" % q.schema.size())
	if !extra.is_empty(): box.add_child(UI.label("Also: " + ", ".join(extra) + " (shown in quizzes)", 14, UI.MUTED))
	if !q.tags.is_empty():
		var tags = HFlowContainer.new()
		tags.add_theme_constant_override("h_separation", 6)
		for t in q.tags: tags.add_child(chip(str(t), UI.MUTED))
		box.add_child(tags)
	return panel

func confirm_make_local() -> void:
	var modal = Modal.open(self, "Make it yours?")
	var text = UI.label("“%s” becomes one of your subjects: you can edit it, and it stops updating from %s. Your progress stays." % [
		subject.title, subject.cloud_owner_name if !subject.cloud_owner_name.is_empty() else "its owner"], 16, UI.INK)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal.body.add_child(text)
	var status = UI.label("", 14, UI.DANGER)
	modal.body.add_child(status)
	modal.footer.add_child(UI.button("Make it mine", func ():
		status.text = "One moment…"
		var res = await SecureStore.make_local(subject)
		if !res.ok:
			status.text = "Couldn't: %s." % res.error
			return
		modal.close()
		Main.toast("“%s” is yours now" % subject.title)
		close()))
	modal.footer.add_child(UI.button("Cancel", modal.close, UI.Kind.SECONDARY))

## Maintainers edit in the ordinary editor; their saves go to the owner (Question.send_to_owner).
func open_editor() -> void:
	var path = "res://scenes/data/data_question.tscn"
	if Main.is_desktop_next(): path = "res://scenes/desktop_next/parts/question_editor_next.tscn"
	elif Main.is_mobile(): path = "res://scenes/mobile/library/question_editor_mobile.tscn"
	var editor = load(path).instantiate()
	editor.subject_id = subject_id
	editor.title = subject.title
	get_parent().add_child(editor)
	queue_free()

## The subject's decks to read (downloaded with the subject; "Update" there gets the latest).
func open_material() -> void:
	var viewer = load("res://scenes/data/material_viewer.gd").new()
	viewer.subject_id = subject_id
	get_parent().add_child(viewer)

## Back (its button, or the system Back).
func go_back() -> void:
	close()

func close() -> void:
	queue_free()
