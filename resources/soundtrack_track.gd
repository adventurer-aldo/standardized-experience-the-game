@tool
extends Resource
class_name SoundtrackTrack

## One piece of music in a Soundtrack. Which fields matter depends on the slot's kind
## (see Soundtrack.KIND_FIELDS): a menu track only uses stream + might, a quiz track can
## also carry its own rush and ambush, a rush slot only uses stream, an ambush slot uses
## ambush_prelude + ambush.

## The main loop.
@export var stream: AudioStream
## Plays alongside `stream`, faded in when in "might" mode. Optional.
@export var might: AudioStream
## Last-minute crunch. Empty = the soundtrack's default rush.
@export var rush: AudioStream
## Played once when an ambush starts. Empty = the soundtrack's default ambush.
@export var ambush_prelude: AudioStream
## Loops after the prelude.
@export var ambush: AudioStream

## The might layer: the one set, else <track>_might.<ext> next to the track if it exists.
func get_might() -> AudioStream:
	if might != null || stream == null || stream.resource_path.is_empty(): return might
	var path = "%s_might.%s" % [stream.resource_path.get_basename(), stream.resource_path.get_extension()]
	return load(path) if ResourceLoader.exists(path) else null

func is_empty() -> bool:
	return stream == null && ambush == null && ambush_prelude == null

func describe() -> String:
	var s = stream if stream != null else ambush
	return "(empty)" if s == null else Soundtrack.source_path(s).get_file().get_basename()
