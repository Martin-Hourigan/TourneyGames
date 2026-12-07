extends Node2D
## A horse and its knight: a puppet of jointed bodies. The horse only ever
## tries one thing - to get across the field: its four legs swing in a
## gallop, hooves striking the ground and shoving it along (a springy cushion
## under it keeps it from collapsing; it tries to keep level - the worse its
## balance, the more it rocks, and over it can go). The knight only tries to
## stay on and get the lance tip where it should be: sitting on the saddle (a
## pin that comes loose when they're jolted hard enough - unhorsed), pushing
## to sit up straight, a floppy helm on top, a leg dangling, and a lance - a
## long pole pinned at the hand, pointed (not very well) at the target.

const Part = preload("res://scripts/part.gd")
const Art = preload("res://scripts/art.gd")

const GROUND_BIT := 1
const RIDE := 40.0  # the horse's torso, this far above the ground
const LIMITS := false  # (hard joint limits fight the balancing: soft springs instead, in control())

var k: Dictionary
var dir := 1  # facing: 1 right, -1 left
var origin := Vector2.ZERO
var ground_y := 0.0
var rng := RandomNumberGenerator.new()
# the horse
var torso: RigidBody2D
var head: RigidBody2D
var thighs: Array = []
var shins: Array = []
# the knight
var knight: RigidBody2D
var helm: RigidBody2D
var lance: RigidBody2D
var seat: PinJoint2D
var lance_pin: PinJoint2D
var seated := true
var phase := 0.0
var stride := 0.0
var fallen := 0.0  # the horse over on its side: how long
var unseat_why := ""  # (fallen, jolt, tipped: for tuning)
var knock := 0.0  # just been hit (a lance, the sandbag): a moment when a jolt can unseat them
var aim := Vector2.ZERO  # what the lance is pointed at (the arena sets it)
var aim_on := false
var news: Array = []  # what's happened that the commentator might say ("fall", "unhorsed")
var _shoulder := Vector2.ZERO


