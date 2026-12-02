extends Node3D
## The desk quiz's pen. Its origin is the nib and the barrel runs along local +Y.
## It lies on the desk while you aren't writing; when the handwriting starts it's picked up and
## its nib follows the 2D pen of the answer being written (`follow`), lifted between strokes.

## Lying on the desk, right of the sheets.
const REST_TIP = Vector3(0.262, 0.0045, -0.085)
const REST_DIRECTION = Vector3(0.22, 0.0, 1.0)
## Held for writing: the barrel leans towards the writer's right hand.
const HAND_DIRECTION = Vector3(0.5, 0.62, 0.72)
## Seconds to pick it up or put it down.
const CARRY_TIME = 0.32
## Nib height off the paper between strokes.
const LIFT = 0.0035

## 0 lying on the desk, 1 in the hand.
var hold:= 0.0
var tip:= Vector3.ZERO
var rest: Transform3D

func _ready() -> void:
	rest = Transform3D(along(REST_DIRECTION, Vector3.UP), REST_TIP)
	transform = rest
	tip = REST_TIP
	var body = material(Color(0.07, 0.11, 0.32), 0.35, 0.3)
	var grip = material(Color(0.04, 0.04, 0.05), 0.9, 0.0)
	var metal = material(Color(0.85, 0.7, 0.35), 0.25, 1.0)
	add_part(cylinder(0.0003, 0.0042, 0.016), 0.008, metal)
	add_part(cylinder(0.0047, 0.0047, 0.035), 0.0335, grip)
	add_part(cylinder(0.0052, 0.0052, 0.085), 0.0935, body)
	var cap = SphereMesh.new()
	cap.radius = 0.0052
	cap.height = 0.0104
	add_part(cap, 0.136, body)
	add_part(cylinder(0.0054, 0.0054, 0.004), 0.053, metal)
	var clip = BoxMesh.new()
	clip.size = Vector3(0.0026, 0.046, 0.0015)
	var clip_part = add_part(clip, 0.11, metal)
	clip_part.position.z = 0.0062

func cylinder(bottom: float, top: float, height: float) -> CylinderMesh:
	var mesh = CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 1
	return mesh

func material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func add_part(mesh: Mesh, at_y: float, m: Material) -> MeshInstance3D:
	var part = MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = m
	part.position.y = at_y
	add_child(part)
	return part

## A basis whose +Y runs along `direction`, with +Z (the clip) as close to `facing` as it gets.
static func along(direction: Vector3, facing: Vector3) -> Basis:
	var y = direction.normalized()
	var x = y.cross(facing).normalized()
	return Basis(x, y, x.cross(y))

## Called every frame. `holding`: the handwriting is writing, so the nib goes to `nib`
## (on the paper when `down`, a little above it otherwise).
func follow(delta: float, holding: bool, nib: Vector3, down: bool) -> void:
	var target = nib + Vector3.UP * (0.0 if down else LIFT)
	if holding:
		# Picked up from the desk: go straight for it. Moving between answers: glide, but
		# keep up exactly with the writing itself.
		if hold <= 0.0 || tip.distance_to(target) < 0.012: tip = target
		else: tip = tip.lerp(target, 1.0 - exp(-28.0 * delta))
	hold = move_toward(hold, 1.0 if holding else 0.0, delta / CARRY_TIME)
	var e = smoothstep(0.0, 1.0, hold)
	# Leans the barrel a little with where it writes, as a wrist would.
	var lean = HAND_DIRECTION.normalized() + Vector3(tip.x * 0.8, 0.0, tip.z * 0.5)
	var held = Transform3D(along(lean, Vector3.BACK), tip)
	var arc = Vector3.UP * sin(PI * e) * 0.05
	transform = Transform3D(
		Basis(rest.basis.get_rotation_quaternion().slerp(held.basis.get_rotation_quaternion(), e)),
		rest.origin.lerp(held.origin, e) + arc)
