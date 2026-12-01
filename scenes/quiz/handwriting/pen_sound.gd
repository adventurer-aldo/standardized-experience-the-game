class_name PenSound
extends AudioStreamPlayer

## Looping pencil scratch (audio/sfx/pencil_scratch.ogg) that fades in while a pen is on the
## paper. Each letter scratches at its own pitch, so words don't sound like one long hiss.
## Also plays the eraser rub.

const SCRATCH = preload("res://audio/sfx/pencil_scratch.ogg")
const ERASER = preload("res://audio/sfx/eraser.ogg")
const LOUD_DB = -8.0
const QUIET_DB = -50.0

var eraser: AudioStreamPlayer
var level:= 0.0
var target:= 0.0

static func make() -> PenSound:
	var sound = PenSound.new()
	var stream: AudioStreamOggVorbis = SCRATCH.duplicate()
	stream.loop = true
	sound.stream = stream
	sound.bus = &"SFX"
	sound.volume_db = QUIET_DB
	return sound

func _ready() -> void:
	eraser = AudioStreamPlayer.new()
	eraser.stream = ERASER
	eraser.bus = &"SFX"
	eraser.volume_db = -6.0
	add_child(eraser)

## Called every frame: `writing` while the nib is moving on the paper; `key` is what's being
## written (its pitch). Speed 0..1 makes it louder.
func scratch(writing: bool, key:= "", speed:= 1.0) -> void:
	target = clampf(speed, 0.3, 1.0) if writing else 0.0
	if writing && !key.is_empty():
		var h:= absi(hash(key))
		pitch_scale = 0.82 + float(h % 37) / 100.0
	if target > 0.0 && !playing:
		play(randf() * 1.0)

func _process(delta: float) -> void:
	level = move_toward(level, target, delta * (14.0 if target > level else 5.0))
	volume_db = lerpf(QUIET_DB, LOUD_DB, level) if level > 0.01 else QUIET_DB
	if level <= 0.01 && target == 0.0 && playing: stop()

func erase() -> void:
	eraser.pitch_scale = randf_range(0.9, 1.15)
	eraser.play()