## Builds it at x on the ground, facing d. horse_bit, knight_bit, lance_bit:
## their collision layers; hit_by: what can hit the knight; lance_mask: what
## the lance hits.
func build(knight_dict: Dictionary, d: int, x: float, ground: float, horse_bit: int, knight_bit: int, lance_bit: int, hit_by: int, lance_mask: int, seed_value: int) -> void:
	var layer := horse_bit
	k = knight_dict
	dir = d
	ground_y = ground
	origin = Vector2(x, ground)
	rng.seed = seed_value
	stride = rng.randf() * 0.4
	var hc := Color(k.horse)
	var field := Color(k.arms.field)
	var second := Color(k.arms.second)
	# the horse
	torso = _part(Art.box_pts(46, 16), Vector2(0, -RIDE), 8.0, layer, GROUND_BIT, hc, "horse")
	torso.paint = func(ci: CanvasItem):  # the caparison: cloth in their colours
		ci.draw_colored_polygon(_m(PackedVector2Array([Vector2(-24, -7), Vector2(21, -7), Vector2(23, 11), Vector2(-25, 11)])), field)
		ci.draw_line(_v(Vector2(-25, 9)), _v(Vector2(23, 9)), second, 2.0)
		ci.draw_line(_v(Vector2(-2, -7)), _v(Vector2(-2, 10)), second, 1.5)
	head = _part(PackedVector2Array([Vector2(-3, 4), Vector2(3, -3), Vector2(14, -17), Vector2(23, -16), Vector2(25, -9), Vector2(13, -7), Vector2(3, 7)]),
		Vector2(20, -44), 0.7, layer, GROUND_BIT, hc, "horse")
	head.paint = func(ci: CanvasItem):
		ci.draw_circle(_v(Vector2(18, -13)), 1.2, Color(0.05, 0.05, 0.05))
		ci.draw_line(_v(Vector2(13, -16)), _v(Vector2(14, -21)), hc.darkened(0.2), 2.0)
	_pin(torso, head, Vector2(20, -44), -0.35, 0.45)
	var tail := _part(PackedVector2Array([Vector2(0, -1), Vector2(2, 2), Vector2(-5, 16), Vector2(-9, 14)]), Vector2(-23, -44), 0.2, 0, 0, hc.darkened(0.4), "horse")
	_pin(torso, tail, Vector2(-23, -44), -0.5, 0.8)
	for i in 4:
		var hx: float = [12.0, 17.0, -13.0, -18.0][i]
		var lc := hc.darkened(0.3 if i % 2 == 1 else 0.05)
		var th := _part(Art.box_pts(5, 15), Vector2(hx, -27), 0.5, 0, 0, lc, "horse")
		_pin(torso, th, Vector2(hx, -34), 0.0, 0.0)
		var sh := _part(Art.box_pts(4, 20), Vector2(hx, -10), 0.35, 0, GROUND_BIT, lc, "horse")  # (the hooves strike the ground)
		sh.paint = func(ci: CanvasItem): ci.draw_rect(Rect2(-2.5, 7.5, 5, 2.5), Color(0.15, 0.12, 0.1))
		var grip := PhysicsMaterial.new()
		grip.friction = 1.0
		grip.bounce = 0.05
		sh.physics_material_override = grip
		sh.contact_monitor = true
		sh.max_contacts_reported = 2
		_pin(th, sh, Vector2(hx, -20), -0.1, 1.1)
		thighs.append(th)
		shins.append(sh)
	# the knight
	var knight_mask := GROUND_BIT | hit_by
	knight = _part(Art.box_pts(13, 22), Vector2(1, -61), 3.0, knight_bit, knight_mask, field, "torso")
	knight.paint = func(ci: CanvasItem):
		ci.draw_line(_v(Vector2(-6, 0)), _v(Vector2(6, 0)), second, 1.5)  # a belt
		Art.arms(ci, _v(Vector2(-1, -1)), 5.0, 11.0, k.arms)  # the shield on the arm
	_shoulder = Vector2(2 * dir, -6)
	seat = _pin(torso, knight, Vector2(0, -50), -0.5, 0.5)
	helm = _part(Art.box_pts(10, 11), Vector2(1, -77), 1.0, knight_bit, knight_mask, Color(0.72, 0.74, 0.78), "helm")
	helm.paint = func(ci: CanvasItem):
		ci.draw_rect(Rect2(_v(Vector2(0, -2)) if dir > 0 else _v(Vector2(5, -2)), Vector2(5, 1.2)), Color(0.1, 0.1, 0.12))  # the eye slit
		ci.draw_colored_polygon(_m(PackedVector2Array([Vector2(-2, -5.5), Vector2(-9, -10), Vector2(-12, -4), Vector2(3, -5)])), second)  # a plume
	_pin(knight, helm, Vector2(1, -72), -0.35, 0.35)
	var thigh := _part(Art.box_pts(11, 5), Vector2(6, -50), 0.5, 0, GROUND_BIT, Color(0.55, 0.57, 0.6), "leg")
	_pin(knight, thigh, Vector2(1, -51), -0.4, 0.6)
	var shin := _part(Art.box_pts(4, 12), Vector2(11, -44), 0.4, 0, GROUND_BIT, Color(0.55, 0.57, 0.6), "leg")
	_pin(thigh, shin, Vector2(11, -49), -0.5, 0.5)
	lance = _part(PackedVector2Array([Vector2(-18, -1.5), Vector2(68, -1.5), Vector2(68, 1.5), Vector2(-18, 1.5)]), Vector2(8, -62), 1.0, lance_bit, lance_mask, Color(0.85, 0.75, 0.55), "lance")
	lance.paint = func(ci: CanvasItem):  # striped in their colours, a vamplate at the grip
		for n in 14:
			ci.draw_line(_v(Vector2(-18 + n * 6, 0)), _v(Vector2(-12 + n * 6, 0)), field if n % 2 == 0 else second, 3.0)
		ci.draw_circle(_v(Vector2(3, 0)), 3.5, Color(0.72, 0.74, 0.78))
	lance.center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	lance.center_of_mass = Vector2.ZERO  # (balanced at the grip, so it swings about the hand)
	lance.gravity_scale = 0.25  # (held up - mostly)
	lance.contact_monitor = true
	lance.max_contacts_reported = 4
	lance_pin = _pin(knight, lance, Vector2(8, -62), -0.5, 0.5)


