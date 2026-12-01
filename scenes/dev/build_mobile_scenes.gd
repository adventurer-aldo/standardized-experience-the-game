extends SceneTree

## Dev tool: rebuilds the phone (portrait) scenes from the PC ones, so both always share the
## same script and node paths. Run:
##   godot --headless --path . -s res://scenes/dev/build_mobile_scenes.gd
## It copies each PC .tscn as text and only rewrites the layout of the nodes listed in LAYOUTS,
## so put portrait-only layout changes here, not by hand in scenes/mobile/*_mobile.tscn.
##
## On phones the canvas is 720 px wide (see Main.MOBILE_SIZE) and as tall as the screen allows.
## Full-rect layouts carry over as they are.
##
## Keys are node paths from the root ("Interface/Search"). A layout entry is either
## Rect2(x, y, width, height) from the parent's top-left, or a Dictionary of raw properties:
## anchor_*/offset_* (e.g. for things stuck to the bottom or right) and any other property
## (a String value is written as is, e.g. "scale": "Vector2(1, 1)", "columns": 1).

const SCENES = {
	"res://scenes/main.tscn": "res://scenes/mobile/main_mobile.tscn",
	"res://scenes/freestyle.tscn": "res://scenes/mobile/freestyle_mobile.tscn",
	"res://scenes/quiz/quiz.tscn": "res://scenes/mobile/quiz_mobile.tscn",
	"res://scenes/data/data_subject.tscn": "res://scenes/mobile/subjects_mobile.tscn",
	"res://scenes/journey/journey.tscn": "res://scenes/mobile/journey_mobile.tscn",
}

const FULL_WIDTH = {"anchor_left": 0.0, "anchor_right": 1.0}

const LAYOUTS = {
	"res://scenes/main.tscn": {
		"QuoteBG": Rect2(16, 64, 688, 96),
		"LogoO": Rect2(291, 172, 381.5, 381.5),
		"Base2": Rect2(160, 330, 400, 302),
		"BackPanel": {"anchor_left": 0.0, "anchor_top": 0.0, "anchor_right": 0.0, "anchor_bottom": 0.0,
			"offset_left": 30.0, "offset_top": 640.0, "offset_right": 665.0, "offset_bottom": 961.0, "scale": "Vector2(1, 1)"},
		"Outline": {"anchor_left": 0.0, "anchor_top": 0.0, "anchor_right": 0.0, "anchor_bottom": 0.0,
			"offset_left": 42.0, "offset_top": 650.0, "offset_right": 677.0, "offset_bottom": 971.0, "scale": "Vector2(1, 1)"},
		"PopQuizSlot": {"anchor_left": 0.0, "anchor_right": 1.0, "anchor_top": 0.0, "anchor_bottom": 1.0,
			"offset_left": 16.0, "offset_top": 1016.0, "offset_right": -16.0, "offset_bottom": -16.0},
	},
	"res://scenes/freestyle.tscn": {
		"BackButon": Rect2(16, 70, 43, 43),
		"Banner": {"anchor_left": 0.0, "anchor_right": 1.0, "anchor_top": 0.0, "anchor_bottom": 0.0,
			"offset_left": 70.0, "offset_top": 70.0, "offset_right": -16.0, "offset_bottom": 113.0},
		"Search": {"anchor_left": 0.0, "anchor_right": 1.0, "anchor_top": 0.0, "anchor_bottom": 0.0,
			"offset_left": 16.0, "offset_top": 124.0, "offset_right": -16.0, "offset_bottom": 167.0},
		"Scroll": {"anchor_left": 0.0, "anchor_right": 1.0, "anchor_top": 0.0, "anchor_bottom": 1.0,
			"offset_left": 16.0, "offset_top": 180.0, "offset_right": -16.0, "offset_bottom": -150.0},
		"ColorRect": {"anchor_left": 0.0, "anchor_right": 1.0, "anchor_top": 1.0, "anchor_bottom": 1.0,
			"offset_left": 0.0, "offset_top": -140.0, "offset_right": 0.0, "offset_bottom": 0.0},
		"Levels": {"anchor_left": 0.0, "anchor_right": 1.0, "anchor_top": 1.0, "anchor_bottom": 1.0,
			"offset_left": 16.0, "offset_top": -52.0, "offset_right": -16.0, "offset_bottom": -16.0},
	},
	"res://scenes/data/data_subject.tscn": {
		"SubjectsBanner": Rect2(70, 70, 634, 43),
		"CreateSubject": Rect2(16, 124, 260, 43),
		"Interface": {"anchor_left": 0.0, "anchor_right": 1.0, "anchor_top": 0.0, "anchor_bottom": 1.0,
			"offset_left": 0.0, "offset_top": 160.0, "offset_right": 0.0, "offset_bottom": 0.0},
		"Interface/Search": {"anchor_left": 0.0, "anchor_right": 1.0, "anchor_top": 0.0, "anchor_bottom": 0.0,
			"offset_left": 16.0, "offset_top": 18.0, "offset_right": -16.0, "offset_bottom": 61.0},
		"Interface/GradientMask": {"anchor_left": 0.0, "anchor_right": 1.0, "anchor_top": 0.0, "anchor_bottom": 1.0,
			"offset_left": 16.0, "offset_top": 72.0, "offset_right": -16.0, "offset_bottom": -16.0,
			"expand_mode": 1, "stretch_mode": 0},
		"Interface/GradientMask/SubjectsScroll/SubjectsContainer": {"columns": 1},
	},
	"res://scenes/journey/journey.tscn": {
		"Label": Rect2(70, 64, 300, 52),
	},
}

