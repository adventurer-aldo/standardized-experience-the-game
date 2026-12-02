extends Button

## "Icon & Color" on the New Subject page: opens the picker (SubjectLook) and keeps the choice
## for when the subject is created. Shows the chosen icon on itself.

var look:= {"icon_path": "", "icon_mediaset_id": 0, "color": Color(0, 0, 0, 0)}

func _ready() -> void:
	pressed.connect(open)

func open() -> void:
	var modal = Modal.open(self, "Icon & Color", Vector2(0.8, 0.85))
	SubjectLook.build(modal.body, look)
	modal.footer.add_child(UI.button("Done", modal.close))
	modal.closed.connect(refresh)

func refresh() -> void:
	var path: String = look.get("icon_path", "")
	if !path.is_empty(): icon = load(path)
	if look.get("color", Color(0, 0, 0, 0)).a > 0.0:
		add_theme_color_override("icon_normal_color", look["color"])
		add_theme_color_override("font_color", look["color"])
