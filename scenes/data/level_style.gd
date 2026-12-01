class_name LevelStyle
extends RefCounted

## Per-level look for question editing and the question list (an aesthetic hook, nothing else).
##
## Each question level has a Theme file; empty ones change nothing:
##   res://themes/levels/level_1.tres  Beginner
##   res://themes/levels/level_2.tres  Advanced
##   res://themes/levels/level_3.tres  Dissertation
##   res://themes/levels/level_4.tres  Master
## The editor's Items panel gets the theme of the level being edited, each question in the list
## gets its own level's theme. To style one kind of node apart from the rest, define these type
## variations in the theme (each falls back to its base type when undefined):
##   LevelSubmit       Button        the Create!/Submit button
##   LevelTypeButton   Button        Open / Choice / Match / Table / Label / Scheme
##   LevelParameter    Button        Ordered / Strict / Gap / Shuffle / Multichoice
##   LevelQuestionRow  VBoxContainer a question in the list
## Note: theme_override_* properties set on a node in its scene still beat the theme, so drop
## those on a node you want a level theme to fully control.

const PATH = "res://themes/levels/level_%d.tres"

static var _cache: Dictionary = {}

static func get_theme(level: int) -> Theme:
	if !_cache.has(level):
		var path = PATH % level
		_cache[level] = load(path) as Theme if ResourceLoader.exists(path) else null
	return _cache[level]

static func apply(control: Control, level: int) -> void:
	control.theme = get_theme(level)
