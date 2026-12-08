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
	"level_feet": 1.0,  # the hooves' paths kept level with the ground, not the body (1: fully) - a tipping body's legs push it back
	"spread": 0.0,  # front hooves planted further forward, back ones further back (px)
	"push": 0.0,  # extending the leg through the push (a bound into the air), px
	"speed_k": 0.0,  # landing further forward the faster it's going (px per px/s over the aim)
}
var dir := 1
var origin := Vector2.ZERO
var color := Color(0.55, 0.35, 0.2)
var body: RigidBody2D
var head: RigidBody2D
var neck: RigidBody2D
var parts: Array = []  # (for the outline round the whole horse)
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
	# the neck (from the body's front, up and forward), the head on top of it
	var base := Vector2(bl * 0.44, -H - dp * 0.3)
	var npts := PackedVector2Array()
	for q in [Vector2(-3, 3), Vector2(3, -4), Vector2(14, -17), Vector2(19, -12), Vector2(6, 4)]:
		npts.append(q * nk)
	neck = _part(npts, base, 0.6 * nk * nk, layer, ground_bit, col)
	_pin(body, neck, base)
	var top := base + Vector2(16, -15) * nk
	var hpts := PackedVector2Array()
	for q in [Vector2(-3, -4), Vector2(8, -3), Vector2(12, 1), Vector2(10, 5), Vector2(-2, 3)]:
		hpts.append(q * nk)
	head = _part(hpts, top, 0.4 * nk * nk, layer, ground_bit, col)
	head.paint = func(ci: CanvasItem):
		ci.draw_circle(Vector2(2 * dir, -1) * nk, 1.2, Color(0.05, 0.05, 0.05))
		ci.draw_line(Vector2(-2 * dir, -4) * nk, Vector2(-1 * dir, -8) * nk, col.darkened(0.2), 2.0)
	_pin(neck, head, top)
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
	# the outline round the whole horse: every part, a little bigger, dark, behind
	var line: Node2D = load("res://scripts/painter.gd").new()
	line.z_index = 0
	line.paint = func(ci: CanvasItem):
		for q in parts:
			if not is_instance_valid(q):
				continue
			for grown in Geometry2D.offset_polygon(q.pts, 1.3):
				var outl := PackedVector2Array()
				for v in grown:
					outl.append(q.transform * v)
				if outl.size() >= 3:
					ci.draw_colored_polygon(outl, Color(0.12, 0.08, 0.06))
	add_child(line)
	# drawn in order: the outline, the far legs, then the rest
	move_child(line, 0)
	for i in [1, 3]:
		move_child(thighs[i], 1)
		move_child(shins[i], 1)


func _v(p: Vector2) -> Vector2:
	return Vector2(p.x * dir, p.y)


func _part(pts: PackedVector2Array, at: Vector2, mass: float, layer: int, mask: int, fill: Color) -> RigidBody2D:
	var p := Part.new()
	var m := PackedVector2Array()
	for q in pts:
		m.append(_v(q))
	p.pts = m
	p.fill = fill
	p.edge = Color(0, 0, 0, 0)  # (no outline per part: one round the whole horse)
	parts.append(p)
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
	if absf(ang) > 1.3 and not fallen:
		fallen = true
		news.append("fall")
	_knight_control()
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
			foot.x -= gait.speed_k * (body.linear_velocity.x * dir - gait.stride * 2.0 * gait.freq / gait.duty)
		elif gait.push > 0.0:  # through the push: the leg extends (a spring into the air)
			foot.y += gait.push * sin(PI * (u / TAU) / gait.duty)
		foot.x += gait.spread * (-1.0 if i < 2 else 1.0)  # (front hooves further forward, back ones further back: braced)
		foot = foot.rotated(ang * dir * gait.level_feet)
		var want := _reach(foot, int(gait.knees[i]))
		_muscle(thighs[i], body, want.x * dir, gait.hip_kp, gait.hip_kd)
		_muscle(shins[i], thighs[i], want.y * dir, gait.knee_kp, gait.knee_kd)
		if down[i] and n_down > 0:
			body.apply_torque(level / n_down)
			thighs[i].apply_torque(-level / n_down)
	# the head held up on its neck
	var nk3: float = shape.neck * shape.neck * shape.neck
	_muscle(neck, body, 0.0, 60000.0 * nk3, 1500.0 * shape.neck * shape.neck)  # (strong enough to hold the head up; a little give so it bobs)
	_muscle(head, neck, 0.0, 12000.0 * nk3, 300.0 * shape.neck * shape.neck)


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