func _v(p: Vector2) -> Vector2:
	return Vector2(p.x * dir, p.y)


func _m(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(Vector2(p.x * dir, p.y))
	if dir < 0:  # (keep the winding)
		out.reverse()
	return out


func _part(pts: PackedVector2Array, at: Vector2, mass: float, layer: int, mask: int, fill: Color, role: String) -> RigidBody2D:
	var p := Part.new()
	var m := _m(pts)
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
	p.angular_damp = 1.0
	p.set_meta("role", role)
	p.set_meta("rig", self)
	add_child(p)
	return p


func _pin(a: RigidBody2D, b: RigidBody2D, at: Vector2, lo: float, hi: float) -> PinJoint2D:
	var j := PinJoint2D.new()
	j.position = origin + _v(at)
	add_child(j)
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	if lo != hi and LIMITS:
		j.angular_limit_enabled = true
		j.angular_limit_lower = lo if dir > 0 else -hi
		j.angular_limit_upper = hi if dir > 0 else -lo
	return j


## How firmly they sit: the jolt (px/s, knight against horse) that unseats them.
func seat_hold() -> float:
	return 30.0 + 70.0 * (k.strength * 0.5 + k.nerve * 0.3 + k.skill.joust * 0.2)


func balance() -> float:
	return k.get("balance", 0.6)


func top_speed() -> float:
	var v: float = 40.0 + 70.0 * k.speed
	match k.temper:
		"reckless":
			v *= 1.2
		"cautious":
			v *= 0.85
	return v


## Each physics step: the horse goes (or doesn't), the knight sits up, aims.
func control(dt: float) -> void:
	if torso == null:
		return
	# the gallop: each leg swings back along the ground (pushing), then lifts
	# (knee bent) and swings forward again; the hooves down push it along
	var rate: float = (11.0 + 9.0 * k.speed) * (1.15 if k.temper == "reckless" else (0.88 if k.temper == "cautious" else 1.0))
	phase += dt * rate
	var down := 0
	for i in 4:
		var p: float = phase + [0.0, PI, 0.7, PI + 0.7][i]
		_drive(thighs[i], torso, sin(p) * 0.55 * dir, 2500.0, 90.0)
		_drive(shins[i], thighs[i], maxf(0.0, -cos(p)) * 0.9 * dir, 1500.0, 50.0)
		if shins[i].get_contact_count() > 0:
			down += 1
	# soft springs: the head and the helm wobble back to about straight
	_spring(head, torso, 0.0, 9000.0, 300.0)
	if helm != null and seated:
		_spring(helm, knight, 0.0, 14000.0, 400.0)
	var ang := wrapf(torso.rotation, -PI, PI)
	var h := ground_y - torso.global_position.y
	if fallen <= 0.0 and absf(ang) > 1.05:  # over it goes
		fallen = 0.001
		news.append("fall")
	if fallen > 0.0:
		fallen += dt
		if seated and fallen > 0.25:  # (and the knight with it)
			unseat("fallen")
		if fallen > 2.4:  # rolls itself back over, then up
			torso.apply_torque(-ang * 60000.0 - torso.angular_velocity * 9000.0)
			if absf(ang) < 0.5:
				fallen = 0.0
		return
	# a springy cushion under it (only while it's about upright - the legs take
	# some of it), and trying to stay level (the steadier, the harder)
	if h < RIDE + 8.0 and absf(ang) < 0.7:
		var fy: float = (RIDE - h) * 1800.0 + torso.linear_velocity.y * 300.0
		torso.apply_central_force(Vector2(0, -clampf(fy, 0.0, 40000.0)))
	var bal := balance()
	torso.apply_torque(-ang * 160000.0 * bal - torso.angular_velocity * 14000.0 * bal)
	# the hooves on the ground shove it along (the more of them down, the more)
	if torso.linear_velocity.x * dir < top_speed():
		torso.apply_central_force(Vector2(dir * 1000.0 * down, 0))
	if not seated:
		return
	# the knight: sitting up (the nervous wobble), and the seat: jolted enough, off
	var ka := wrapf(knight.rotation, -PI, PI)
	# (they're balanced on the seat like a stick on a finger: gravity tips them
	# with about 60000 per radian; they push back harder - the steadier, the more)
	var steady: float = 110000.0 * (0.7 + k.nerve * 0.5)
	knight.apply_torque(-ka * steady - knight.angular_velocity * 9000.0 + (rng.randfn(0.0, 15000.0) if k.temper == "nervous" else 0.0))
	if knock > 0.0:  # just hit: jolted hard enough, off they come
		knock -= dt
		if (knight.linear_velocity - torso.linear_velocity).length() > seat_hold():
			unseat("jolt")
			return
	if absf(ka) > 1.5:  # tipped right over
		unseat("tipped %.2f" % ka)
		return
	# the lance: pointed (more or less) at what they're aiming for, or held up
	if lance == null:
		return
	# (the lance's built pointing the way they face: rotation 0 is level; tip up is -dir)
	var want_a := 0.0
	if aim_on:
		var to := aim - lance.global_position
		want_a = clampf(wrapf(to.angle() - (0.0 if dir > 0 else PI), -PI, PI), -0.4, 0.4)
	else:
		want_a = -0.5 * dir
	var e := wrapf(want_a - lance.rotation, -PI, PI)
	lance.apply_torque(e * 30000.0 - (lance.angular_velocity - knight.angular_velocity) * 2500.0)


## Turn a limb to an angle (relative to what it hangs from).
func _drive(b: RigidBody2D, from: RigidBody2D, want: float, kp: float, kd: float) -> void:
	var rel := wrapf(b.rotation - from.rotation, -PI, PI)
	b.apply_torque((want - rel) * kp - (b.angular_velocity - from.angular_velocity) * kd)


func _spring(b: RigidBody2D, to: RigidBody2D, rest: float, kp: float, kd: float) -> void:
	var rel := wrapf(b.rotation - to.rotation - rest, -PI, PI)
	b.apply_torque(-rel * kp - (b.angular_velocity - to.angular_velocity) * kd)


## Off they come: the seat lets go; just a floppy knight now.
func unseat(why := "") -> void:
	if not seated:
		return
	unseat_why = why
	seated = false
	if is_instance_valid(seat):
		seat.queue_free()
	news.append("unhorsed")


## The lance snaps: two bits of it go flying.
func break_lance() -> Array:
	if lance == null:
		return []
	var at := lance.global_position
	var rot := lance.rotation
	var v := lance.linear_velocity
	var bits := []
	for n in 2:
		var b := Part.new()
		b.pts = Art.box_pts(26, 3)
		b.fill = Color(k.arms.field) if n == 0 else Color(0.85, 0.75, 0.55)
		var cs := CollisionShape2D.new()
		var shp := RectangleShape2D.new()
		shp.size = Vector2(26, 3)
		cs.shape = shp
		b.add_child(cs)
		b.collision_layer = 0
		b.collision_mask = GROUND_BIT
		b.mass = 0.3
		b.position = at + Vector2(cos(rot), sin(rot)) * (10.0 + n * 30.0)
		b.rotation = rot
		add_child(b)
		b.linear_velocity = v * 0.3 + Vector2(rng.randf_range(-60, 60), rng.randf_range(-160, -60))
		b.angular_velocity = rng.randf_range(-15, 15)
		bits.append(b)
	if is_instance_valid(lance_pin):
		lance_pin.queue_free()
	lance.queue_free()
	lance = null
	return bits


func tip() -> Vector2:
	return lance.to_global(Vector2(68 * dir, 0)) if lance != null else Vector2(INF, INF)


func x() -> float:
	return torso.global_position.x


func _process(_dt: float) -> void:
	queue_redraw()


## The arm: from the shoulder to the lance grip (or hanging).
func _draw() -> void:
	if knight == null:
		return
	var sh := knight.to_global(_shoulder)
	var hand := lance.global_position if lance != null and seated else sh + Vector2(4 * dir, 10)
	draw_line(sh, hand, Color(0.55, 0.57, 0.6), 3.0)
