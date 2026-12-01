extends Label

## Lines shown per Journey.Stage. Stages without lines keep the current text.
@export var texts: Dictionary[int, PackedStringArray]

func update_cheer(stage: int) -> void:
	var lines = Array(texts.get(stage, PackedStringArray())).filter(func (t): return !t.is_empty())
	if lines.is_empty(): return
	text = "\"%s\"" % lines.pick_random()