# ── A knight on top: not glued on ───────────────────────────────────────────

var knight: RigidBody2D  # (the body; null: none)
var k_head: RigidBody2D
var k_leg: RigidBody2D
var k_arm: RigidBody2D
var holds: Array = []  # what keeps them on - springs that snap: {name, a, pa, b, pb, k, snap}
var rider_off := false
var pins: Array = []  # (seat, stirrup, grip)
var hold_v := 70.0  # jolted faster than this (knight against horse, px/s): off
var jolt := 0.0


## A knight sat on: seat on the saddle, foot in the stirrup, hand on the
## reins, thighs gripping - all springs, none glued: stretch one too far and
## it lets go; the last one gone, they're off.
## Their build: size, weight, grip (the jolt it takes to unseat them),
## core (how hard they hold themselves up), their lance's length and weight.
var kn := {"size": 1.0, "weight": 1.0, "grip": 1.0, "core": 1.0, "lance": 75.0, "lance_w": 1.0}
var lance: RigidBody2D


func add_knight(surcoat: Color, build_k := {}) -> void:
	for key in build_k:
		kn[key] = build_k[key]
	var grip: float = kn.grip
	var ks: float = kn.size
	var kw: float = kn.weight
	var dp: float = shape.depth
	var bl: float = shape.body
	var saddle := Vector2(-2, -H - dp * 0.5)
	var steel := Color(0.72, 0.74, 0.78)
	# the saddle on its back: a seat with a raised back and front, a girth strap,
	# a strap down to the stirrup
	var leather := Color(0.42, 0.24, 0.12)
	var top := -dp * 0.5
	body.paint = func(ci: CanvasItem):
		ci.draw_colored_polygon(PackedVector2Array([_v(Vector2(-10, top + 1)), _v(Vector2(-9, top - 4)), _v(Vector2(-6, top - 1)),
			_v(Vector2(3, top - 1)), _v(Vector2(6, top - 4)), _v(Vector2(8, top + 1)), _v(Vector2(6, top + 4)), _v(Vector2(-8, top + 4))]), leather)
		ci.draw_rect(Rect2(_v(Vector2(-1 if dir > 0 else 2, top + 3)), Vector2(3, dp - 3)), leather.darkened(0.25))
		ci.draw_line(_v(Vector2(1, top + 3)), _v(Vector2(5, top + 13)), leather.darkened(0.4), 1.0)
		ci.draw_rect(Rect2(_v(Vector2(3, top + 13)) - Vector2(2, 0), Vector2(4, 1.5)), steel)
	knight = _part(Art.box_pts(10 * ks, 20 * ks), saddle + Vector2(0, -11 * ks), 1.8 * kw * ks * ks, 0, 1, surcoat)
	k_head = _part(Art.box_pts(9 * ks, 10 * ks), saddle + Vector2(0, -26 * ks), 0.5 * kw * ks * ks, 0, 1, steel)
	k_head.paint = func(ci: CanvasItem): ci.draw_rect(Rect2(Vector2(0 if dir > 0 else -4, -2), Vector2(4, 1.2)), Color(0.1, 0.1, 0.12))
	_pin(knight, k_head, saddle + Vector2(0, -21 * ks))
	k_leg = _part(PackedVector2Array([Vector2(-2, 0), Vector2(2, 0), Vector2(9, 15), Vector2(5, 16)]), saddle + Vector2(0, -2), 0.8, 0, 1, steel.darkened(0.2))
	_pin(knight, k_leg, saddle + Vector2(0, -2))
	k_arm = _part(PackedVector2Array([Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(11, 7), Vector2(9, 9)]), saddle + Vector2(1, -17 * ks), 0.4, 0, 1, surcoat.darkened(0.15))
	_pin(knight, k_arm, saddle + Vector2(1, -17 * ks))
	# the lance: held at the hand (it swings about there), couched
	var hand := saddle + Vector2(1, -17 * ks) + Vector2(10, 8)
	var ll: float = kn.lance
	lance = _part(PackedVector2Array([Vector2(-14, -1.5), Vector2(ll - 14, -1.0), Vector2(ll - 14, 1.0), Vector2(-14, 1.5)]), hand, 0.8 * kn.lance_w, 0, 1, Color(0.85, 0.75, 0.55))
	lance.center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	lance.center_of_mass = _v(Vector2(ll * 0.3, 0))  # (balanced a bit out from the hand: it pulls down)
	lance.paint = func(ci: CanvasItem):
		for n in int(ll / 8.0):
			ci.draw_line(_v(Vector2(-14 + n * 8, 0)), _v(Vector2(-10 + n * 8, 0)), surcoat, 2.5)
		ci.draw_circle(_v(Vector2(2, 0)), 3.0, steel)
	_lance_pin = _pin(k_arm, lance, hand)
	helm = k_head
	var hip_rein := neck.to_local(origin + _v(Vector2(bl * 0.44, -H - dp * 0.3)) + _v(Vector2(4, -6) * shape.neck))
	holds = [
		{"name": "seat", "a": knight, "pa": _v(Vector2(0, 10)), "b": body, "pb": _v(Vector2(-2, -dp * 0.5)), "k": 2500.0 * grip, "snap": 7.0},
		{"name": "stirrup", "a": k_leg, "pa": _v(Vector2(7, 15.5)), "b": body, "pb": Vector2.ZERO, "k": 2200.0 * grip, "snap": 10.0},
		{"name": "reins", "a": k_arm, "pa": _v(Vector2(10, 8)), "b": neck, "pb": hip_rein, "k": 300.0 * grip, "snap": 34.0, "rope": 20.0},
		{"name": "grip", "a": k_leg, "pa": _v(Vector2(2, 5)), "b": body, "pb": Vector2.ZERO, "k": 1800.0 * grip, "snap": 7.0},
	]
	# the seat, the stirrup and the thigh's grip: joints, that let go when the
	# knight's jolted harder than they can hold (the reins: a rope, that snaps)
	# the reins: from the knight's other hand (in front of their body) to the
	# horse's mouth - slack till they're pulled taut, and they snap if yanked
	var rein_hand := _v(Vector2(6 * ks, -1 * ks))
	var mouth := _v(Vector2(10, 1) * shape.neck)
	var rein_len := knight.to_global(rein_hand).distance_to(head.to_global(mouth)) + 2.0
	holds = [{"name": "reins", "a": knight, "pa": rein_hand, "b": head, "pb": mouth, "k": 300.0 * grip, "rope": rein_len, "snap": rein_len + 16.0}]
	var straps: Node2D = load("res://scripts/painter.gd").new()
	straps.paint = func(ci: CanvasItem):
		for h in holds:
			if h.name == "reins" and is_instance_valid(h.a) and is_instance_valid(h.b):
				var from: Vector2 = h.a.to_global(h.pa)
				var to: Vector2 = h.b.to_global(h.pb)
				var sag := maxf(0.0, h.rope - from.distance_to(to)) * 0.6  # (slack: it droops)
				var mid := (from + to) * 0.5 + Vector2(0, sag)
				ci.draw_polyline(PackedVector2Array([from, mid, to]), Color(0.3, 0.17, 0.08), 1.2)
				ci.draw_circle(from, 1.6, Color(0.55, 0.57, 0.6))  # (the gauntlet on them)
	add_child(straps)
	pins.clear()
	for at in [Vector2(-2, -H - dp * 0.5 - 1), saddle + Vector2(7, 13.5)]:
		pins.append(_pin(body, knight if pins.is_empty() else k_leg, at))
	hold_v = 160.0 * grip


