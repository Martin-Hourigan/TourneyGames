extends Node2D
## A horse that really walks: a body, a head on a neck, four legs (thigh and
## shin each) - nothing holding it up or pulling it along. Gravity pulls it
## down; the only thing moving it is its own muscles: at each hip and knee a
## pull that turns the leg one way and the body the other (equal and
## opposite, so they can't lift or push it themselves). The hooves grip the
## ground, so a leg swinging back while it's planted shoves the horse forward;
## lifted (knee bent) it swings forward again. It keeps itself level with
## its legs too - only the ones on the ground can do that. Get it wrong and
## over it goes.

const Part = preload("res://scripts/part.gd")
const Art = preload("res://scripts/art.gd")

const HIP_DROP := 5.0
## Its build (each horse its own): leg lengths, body length and depth, neck
## (the head and neck's size), muscle tone (how strong every muscle is).
var THIGH := 16.0
var SHIN := 18.0
var H := 38.0  # the body's middle, this far up when stood
var shape := {"thigh": 16.0, "shin": 18.0, "body": 48.0, "depth": 14.0, "neck": 1.0, "tone": 1.0}

## How it moves (the lab tunes these; each horse its own):
var gait := {
	"freq": 2.0,  # strides a second
	"stride": 10.0,  # each hoof goes this far either side of under its hip (px)
	"lift": 8.0,  # how high a hoof's lifted swinging forward
	"stand": 31.0,  # hoof this far below the hip (a leg's 34 straight)
	"duty": 0.55,  # the part of each stride a hoof's on the ground
	"offsets": [0.0, PI, PI, 0.0],  # front near, front far, back near, back far (a trot: diagonal pairs)
	"knees": [-1, -1, 1, 1],  # which way the knees bend (front: forward; back: the hock, back)
	"hip_kp": 200000.0, "hip_kd": 4000.0,
	"knee_kp": 200000.0, "knee_kd": 4000.0,
	"level_kp": 60000.0, "level_kd": 6000.0,  # keeping the body level (through the legs on the ground)
	"catch": 0.0,  # tipping: the hooves coming forward land further out to catch it (px per radian)
}
var dir := 1
var origin := Vector2.ZERO
var color := Color(0.55, 0.35, 0.2)
var body: RigidBody2D
var head: RigidBody2D
var thighs: Array = []
var shins: Array = []
var phase := 0.0
var fallen := false
var on := true  # (its muscles working)


func build(at: Vector2, d: int, ground_bit: int, layer: int, col: Color, g := {}, made := {}) -> void:
	origin = at
	dir = d
	color = col
	for key in made:
		shape[key] = made[key]
	THIGH = shape.thigh
	SHIN = shape.shin
	var leg := THIGH + SHIN
	H = leg * 0.91 + shape.depth * 0.5 - 2.0
	# the gait to suit the legs (unless it's given)
	gait.stand = leg * 0.91
	gait.stride = leg * 0.3
	gait.lift = leg * 0.25
	for key in g:
		gait[key] = g[key]
	for key in ["hip_kp", "hip_kd", "knee_kp", "knee_kd"]:
		gait[key] *= shape.tone
	var bl: float = shape.body
	var dp: float = shape.depth
	var size := bl * dp / (48.0 * 14.0)
	body = _part(Art.box_pts(bl, dp), Vector2(0, -H), 10.0 * size, layer, ground_bit, col)
	var nk: float = shape.neck
	var hpts := PackedVector2Array()
	for q in [Vector2(-3, 4), Vector2(3, -3), Vector2(14, -17), Vector2(23, -16), Vector2(25, -9), Vector2(13, -7), Vector2(3, 7)]:
		hpts.append(q * nk)
	head = _part(hpts, Vector2(bl * 0.44, -H - dp * 0.3), 1.0 * nk * nk, layer, ground_bit, col)
	head.paint = func(ci: CanvasItem):
		ci.draw_circle(Vector2(18 * dir, -13) * nk, 1.2, Color(0.05, 0.05, 0.05))
		ci.draw_line(Vector2(13 * dir, -16) * nk, Vector2(14 * dir, -21) * nk, col.darkened(0.2), 2.0)
	_pin(body, head, Vector2(bl * 0.44, -H - dp * 0.3))
	var tail := _part(PackedVector2Array([Vector2(0, -1), Vector2(2, 2), Vector2(-5, 16), Vector2(-9, 14)]), Vector2(-bl * 0.5, -H - dp * 0.3), 0.1, 0, 0, col.darkened(0.4))
	_pin(body, tail, Vector2(-bl * 0.5, -H - dp * 0.3))
	for i in 4:
		var hx: float = [1.0, 1.0, -1.0, -1.0][i] * (bl * 0.5 - 6.0)
		var lc := col.darkened(0.3 if i % 2 == 1 else 0.0)
		var hip := Vector2(hx, -H + dp * 0.5 - 2.0)
		var th := _part(Art.box_pts(6, THIGH), hip + Vector2(0, THIGH / 2), 1.0, 0, ground_bit, lc)
		_pin(body, th, hip)
		var knee := hip + Vector2(0, THIGH)
		var sh := _part(Art.box_pts(4, SHIN), knee + Vector2(0, SHIN / 2), 0.5, 0, ground_bit, lc)
		sh.paint = func(ci: CanvasItem): ci.draw_rect(Rect2(-2.5, SHIN / 2 - 2.5, 5, 2.5), Color(0.15, 0.12, 0.1))
		var grip := PhysicsMaterial.new()
		grip.friction = 1.2
		grip.bounce = 0.0
		sh.physics_material_override = grip
		sh.contact_monitor = true
		sh.max_contacts_reported = 2
		_pin(th, sh, knee)
		thighs.append(th)
		shins.append(sh)
	# the far legs behind the body, the near ones in front
	for i in [1, 3]:
		thighs[i].z_index = -1
		shins[i].z_index = -1


