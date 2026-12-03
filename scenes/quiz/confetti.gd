class_name Confetti
extends CPUParticles2D

## A light fall of colored paper bits from the top of the screen, for a perfect grade. It
## keeps coming for EMIT_TIME seconds, then lets the last bits land and goes away.
##   Confetti.burst(self)

const EMIT_TIME = 10.0
const COLORS = [Color("e63946"), Color("f4a261"), Color("e9c46a"), Color("2a9d8f"), Color("457b9d"),
	Color("9b5de5"), Color("f15bb5"), Color("06d6a0")]

## Starts it over the whole of `over` (a full-screen Control), on top of everything.
static func burst(over: Control) -> Confetti:
	var confetti = Confetti.new()
	confetti.z_index = 100
	over.add_child(confetti)
	confetti.start(over.get_viewport_rect().size)
	return confetti

func start(area: Vector2) -> void:
	var scale_ui = UI.TYPE_SCALE
	position = Vector2(area.x / 2.0, -20.0)
	emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	emission_rect_extents = Vector2(area.x / 2.0, 4.0)
	amount = 70
	lifetime = area.y / (140.0 * scale_ui) + 1.5
	preprocess = 0.0
	direction = Vector2(0, 1)
	spread = 25.0
	initial_velocity_min = 60.0 * scale_ui
	initial_velocity_max = 140.0 * scale_ui
	gravity = Vector2(0, 40.0 * scale_ui)
	damping_min = 5.0
	damping_max = 15.0
	angular_velocity_min = -360.0
	angular_velocity_max = 360.0
	angle_min = 0.0
	angle_max = 360.0
	# Paper bits: small rectangles that flutter (squashed as they turn).
	scale_amount_min = 5.0 * scale_ui
	scale_amount_max = 8.0 * scale_ui
	var flutter = Curve.new()
	for k in 9: flutter.add_point(Vector2(k / 8.0, 0.35 + 0.65 * absf(cos(k * 1.7))))
	split_scale = true
	scale_curve_x = null
	scale_curve_y = flutter
	var colors = Gradient.new()
	colors.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	colors.offsets = PackedFloat32Array(range(COLORS.size()).map(func (i): return i / float(COLORS.size())))
	colors.colors = PackedColorArray(COLORS)
	color_initial_ramp = colors
	var fade = Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.85, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	color_ramp = fade
	emitting = true
	await get_tree().create_timer(EMIT_TIME).timeout
	emitting = false
	await get_tree().create_timer(lifetime + 0.5).timeout
	queue_free()