func _knight_control() -> void:
	if knight == null:
		return
	# their own muscles keep their shape (sitting up is up to the seat, the
	# stirrup and the reins)
	_muscle(k_head, knight, 0.0, 30000.0, 900.0)  # (holding the helm steady on the shoulders)
	_muscle(k_leg, knight, 0.0, 70000.0 * kn.core, 2500.0 * kn.core)  # (the leg's held by the stirrup: this holds them up)
	_muscle(k_arm, knight, 0.0, 30000.0 * kn.core, 600.0)
	if lance != null:  # couched: braced against the body, held level - or pointed (a little) at what they're aiming for
		var want := 0.0
		if aim_on and not pins.is_empty():
			var to := aim - lance.global_position
			var world := clampf(wrapf(to.angle() - (0.0 if dir > 0 else PI), -PI, PI), -0.35, 0.35)
			want = wrapf(world - knight.rotation, -PI, PI)
		_muscle(lance, knight, want, 90000.0 * kn.core, 2500.0)
	for h in holds.duplicate():
		var a: RigidBody2D = h.a
		var b: RigidBody2D = h.b
		var ra := a.global_transform.basis_xform(h.pa)
		var rb := b.global_transform.basis_xform(h.pb)
		var pa := a.global_position + ra
		var pb := b.global_position + rb
		var stretch := pb - pa
		if stretch.length() > h.snap:  # too far: it lets go
			holds.erase(h)
			continue
		if h.has("rope"):  # (a rope: only pulls once it's taut)
			if stretch.length() <= h.rope:
				continue
			stretch = stretch.normalized() * (stretch.length() - h.rope)
		var va := a.linear_velocity + Vector2(-a.angular_velocity * ra.y, a.angular_velocity * ra.x)
		var vb := b.linear_velocity + Vector2(-b.angular_velocity * rb.y, b.angular_velocity * rb.x)
		var f: Vector2 = stretch * h.k + (vb - va) * h.k * 0.06
		a.apply_force(f, ra)
		b.apply_force(-f, rb)
	if not pins.is_empty():
		var at := knight.global_position - body.global_position
		var horse_v := body.linear_velocity + Vector2(-body.angular_velocity * at.y, body.angular_velocity * at.x)
		jolt = (knight.linear_velocity - horse_v).length()
		if jolt > hold_v or fallen:
			unseat()
	if seated and pins.is_empty():
		seated = false
		news.append("unhorsed")
	if not rider_off and pins.is_empty() and _off_saddle():
		rider_off = true