func _v(p: Vector2) -> Vector2:
	return Vector2(p.x * dir, p.y)


func _part(pts: PackedVector2Array, at: Vector2, mass: float, layer: int, mask: int, fill: Color) -> RigidBody2D:
	var p := Part.new()
	var m := PackedVector2Array()
	for q in pts:
		m.append(_v(q))
	p.pts = m
	p.fill = fill
	var cs := CollisionShape2D.new()
	var shp := ConvexPolygonShape2D.new()
	shp.set_point_cloud(m)
	cs.shape = shp
	p.add_child(cs)
	p.position = origin + _v(at)
	p.mass = mass
	p.collision_layer = layer
	p.collision_mask = mask
	add_child(p)
	return p


func _pin(a: RigidBody2D, b: RigidBody2D, at: Vector2) -> PinJoint2D:
	var j := PinJoint2D.new()
	j.position = origin + _v(at)
	add_child(j)
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	return j


## A muscle at a joint: turns the limb toward an angle (relative to what it
## hangs from), and the other thing the other way - equal and opposite.
func _muscle(limb: RigidBody2D, from: RigidBody2D, want: float, kp: float, kd: float) -> float:
	var rel := wrapf(limb.rotation - from.rotation, -PI, PI)
	var t := (want - rel) * kp - (limb.angular_velocity - from.angular_velocity) * kd
	limb.apply_torque(t)
	from.apply_torque(-t)
	return t


func feet_down() -> Array:
	var out := []
	for i in 4:
		out.append(shins[i].get_contact_count() > 0)
	return out


func control(dt: float) -> void:
	if body == null:
		return
	var ang := wrapf(body.rotation, -PI, PI)
	if absf(ang) > 1.3:
		fallen = true
	if not on:
		return
	phase += dt * gait.freq * TAU
	var down := feet_down()
	var n_down := 0
	for b in down:
		n_down += 1 if b else 0
	# keeping level: the legs on the ground turn the body back toward flat
	# (each takes a share; their own turn is the other half of it)
	var level: float = -ang * gait.level_kp - body.angular_velocity * gait.level_kd
	for i in 4:
		var u := fposmod(phase + gait.offsets[i], TAU)
		var foot := _foot(u)
		if u / TAU >= gait.duty:  # swinging forward: reach out to catch a tip (front legs a nose-dive, back legs a rear-up)
			foot.x -= gait.catch * (ang + body.angular_velocity * 0.15) * dir * (1.0 if i < 2 else -1.0)
		var want := _reach(foot, int(gait.knees[i]))
		_muscle(thighs[i], body, want.x * dir, gait.hip_kp, gait.hip_kd)
		_muscle(shins[i], thighs[i], want.y * dir, gait.knee_kp, gait.knee_kd)
		if down[i] and n_down > 0:
			body.apply_torque(level / n_down)
			thighs[i].apply_torque(-level / n_down)
	# the head held up on its neck
	_muscle(head, body, 0.0, 3000.0 * shape.neck * shape.neck * shape.neck, 100.0 * shape.neck * shape.neck)


## Where a hoof should be (from under its hip, facing right) at this point in
## its stride: on the ground going back (pushing), then lifted coming forward.
func _foot(p: float) -> Vector2:
	# (x here runs back-to-front the way the limb angles come out: + is behind)
	var duty: float = gait.duty
	var u := p / TAU
	if u < duty:
		return Vector2(-gait.stride + 2.0 * gait.stride * (u / duty), gait.stand)
	var w := (u - duty) / (1.0 - duty)
	return Vector2(gait.stride - 2.0 * gait.stride * w, gait.stand - gait.lift * sin(PI * w))


## The hip and knee angles that put the hoof at foot (from the hip): x the
## thigh's turn from straight down, y the shin's from the thigh.
func _reach(foot: Vector2, knee_way: int) -> Vector2:
	var d := clampf(foot.length(), 4.0, THIGH + SHIN - 0.5)
	var to := atan2(-foot.x, foot.y)  # (a limb at turn a points along (-sin a, cos a))
	var b := acos(clampf((THIGH * THIGH + d * d - SHIN * SHIN) / (2.0 * THIGH * d), -1.0, 1.0))
	var a1 := to + b * knee_way
	var knee := Vector2(-sin(a1), cos(a1)) * THIGH
	var f := foot.normalized() * d
	var a2 := atan2(-(f - knee).x, (f - knee).y)
	return Vector2(a1, wrapf(a2 - a1, -PI, PI))


func x() -> float:
	return body.global_position.x


func height() -> float:
	return origin.y - body.global_position.y
