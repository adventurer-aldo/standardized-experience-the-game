extends Control

## The ink ambush: the screen dims around a clear middle, ink (the user's pen color) splatters
## over everything, "Ambush" is brushed in black ink and fades out growing. The quiz then reveals its
## ambush questions and calls lift() once the intro song ends; the splatters stay until reset().
##   await $AmbushIntro.play(ink)
##   $AmbushIntro.lift()

## How see-through the splatters are, so what's under them still reads.
const SPLAT_ALPHA = 0.38
const SPLAT_SCALE = Vector2(0.35, 0.75)

func _ready() -> void:
	reset()

## Dims, splatters and paints the title; returns once the title has faded out.
func play(ink: Color) -> void:
	reset()
	show()
	var view = get_viewport_rect().size
	var dim = create_tween()
	dim.tween_property($Dim, "modulate:a", 1.0, 0.35)
	var splats = $Splatters.get_children()
	splats.shuffle()
	for splat: TextureRect in splats:
		place_splat(splat, ink, view)
	var delay = 0.15
	for splat: TextureRect in splats:
		var target_scale = splat.scale
		splat.scale = target_scale * 0.4
		var tween = create_tween()
		tween.tween_interval(delay)
		tween.tween_callback(splat.show)
		tween.tween_callback($SplatSFX.play)
		tween.tween_property(splat, "scale", target_scale, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		delay += randf_range(0.06, 0.16)
	await get_tree().create_timer(delay + 0.1).timeout

	# Black ink on a white swipe, written with a brush: never the pen color.
	var title: Control = $Title
	title.pivot_offset = title.size / 2.0
	title.scale = Vector2.ONE
	title.modulate.a = 1.0
	title.show()
	$TitleSFX.play()
	await title.write()
	await get_tree().create_timer(0.6).timeout
	var away = create_tween().set_parallel()
	away.tween_property(title, "scale", Vector2.ONE * 1.8, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	away.tween_property(title, "modulate:a", 0.0, 0.8)
	await away.finished
	title.hide()

## The dim goes; the splatters stay.
func lift() -> void:
	create_tween().tween_property($Dim, "modulate:a", 0.0, 0.8)

func reset() -> void:
	$Dim.modulate.a = 0.0
	$Title.hide()
	$Title.clear()
	for splat in $Splatters.get_children():
		splat.hide()
	hide()

func place_splat(splat: TextureRect, ink: Color, view: Vector2) -> void:
	splat.modulate = Color(ink, SPLAT_ALPHA * randf_range(0.75, 1.0))
	splat.scale = Vector2.ONE * randf_range(SPLAT_SCALE.x, SPLAT_SCALE.y)
	splat.flip_h = randf() < 0.5
	splat.pivot_offset = splat.size / 2.0
	splat.rotation = randf() * TAU
	splat.position = Vector2(randf() * view.x, randf() * view.y) - splat.size / 2.0