func _off_saddle() -> bool:
	return knight.global_position.distance_to(body.global_position) > 30.0


func x() -> float:
	return body.global_position.x


# ── In a contest (what the arena asks of it) ────────────────────────────────

var k: Dictionary = {}  # (the knight's record, from the roster)
var news: Array = []  # ("fall", "unhorsed")
var seated := true
var knock := 0.0  # (unused here: a hit's shove does the jolting)
var helm: RigidBody2D
var aim := Vector2.ZERO
var aim_on := false
var _lance_pin: PinJoint2D


## Their collision layers in the arena; the parts tagged for what hits them.
func set_layers(knight_bit: int, knight_mask: int, lance_bit: int, lance_mask: int) -> void:
	for p in [knight, k_head, k_leg, k_arm]:
		p.collision_layer = knight_bit
		p.collision_mask = knight_mask
		p.set_meta("rig", self)
	# their body and helm are solid against their own horse (no slipping
	# through it: off the back or the side); the dangling leg and arm aren't
	var own := body.collision_layer
	knight.collision_mask |= own
	k_head.collision_mask |= own
	knight.set_meta("role", "torso")
	k_head.set_meta("role", "helm")
	k_leg.set_meta("role", "leg")
	k_arm.set_meta("role", "leg")
	lance.collision_layer = lance_bit
	lance.collision_mask = lance_mask
	lance.set_meta("role", "lance")
	lance.set_meta("rig", self)
	for p in [body, neck, head]:
		p.set_meta("role", "horse")
		p.set_meta("rig", self)


func tip() -> Vector2:
	return lance.to_global(_v(Vector2(kn.lance - 14.0, 0))) if lance != null else Vector2(INF, INF)


func unseat() -> void:
	if not pins.is_empty() and knight != null:  # (thrown off backwards)
		knight.apply_central_impulse(Vector2(-dir * 40.0, -30.0) * knight.mass)
	for j in pins:
		if is_instance_valid(j):
			j.queue_free()
	pins.clear()


## The lance snaps: two bits go flying.
func break_lance() -> Array:
	if lance == null:
		return []
	var at := lance.global_position
	var rot := lance.rotation
	var v := lance.linear_velocity
	var bits := []
	for n in 2:
		var b := Part.new()
		b.pts = Art.box_pts(kn.lance * 0.35, 2.5)
		b.fill = Color(0.85, 0.75, 0.55)
		var cs := CollisionShape2D.new()
		var shp := RectangleShape2D.new()
		shp.size = Vector2(kn.lance * 0.35, 2.5)
		cs.shape = shp
		b.add_child(cs)
		b.collision_layer = 0
		b.collision_mask = 1
		b.mass = 0.3
		b.position = at + Vector2(cos(rot), sin(rot)) * dir * (10.0 + n * kn.lance * 0.4)
		b.rotation = rot
		add_child(b)
		b.linear_velocity = v * 0.3 + Vector2(randf_range(-60, 60), randf_range(-160, -60))
		b.angular_velocity = randf_range(-15, 15)
		bits.append(b)
	if is_instance_valid(_lance_pin):
		_lance_pin.queue_free()
	parts.erase(lance)
	lance.queue_free()
	lance = null
	return bits


func height() -> float:
	return origin.y - body.global_position.y