const LAYOUT_KEYS = ["layout_mode", "anchors_preset", "anchor_left", "anchor_top", "anchor_right",
	"anchor_bottom", "offset_left", "offset_top", "offset_right", "offset_bottom", "grow_horizontal", "grow_vertical"]

func _initialize() -> void:
	for source in SCENES:
		var text = FileAccess.get_file_as_string(source)
		# A copy is a different scene: it gets its own uid when Godot imports it.
		text = text.replace(text.get_slice("\n", 0), strip_uid(text.get_slice("\n", 0)))
		for node_path in LAYOUTS.get(source, {}):
			text = relayout(text, node_path, LAYOUTS[source][node_path])
		var file = FileAccess.open(SCENES[source], FileAccess.WRITE)
		file.store_string(text)
		file.close()
		print("%s -> %s" % [source, SCENES[source]])
	quit()

func strip_uid(header: String) -> String:
	var at = header.find(" uid=\"")
	if at < 0: return header
	var end = header.find("\"", at + 6)
	return header.substr(0, at) + header.substr(end + 1)

## Replaces the layout lines (and any other listed property) of one node, by path from the root.
func relayout(text: String, node_path: String, layout) -> String:
	var node_name = node_path.get_file()
	var parent = "." if !node_path.contains("/") else node_path.get_base_dir()
	var start = text.find('[node name="%s" ' % node_name)
	while start >= 0:
		var header = text.substr(start, text.find("\n", start) - start)
		if header.contains('parent="%s"' % parent): break
		start = text.find('[node name="%s" ' % node_name, start + 1)
	if start < 0:
		push_warning("No node %s" % node_path)
		return text
	var header_end = text.find("\n", start)
	var end = text.find("\n\n", start)
	if end < 0: end = text.length()
	var props = {}
	if layout is Rect2:
		props = {"anchor_left": 0.0, "anchor_top": 0.0, "anchor_right": 0.0, "anchor_bottom": 0.0,
			"offset_left": layout.position.x, "offset_top": layout.position.y,
			"offset_right": layout.end.x, "offset_bottom": layout.end.y}
	else:
		props = layout
	var touches_layout = props.keys().any(func (k): return k in LAYOUT_KEYS)
	var lines = Array(text.substr(header_end + 1, end - header_end - 1).split("\n"))
	var kept = lines.filter(func (line: String):
		var key = line.get_slice(" = ", 0)
		return !(touches_layout && LAYOUT_KEYS.has(key)) && !props.has(key))
	var new_lines = ["layout_mode = 1", "anchors_preset = -1"] if touches_layout else []
	for key in props:
		var value = props[key]
		new_lines.push_back("%s = %s" % [key, value if value is String else var_to_str(value if value is int else float(value))])
	return text.substr(0, header_end + 1) + "\n".join(new_lines + kept) + text.substr(end)
