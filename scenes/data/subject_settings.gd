class_name SubjectSettings
extends RefCounted

## A subject's own settings: whether it allows negative grading (levels 1 and 2 of the User's
## gauge) and exemption from journey exams, its icon and color, and its own synonyms, used on top of the global ones.
##   SubjectSettings.open(self, subject)

static func open(parent: Node, subject: Subject) -> Modal:
	var modal = Modal.open(parent, subject.title + " — Settings", Vector2(0.8, 0.9))
	var body = modal.body
	var allow = CheckBox.new()
	allow.text = "Allow negative grading"
	allow.button_pressed = subject.allows_negative_grade
	allow.add_theme_color_override("font_color", UI.INK)
	allow.add_theme_color_override("font_pressed_color", UI.INK)
	allow.add_theme_color_override("font_hover_color", UI.INK)
	allow.add_theme_color_override("font_hover_pressed_color", UI.INK)
	body.add_child(allow)
	var note = UI.label("At negative grading levels 1 and 2 (User screen) only subjects allowing it are affected; levels 3 and 4 affect every subject.", 13, UI.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(note)
	var exempt = CheckBox.new()
	exempt.text = "Allow exemption from exams"
	exempt.button_pressed = subject.allows_exemption
	for color_name in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		exempt.add_theme_color_override(color_name, UI.INK)
	body.add_child(exempt)
	var exempt_note = UI.label("Journeys: an average of %s or more skips the exam. Off, everyone admitted (average %s or more) sits it." % [
		str(Chair.EXEMPT_GRADE).replace(".", ","), str(Chair.ADMISSION_GRADE).replace(".", ",")], 13, UI.MUTED)
	exempt_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(exempt_note)
	var look = SubjectLook.of(subject)
	SubjectLook.build(body, look)
	body.add_child(UI.label("Synonyms (this subject only)", 18))
	var groups: Array = [subject.synonym_groups.duplicate()]
	body.add_child(Synonyms.editor(subject.synonym_groups, func (parsed: Array): groups[0] = parsed))
	modal.footer.add_child(UI.button("Cancel", modal.close, UI.Kind.SECONDARY))
	modal.footer.add_child(UI.button("Save", func ():
		subject.allows_negative_grade = allow.button_pressed
		subject.allows_exemption = exempt.button_pressed
		subject.synonym_groups = groups[0]
		SubjectLook.apply(look, subject)
		subject.save(false)
		Synonyms.invalidate()
		modal.close()))
	return modal
