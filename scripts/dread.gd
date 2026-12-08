extends Node2D
## DREAD JOUST: the tourney of the dead. The riders are skeletons, empty
## animated armour, stitched zombies; the steeds are machines - iron wheels,
## a tracked crawler, skates with a rocket on the back - real bodies, driven
## by their own motors (wheels turning against the ground, a rocket
## pushing). They start a long way apart and zoom at each other (the camera
## pulling in as they close); a lance into a rider is an explosion that
## blows everything about, and the rider bursts into pieces. Bet on a bout,
## watch it, on to the next.

const Part = preload("res://scripts/part.gd")
const Painter = preload("res://scripts/painter.gd")
const Art = preload("res://scripts/art.gd")

const GROUND := 220.0
const FIELD := 1400.0
const G_BIT := 1
const SAVE := "user://dread.json"
const NAMES_A := ["SIR GRIMBLE", "THE RATTLING DUKE", "LADY MORTICE", "OLD BONEWRIGHT", "SIR HOLLOWAY", "THE STITCHED BARON",
	"DAME CRYPTWELL", "SIR MARROWBY", "THE EMPTY KNIGHT", "LORD GRAVELY", "SISTER SHROUD", "SIR CLATTER"]
const EPITHETS := ["THE HOLLOW", "OF THE DEEP BARROW", "THE TWICE-BURIED", "THE UNRESTING", "OF ROTTING MOOR", "THE LOOSE-JAWED", ""]
const STEEDS := ["WHEELS", "TREADS", "ROCKET"]
const BODIES := ["SKELETON", "ARMOUR", "ZOMBIE"]

var rng := RandomNumberGenerator.new()
var riders: Array = []  # {name, steed, body, speed, aim, grit, w, n}
var coins := 0
var bout: Array = [0, 1]
var event := "joust"  # joust, archery, duel
const EVENTS_ON := false  # (archery and the duel: off for now)
const EVENT_NAMES := {"joust": "THE JOUST", "archery": "ARCHERY", "duel": "THE DUEL - RAPIERS"}
var mode := "bet"  # bet, ride, result
var pick := -1
var stake := 10
var odds: Array = [2.0, 2.0]
var winner := -1
var payout := 0
var pass_n := 0
var t := 0.0
var after := 0.0
var lines: Array = []
# the bout in progress
var mounts: Array = []  # {chassis, wheels, rider parts..., lance, seat joints, burst}
var bits: Array = []  # everything to clear after a bout
var sparks: Array = []  # [p, v, life, colour, size]
var flashes: Array = []  # [p, life]
var cam: Camera2D
var hud: Node2D
var crossed := false  # (this pass: they've met - the close-up shown)
var inset_t := 0.0
var _font: Font


func _ready() -> void:
	rng.randomize()
	Engine.physics_ticks_per_second = 240
	var sky := CanvasLayer.new()
	sky.layer = -1
	add_child(sky)
	var sky_p := Painter.new()
	sky_p.paint = _draw_sky
	sky.add_child(sky_p)
	var world := Painter.new()
	world.z_index = -5
	world.paint = _draw_world
	add_child(world)
	var front := Painter.new()
	front.z_index = 5
	front.paint = _draw_fx
	add_child(front)
	var ground := StaticBody2D.new()
	var cs := CollisionShape2D.new()
	var shp := RectangleShape2D.new()
	shp.size = Vector2(6000, 200)
	cs.shape = shp
	ground.position = Vector2(FIELD * 0.5, GROUND + 100)
	ground.collision_layer = G_BIT
	var mat := PhysicsMaterial.new()
	mat.friction = 1.0
	ground.physics_material_override = mat
	ground.add_child(cs)
	add_child(ground)
	cam = Camera2D.new()
	cam.position = Vector2(FIELD * 0.5, 140)
	add_child(cam)
	cam.make_current()
	var ui := CanvasLayer.new()
	ui.layer = 1
	add_child(ui)
	hud = Painter.new()
	hud.paint = _draw_hud
	ui.add_child(hud)
	if not _load():
		_new_game()
	_next_bout()
	for ev in ["joust", "archery", "duel"]:  # (screenshots: straight into one)
		if ("--dread-" + ev) in OS.get_cmdline_args():
			event = ev
			_start()


func _new_game() -> void:
	riders.clear()
	var used := []
	while riders.size() < 12:
		var nm: String = NAMES_A[rng.randi() % NAMES_A.size()]
		var ep: String = EPITHETS[rng.randi() % EPITHETS.size()]
		var full := (nm + " " + ep).strip_edges()
		if full in used:
			continue
		used.append(full)
		riders.append({"name": full, "steed": STEEDS[rng.randi() % 3], "body": BODIES[rng.randi() % 3],
			"speed": rng.randf_range(0.4, 1.0), "aim": rng.randf_range(0.3, 0.95), "grit": rng.randf_range(0.4, 1.0),
			"blade": rng.randf_range(0.3, 0.95), "tip": rng.randf(), "w": 0, "n": 0})
	coins = 1000000 if load("res://scripts/main.gd").test_mode else 100


func _next_bout() -> void:
	var a := rng.randi() % riders.size()
	var b := (a + 1 + rng.randi() % (riders.size() - 1)) % riders.size()
	bout = [a, b]
	var roll := rng.randf()
	event = "joust"  # (archery and the duel are switched off for now - the joust's the thing)
	if EVENTS_ON:
		event = "joust" if roll < 0.5 else ("archery" if roll < 0.75 else "duel")
	var ws := []
	var total := 0.0
	for i in bout:
		var r: Dictionary = riders[i]
		var x: float = exp(((r.w + 1.0) / (r.n + 2.0)) * 2.5)
		ws.append(x)
		total += x
	odds = [maxf(1.1, snappedf(0.88 / (ws[0] / total), 0.1)), maxf(1.1, snappedf(0.88 / (ws[1] / total), 0.1))]
	pick = -1
	stake = clampi(stake, mini(1, coins), coins)
	mode = "bet"
	_clear()
	_place_camera(true)


func _clear() -> void:
	for f in fencers:
		if is_instance_valid(f.node):
			f.node.queue_free()
	fencers.clear()
	for m in mounts:
		for key in ["node"]:
			if is_instance_valid(m[key]):
				m[key].queue_free()
	mounts.clear()
	for b in bits:
		if is_instance_valid(b):
			b.queue_free()
	bits.clear()


# ── A bout ───────────────────────────────────────────────────────────────────

## Their colour: their lance tip, their arrows' fletching, their blade - and
## the burst when they score.
func tip_col(r: Dictionary) -> Color:
	return Color.from_hsv(float(r.get("tip", float(hash(r.name) % 1000) / 1000.0)), 0.8, 1.0)


func _start() -> void:
	mode = "ride"
	pass_n = 0
	lines = []
	match event:
		"archery":
			_start_archery()
		"duel":
			_start_duel()
		_:
			_start_pass()


func _start_pass() -> void:
	_clear()
	pass_n += 1
	t = 0.0
	after = 0.0
	mounts = [_mount(riders[bout[0]], 1, 60.0, 0), _mount(riders[bout[1]], -1, FIELD - 60.0, 1)]
	var tilt := Painter.new()  # the tilt: an iron fence down the middle (the far rider behind it)
	tilt.z_index = 0
	tilt.paint = func(ci: CanvasItem):
		for x in range(-200, int(FIELD) + 200, 22):
			ci.draw_rect(Rect2(x, GROUND - 30, 3, 30), Color(0.14, 0.12, 0.16))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 1, GROUND - 30), Vector2(x + 4, GROUND - 30), Vector2(x + 1.5, GROUND - 35)]), Color(0.14, 0.12, 0.16))
		ci.draw_rect(Rect2(-200, GROUND - 27, FIELD + 400, 3), Color(0.2, 0.18, 0.22))
		ci.draw_rect(Rect2(-200, GROUND - 14, FIELD + 400, 3), Color(0.2, 0.18, 0.22))
	add_child(tilt)
	bits.append(tilt)
	crossed = false
	say("PASS %d!" % pass_n if pass_n > 1 else "RIDE!")


func say(s: String) -> void:
	lines.append(s)
	while lines.size() > 3:
		lines.pop_front()


## A steed with its rider: the machine (a chassis on its wheels, treads or
## skates), the rider on top (a body, a skull, an arm with the lance, a leg)
## held on by a seat that lets go when they're hit.
func _mount(r: Dictionary, dir: int, x: float, side: int) -> Dictionary:
	var node := Node2D.new()
	node.z_index = 1 if side == 0 else -1
	add_child(node)
	var m := {"node": node, "r": r, "dir": dir, "side": side, "wheels": [], "parts": [], "joints": [], "burst": false, "seat": [], "hit": false}
	var me_bit := 2 if side == 0 else 4
	var them_bit := 4 if side == 0 else 2
	var lance_bit := 8 if side == 0 else 16
	var metal := Color(0.32, 0.3, 0.34)
	var at := Vector2(x, GROUND)
	var chassis: RigidBody2D
	match r.steed:
		"WHEELS":
			chassis = _body(node, _flip(Art.box_pts(42, 12), dir), at + Vector2(0, -22), 7.0, 0, G_BIT, metal)
			for wx in [-15.0, 15.0]:
				m.wheels.append(_wheel(node, at + Vector2(wx * dir, -9), 9.0, chassis))
		"TREADS":
			chassis = _body(node, _flip(Art.box_pts(46, 14), dir), at + Vector2(0, -20), 8.0, 0, G_BIT, metal.darkened(0.2))
			for wx in [-17.0, -6.0, 5.0, 16.0]:
				m.wheels.append(_wheel(node, at + Vector2(wx * dir, -6), 6.0, chassis))
		_:  # skates and a rocket
			chassis = _body(node, _flip(PackedVector2Array([Vector2(-20, -6), Vector2(16, -6), Vector2(22, 2), Vector2(-20, 6)]), dir), at + Vector2(0, -14), 6.0, 0, G_BIT, Color(0.45, 0.25, 0.25))
			for wx in [-14.0, 14.0]:
				var sk := _wheel(node, at + Vector2(wx * dir, -4), 4.0, chassis)
				var slick := PhysicsMaterial.new()
				slick.friction = 0.02
				sk.physics_material_override = slick
				m.wheels.append(sk)
	m.chassis = chassis
	chassis.set_meta("mount", m)
	# a metal horse on it: body, neck, head (iron, riveted); the reins run to its mouth
	var iron := metal.lightened(0.15)
	chassis.paint = func(ci: CanvasItem):
		var d := float(dir)
		var horse := PackedVector2Array([Vector2(-20, -12), Vector2(14, -12), Vector2(18, -22), Vector2(24, -34), Vector2(34, -30),
			Vector2(35, -25), Vector2(27, -22), Vector2(22, -6), Vector2(-20, -4)])
		var hp := PackedVector2Array()
		for q in horse:
			hp.append(Vector2(q.x * d, q.y))
		ci.draw_colored_polygon(hp, iron)
		var closed := hp.duplicate()
		closed.append(hp[0])
		ci.draw_polyline(closed, Color(0.05, 0.03, 0.06), 1.2)
		ci.draw_line(Vector2(-22 * d, -10), Vector2(-28 * d, -2), iron.darkened(0.3), 2.5)  # a tail of chain
		ci.draw_circle(Vector2(29 * d, -30), 1.6, tip_col(r))  # its eye glows their colour
		for k in 5:  # rivets
			ci.draw_circle(Vector2((-16 + k * 7) * d, -9), 0.8, Color(0.15, 0.13, 0.17))
		ci.draw_line(Vector2(22 * d, -33), Vector2(20 * d, -38), iron.darkened(0.2), 2.0)  # an ear
	# the rider
	var col: Color
	var head_col: Color
	match r.body:
		"SKELETON":
			col = Color(0.88, 0.86, 0.78)
			head_col = Color(0.92, 0.9, 0.82)
		"ARMOUR":
			col = Color(0.55, 0.58, 0.64)
			head_col = Color(0.62, 0.65, 0.7)
		_:
			col = Color(0.42, 0.55, 0.35)
			head_col = Color(0.5, 0.62, 0.42)
	var top: float = chassis.global_position.y - 8.0
	var seat_at := Vector2(x - 2 * dir, top)
	var torso := _body(node, _flip(Art.box_pts(10, 18), dir), seat_at + Vector2(0, -9), 2.0, me_bit, G_BIT | 32, col)
	var body_kind: String = r.body
	torso.paint = func(ci: CanvasItem):
		match body_kind:
			"SKELETON":  # ribs
				for k in 4:
					ci.draw_line(Vector2(-4, -6 + k * 3), Vector2(4, -6 + k * 3), Color(0.3, 0.28, 0.25), 1.0)
			"ZOMBIE":  # stitches
				ci.draw_line(Vector2(-1, -8), Vector2(-1, 8), Color(0.2, 0.15, 0.1), 1.0)
				for k in 5:
					ci.draw_line(Vector2(-3, -7 + k * 3.5), Vector2(1, -7 + k * 3.5), Color(0.2, 0.15, 0.1), 1.0)
			"ARMOUR":
				ci.draw_line(Vector2(-5, 0), Vector2(5, 0), Color(0.35, 0.36, 0.4), 1.5)
	var head := _body(node, _flip(Art.box_pts(9, 9), dir), seat_at + Vector2(0, -23), 0.6, me_bit, G_BIT | 32, head_col)
	head.paint = func(ci: CanvasItem):
		var glow := Color(0.4, 1.0, 0.5) if body_kind != "ZOMBIE" else Color(1.0, 0.85, 0.3)
		ci.draw_circle(Vector2(2 * dir, -1), 1.4, glow if body_kind == "ARMOUR" else Color(0.1, 0.08, 0.08))
		ci.draw_circle(Vector2(-1 * dir, -1), 1.4, glow if body_kind == "ARMOUR" else Color(0.1, 0.08, 0.08))
		if body_kind == "SKELETON":
			for k in 3:
				ci.draw_line(Vector2(-2 + k * 2, 3), Vector2(-2 + k * 2, 4.5), Color(0.2, 0.18, 0.15), 1.0)
	var leg := _body(node, _flip(PackedVector2Array([Vector2(-2, 0), Vector2(2, 0), Vector2(7, 13), Vector2(3, 14)]), dir), seat_at + Vector2(0, -1), 0.6, me_bit, G_BIT | 32, col.darkened(0.15))
	var arm := _body(node, _flip(PackedVector2Array([Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(11, 6), Vector2(9, 8)]), dir), seat_at + Vector2(1 * dir, -15), 0.4, me_bit, G_BIT | 32, col.darkened(0.1))
	var hand := seat_at + Vector2(11 * dir, -8)
	var lance := _body(node, _flip(PackedVector2Array([Vector2(-12, -1.5), Vector2(70, -1), Vector2(76, 0), Vector2(70, 1), Vector2(-12, 1.5)]), dir), hand, 0.8, lance_bit, them_bit | G_BIT, Color(0.25, 0.22, 0.28))
	lance.center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	lance.center_of_mass = Vector2.ZERO
	lance.paint = func(ci: CanvasItem):
		ci.draw_circle(Vector2(76 * dir, 0), 2.2, tip_col(r))  # their colour on the tip
		ci.draw_circle(Vector2(2 * dir, 0), 3.0, Color(0.4, 0.38, 0.42))
	lance.contact_monitor = true
	lance.max_contacts_reported = 4
	lance.body_entered.connect(_lance_hit.bind(m))
	m.torso = torso
	m.head = head
	m.leg = leg
	m.arm = arm
	m.lance = lance
	m.parts = [torso, head, leg, arm, lance]
	for p in [torso, head, leg, arm]:
		p.set_meta("rider_of", m)
	m.joints = [_pin(node, torso, head, seat_at + Vector2(0, -18)), _pin(node, torso, leg, seat_at + Vector2(0, -1)),
		_pin(node, torso, arm, seat_at + Vector2(1 * dir, -15)), _pin(node, arm, lance, hand)]
	m.seat = [_pin(node, chassis, torso, seat_at), _pin(node, chassis, leg, seat_at + Vector2(6 * dir, 12))]
	m.err = rng.randfn(0.0, 3.0 + (1.0 - r.aim) * 12.0)
	# the depth we can't see from the side: how far left or right the lance
	# goes (its aim, the steed drifting); |1| is the edge of the rider. Wide:
	# it can't touch them. Off-centre: a glance.
	m.lat = rng.randfn(0.0, 0.6 + (1.0 - r.aim) * 0.9) + rng.randfn(0.0, 0.25)
	if absf(m.lat) > 0.9:
		lance.collision_mask = G_BIT
	m.lower = 0.0
	m.lower_at = rng.randf_range(520.0, 760.0)  # (when they bring the lance down)
	m.glanced = false
	return m


func _flip(pts: PackedVector2Array, dir: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(Vector2(p.x * dir, p.y))
	if dir < 0:
		out.reverse()
	return out


func _body(node: Node2D, pts: PackedVector2Array, at: Vector2, mass: float, layer: int, mask: int, fill: Color) -> RigidBody2D:
	var p := Part.new()
	p.pts = pts
	p.fill = fill
	p.edge = Color(0.05, 0.03, 0.06, 0.9)
	var cs := CollisionShape2D.new()
	var shp := ConvexPolygonShape2D.new()
	shp.set_point_cloud(pts)
	cs.shape = shp
	p.add_child(cs)
	p.position = at
	p.mass = mass
	p.collision_layer = layer
	p.collision_mask = mask
	node.add_child(p)
	return p


func _wheel(node: Node2D, at: Vector2, r: float, chassis: RigidBody2D) -> RigidBody2D:
	var w := Part.new()
	var pts := PackedVector2Array()
	for i in 12:
		pts.append(Vector2(cos(TAU * i / 12.0), sin(TAU * i / 12.0)) * r)
	w.pts = pts
	w.fill = Color(0.18, 0.17, 0.2)
	w.edge = Color(0.05, 0.03, 0.06)
	w.paint = func(ci: CanvasItem):
		ci.draw_line(Vector2(-r * 0.7, 0), Vector2(r * 0.7, 0), Color(0.5, 0.48, 0.52), 1.5)
		ci.draw_line(Vector2(0, -r * 0.7), Vector2(0, r * 0.7), Color(0.5, 0.48, 0.52), 1.5)
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = r
	cs.shape = c
	w.add_child(cs)
	w.position = at
	w.mass = 1.0
	w.collision_layer = 0
	w.collision_mask = G_BIT
	var grip := PhysicsMaterial.new()
	grip.friction = 1.2
	w.physics_material_override = grip
	node.add_child(w)
	_pin(node, chassis, w, at)
	return w


func _pin(node: Node2D, a: RigidBody2D, b: RigidBody2D, at: Vector2) -> PinJoint2D:
	var j := PinJoint2D.new()
	j.position = at
	node.add_child(j)
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	return j


func _muscle(limb: RigidBody2D, from: RigidBody2D, want: float, kp: float, kd: float) -> void:
	var rel := wrapf(limb.rotation - from.rotation, -PI, PI)
	var tq := (want - rel) * kp - (limb.angular_velocity - from.angular_velocity) * kd
	limb.apply_torque(tq)
	from.apply_torque(-tq)


func _physics_process(dt: float) -> void:
	if mode == "bet":
		return
	if event == "archery":
		_archery_step(dt)
		return
	if event == "duel":
		_duel_step(dt)
		return
	if mounts.is_empty():
		return
	t += dt
	for i in mounts.size():
		var m: Dictionary = mounts[i]
		var r: Dictionary = m.r
		var top: float = 260.0 + 220.0 * r.speed
		var ch: RigidBody2D = m.chassis
		if not is_instance_valid(ch):
			continue
		var going: bool = mode == "ride" and after == 0.0
		# the machine drives itself: the wheels turned by their motor (or the rocket pushing)
		if r.steed == "ROCKET":
			if going and ch.linear_velocity.x * m.dir < top:
				ch.apply_central_force(Vector2(m.dir * 2600.0, 0))
		else:
			for w in m.wheels:
				if going and w.angular_velocity * m.dir < top / 8.0:
					w.apply_torque(m.dir * (9000.0 if r.steed == "WHEELS" else 5000.0))
		ch.apply_torque(-wrapf(ch.rotation, -PI, PI) * 6000.0 - ch.angular_velocity * 600.0)  # (a gyro in it)
		if m.burst:
			continue
		# the rider: sitting up, the skull steady, the lance at the other one
		_muscle(m.torso, ch, 0.0, 160000.0, 6000.0)  # (sturdy in the saddle)
		_muscle(m.head, m.torso, 0.0, 30000.0, 900.0)
		_muscle(m.leg, m.torso, 0.0, 20000.0, 600.0)
		_muscle(m.arm, m.torso, 0.0, 15000.0, 400.0)
		var other: Dictionary = mounts[1 - i]
		var want := 0.0
		if is_instance_valid(m.lance) and not other.burst and is_instance_valid(other.torso):
			var to: Vector2 = other.torso.global_position + Vector2(0, m.err) - m.lance.global_position
			var ang: float = clampf(wrapf(to.angle() - (0.0 if m.dir > 0 else PI), -PI, PI), -0.3, 0.3)
			want = wrapf(ang - m.torso.rotation, -PI, PI)
		# held upright (it's heavy) until they close, then brought down level
		if is_instance_valid(other.chassis) and absf(other.chassis.global_position.x - ch.global_position.x) < m.lower_at:
			m.lower = minf(1.0, m.lower + dt / 0.45)
		want = lerpf(-PI * 0.5 * m.dir, want, m.lower)
		if is_instance_valid(m.lance):
			_muscle(m.lance, m.torso, want, 30000.0, 900.0)
	# the pass: they've gone by each other / someone's in bits / it's dragging on
	if mode == "ride":
		var a: Dictionary = mounts[0]
		var b: Dictionary = mounts[1]
		if not crossed and is_instance_valid(a.chassis) and is_instance_valid(b.chassis) and absf(a.chassis.global_position.x - b.chassis.global_position.x) < 60.0:
			crossed = true
			inset_t = 2.4
			for mm in [a, b]:
				if absf(mm.lat) > 0.9:
					say("%s GOES WIDE TO THE %s!" % [mm.r.name, "LEFT" if mm.lat < 0.0 else "RIGHT"])
		if after == 0.0 and (a.burst or b.burst or a.chassis.global_position.x - b.chassis.global_position.x > 400.0 or t > 12.0):
			after = 0.001
			if not a.burst and not b.burst:
				say(["THEY MISS! ROUND AGAIN!", "NOTHING BUT WIND!", "A WHISKER APART!"][rng.randi() % 3])
		if after > 0.0:
			after += dt
			if after > 2.2:
				_end_pass()
	_place_camera(false)


func _end_pass() -> void:
	var a: Dictionary = mounts[0]
	var b: Dictionary = mounts[1]
	if a.burst != b.burst:
		_finish(1 if a.burst else 0)
	elif a.burst and b.burst:
		say("BOTH IN PIECES! THE STRONGER STOMACH WINS...")
		_finish(0 if riders[bout[0]].grit >= riders[bout[1]].grit else 1)
	elif pass_n >= 3:
		var w := rng.randi() % 2
		say("THE CRYPT-HERALD FLIPS A BONE... %s!" % riders[bout[w]].name)
		_finish(w)
	else:
		_start_pass()


func _finish(w: int) -> void:
	winner = w
	for k in 2:
		var r: Dictionary = riders[bout[k]]
		r.n += 1
		if k == w:
			r.w += 1
	payout = 0
	if pick >= 0 and pick == w:
		payout = roundi(stake * odds[pick])
		coins += payout
	mode = "result"
	say("%s WINS!" % riders[bout[w]].name)
	_save()


## A lance into a rider: an explosion where it lands - the rider burst into
## pieces, everything near blown about, the lance shattered.
func _lance_hit(hit: Node, m: Dictionary) -> void:
	if mode != "ride" or m.hit or m.burst or not hit.has_meta("rider_of"):
		return
	var victim: Dictionary = hit.get_meta("rider_of")
	if victim == m or victim.burst:
		return
	var rel: float = (m.lance.linear_velocity - (hit as RigidBody2D).linear_velocity).length()
	if rel < 60.0:
		return
	m.hit = true
	if absf(m.lat) > 0.5:  # off-centre: a glance off the shoulder or the shield - sparks, a shove, nothing more
		m.glanced = true
		var gat: Vector2 = (hit as Node2D).global_position
		_boom.call_deferred(gat, tip_col(m.r), 8)
		(hit as RigidBody2D).apply_central_impulse(Vector2(m.dir * 90.0, -30.0))
		say(["%s GLANCES OFF THE SHOULDER!", "%s SKIDS OFF THE SHIELD!", "A GLANCING BLOW FROM %s!"][rng.randi() % 3] % m.r.name)
		return
	var at: Vector2 = (hit as Node2D).global_position
	_explode.call_deferred(at, victim, m)
	m.boom = tip_col(m.r)


func _explode(at: Vector2, victim: Dictionary, m: Dictionary) -> void:
	_boom(at, tip_col(m.r), 40)
	_burst(victim, at)
	if is_instance_valid(m.lance):  # the lance goes too
		for j in m.joints:
			if is_instance_valid(j) and (j.get_node_or_null(j.node_b) == m.lance):
				j.queue_free()
		m.lance.apply_central_impulse(Vector2(-m.dir * 200, -150))
		m.lance.angular_velocity = rng.randf_range(-20, 20)
	for mm in mounts:  # the blast shoves everything nearby
		for p in mm.parts + [mm.chassis]:
			if is_instance_valid(p):
				var d: Vector2 = (p as Node2D).global_position - at
				if d.length() < 90.0:
					(p as RigidBody2D).apply_central_impulse(d.normalized() * (90.0 - d.length()) * 6.0 * (p as RigidBody2D).mass)
	say(["KABOOM! %s IS BLOWN TO BITS!", "%s GOES TO PIECES!", "BONES EVERYWHERE! THAT WAS %s!"][rng.randi() % 3] % victim.r.name)


## A burst in a colour (theirs): sparks in its shades, a flash, a ring.
func _boom(at: Vector2, col: Color, n: int) -> void:
	for i in n:
		var c := col.lightened(rng.randf_range(0.0, 0.5)) if i % 4 != 0 else col.darkened(0.3)
		if i % 9 == 0:
			c = Color(1, 1, 0.9)
		sparks.append([at, Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(60, 320), rng.randf_range(0.4, 1.0), c, rng.randf_range(1.5, 3.5)])
	flashes.append([at, 0.0, col])


func _burst(m: Dictionary, at: Vector2) -> void:
	if m.burst:
		return
	m.burst = true
	for j in m.joints + m.seat:
		if is_instance_valid(j):
			j.queue_free()
	if is_instance_valid(m.lance):
		m.lance.apply_central_impulse(Vector2(rng.randf_range(-60, 60), -120))
	_pieces(m.r.body, m.torso, m.head, at, m.parts.slice(0, 4))


## Bursting apart, properly: the body comes to pieces. A skeleton: skull,
## spine, ribs, arm and leg bones, pelvis, feet. Armour: helm, chest plate,
## fauld, pauldrons, knee guards, gauntlets, sabatons. A zombie: giblets.
func _pieces(kind: String, torso: RigidBody2D, head: RigidBody2D, at: Vector2, old: Array) -> void:
	if not is_instance_valid(torso):
		return
	var c: Vector2 = torso.global_position
	var h: Vector2 = head.global_position if is_instance_valid(head) else c + Vector2(0, -14)
	var list := []  # [shape points, where, colour]
	match kind:
		"SKELETON":
			var bone := Color(0.9, 0.88, 0.8)
			list.append([PackedVector2Array([Vector2(-4.5, -4), Vector2(4.5, -4), Vector2(4.5, 2), Vector2(2, 4), Vector2(-2, 4), Vector2(-4.5, 2)]), h, bone])  # the skull
			for k in 2:
				list.append([Art.box_pts(3, 7), c + Vector2(0, -6 + k * 7), bone])  # the spine
			for k in 6:
				list.append([PackedVector2Array([Vector2(-4, -1), Vector2(4, 0), Vector2(4, 1.5), Vector2(-4, 0.5)]), c + Vector2((k % 2) * 4 - 2, -6 + (k / 2) * 3), bone])  # ribs
			for k in 2:
				list.append([Art.box_pts(2.5, 10), c + Vector2(4, -4 + k * 6), bone])  # arm bones
				list.append([Art.box_pts(3, 12), c + Vector2(-2 + k * 4, 12), bone])  # leg bones
				list.append([Art.box_pts(6, 2.5), c + Vector2(-2 + k * 4, 19), bone])  # feet
			list.append([PackedVector2Array([Vector2(-5, -2), Vector2(5, -2), Vector2(3, 3), Vector2(-3, 3)]), c + Vector2(0, 8), bone])  # the pelvis
		"ARMOUR":
			var steel := Color(0.6, 0.63, 0.7)
			list.append([Art.box_pts(9, 10), h, steel.lightened(0.1)])  # helm
			list.append([PackedVector2Array([Vector2(-5.5, -6), Vector2(5.5, -6), Vector2(4.5, 6), Vector2(-4.5, 6)]), c, steel])  # chest plate
			list.append([Art.box_pts(10, 4), c + Vector2(0, 8), steel.darkened(0.1)])  # fauld
			for k in 2:
				list.append([PackedVector2Array([Vector2(-3.5, 1), Vector2(-2.5, -2), Vector2(0, -3), Vector2(2.5, -2), Vector2(3.5, 1)]), c + Vector2(-5 + k * 10, -8), steel])  # pauldrons
				list.append([PackedVector2Array([Vector2(-2.5, -2), Vector2(2.5, -2), Vector2(2, 2), Vector2(-2, 2)]), c + Vector2(-2 + k * 4, 12), steel])  # knee guards
				list.append([Art.box_pts(4, 3), c + Vector2(5, -2 + k * 3), steel.darkened(0.2)])  # gauntlets
				list.append([Art.box_pts(7, 3), c + Vector2(-2 + k * 4, 19), steel.darkened(0.2)])  # sabatons
		_:  # a zombie: giblets
			list.append([Art.box_pts(8, 8), h, Color(0.5, 0.62, 0.42)])
			for k in 18:
				var r := rng.randf_range(1.5, 3.5)
				var blob := PackedVector2Array()
				for v in 5:
					blob.append(Vector2(cos(TAU * v / 5.0), sin(TAU * v / 5.0)) * r * rng.randf_range(0.7, 1.2))
				var gc: Color = [Color(0.45, 0.6, 0.35), Color(0.55, 0.15, 0.18), Color(0.8, 0.45, 0.5), Color(0.35, 0.45, 0.25)][k % 4]
				list.append([blob, c + Vector2(rng.randf_range(-5, 5), rng.randf_range(-10, 10)), gc])
			for k in 3:
				list.append([Art.box_pts(2.5, 8), c + Vector2(rng.randf_range(-4, 4), rng.randf_range(-6, 6)), Color(0.88, 0.86, 0.78)])
	var inherit: Vector2 = torso.linear_velocity * 0.5
	for p in old:  # (the whole ones go; the pieces fly)
		if is_instance_valid(p):
			p.queue_free()
	for item in list:
		var b := Part.new()
		b.pts = item[0]
		b.fill = item[2]
		b.edge = Color(0.05, 0.03, 0.06, 0.9)
		var cs := CollisionShape2D.new()
		var shp := ConvexPolygonShape2D.new()
		shp.set_point_cloud(item[0])
		cs.shape = shp
		b.add_child(cs)
		b.position = item[1]
		b.rotation = rng.randf() * TAU
		b.mass = 0.15
		b.collision_layer = 0
		b.collision_mask = G_BIT
		b.z_index = 2
		add_child(b)
		var away: Vector2 = (item[1] - at + Vector2(rng.randf_range(-4, 4), rng.randf_range(-8, 2))).normalized()
		b.linear_velocity = inherit + away * rng.randf_range(120, 360) + Vector2(0, -80)
		b.angular_velocity = rng.randf_range(-25, 25)
		bits.append(b)


## The camera: on the middle of them, pulled back to keep both in, closing
## in as they close.
func _place_camera(snap: bool) -> void:
	var xs: Array = [60.0, FIELD - 60.0]
	if event == "archery":
		xs = [SHOOT_X - 40.0, TARGET_X + 40.0]
	elif event == "duel":
		xs = [DUEL_X - 120.0, DUEL_X + 120.0]
		if fencers.size() == 2 and is_instance_valid(fencers[0].torso) and is_instance_valid(fencers[1].torso):
			xs = [minf(fencers[0].torso.global_position.x, fencers[1].torso.global_position.x) - 60.0, maxf(fencers[0].torso.global_position.x, fencers[1].torso.global_position.x) + 60.0]
	elif mounts.size() == 2 and is_instance_valid(mounts[0].chassis) and is_instance_valid(mounts[1].chassis):
		xs = [mounts[0].chassis.global_position.x, mounts[1].chassis.global_position.x]
	var mid: float = (xs[0] + xs[1]) * 0.5
	var need: float = absf(xs[0] - xs[1]) + 220.0
	var z: float = clampf(480.0 / need, 0.33, 1.7)
	var want_pos := Vector2(mid, GROUND - 120.0 / z * 0.55 + 10.0)
	if snap:
		cam.zoom = Vector2(z, z)
		cam.position = want_pos
	else:
		cam.zoom = cam.zoom.lerp(Vector2(z, z), 0.08)
		cam.position = cam.position.lerp(want_pos, 0.15)


func _process(dt: float) -> void:
	for s in sparks:
		s[0] += s[1] * dt
		s[1].y += 220.0 * dt
		s[1] *= exp(-1.5 * dt)
		s[2] -= dt
	sparks = sparks.filter(func(s): return s[2] > 0.0)
	for f in flashes:
		f[1] += dt
	flashes = flashes.filter(func(f): return f[1] < 0.5)
	inset_t = maxf(0.0, inset_t - dt)


# ── Taps ─────────────────────────────────────────────────────────────────────

func _input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch and not e.pressed):
		return
	var p: Vector2 = e.position
	if Rect2(4, 2, 44, 12).has_point(p):
		get_tree().change_scene_to_file("res://scenes/main.tscn")
		return
	match mode:
		"bet":
			for k in 2:
				if card_rect(k).has_point(p):
					pick = k if pick != k else -1
					return
			var st := stake_rects()
			var steps := [-10, -1, 1, 10]
			for k in st.size():
				if st[k].has_point(p):
					stake = coins if k == 4 else clampi(stake + steps[k], 0, coins)
					return
			if fight_rect().has_point(p):
				if pick >= 0 and stake > 0 and stake <= coins:
					coins -= stake
				else:
					pick = -1
				_start()
		"result":
			_next_bout()


func card_rect(k: int) -> Rect2:
	return Rect2(20 + k * 230, 40, 210, 92)


func stake_rects() -> Array:
	var out := []
	for k in 5:
		out.append(Rect2(150 + k * 38, 150, 34, 16))
	return out


func fight_rect() -> Rect2:
	return Rect2(165, 180, 150, 24)


# ── Drawing ──────────────────────────────────────────────────────────────────

func font() -> Font:
	if _font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Roboto", "Segoe UI", "Arial", "sans-serif"])
		sf.font_weight = 700
		_font = sf
	return _font


func txt(ci: CanvasItem, at: Vector2, s: String, col: Color, size := 8) -> void:
	ci.draw_string_outline(font(), at + Vector2(0, size * 0.75), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(0, 0, 0, 0.75))
	ci.draw_string(font(), at + Vector2(0, size * 0.75), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func mid_txt(ci: CanvasItem, x: float, y: float, s: String, col: Color, size := 8) -> void:
	txt(ci, Vector2(x - font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5, y), s, col, size)


func _draw_sky(ci: CanvasItem) -> void:
	for k in 6:
		ci.draw_rect(Rect2(0, k * 45, 480, 46), Color(0.08, 0.05, 0.14).lerp(Color(0.25, 0.12, 0.28), k / 6.0))
	ci.draw_circle(Vector2(380, 60), 26, Color(0.92, 0.9, 0.78))
	ci.draw_circle(Vector2(372, 54), 6, Color(0.82, 0.8, 0.68))
	for i in 30:  # stars
		ci.draw_rect(Rect2(fmod(i * 97.0, 480.0), fmod(i * 53.0, 120.0), 1, 1), Color(1, 1, 1, 0.6))


func _draw_world(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(-2000, GROUND, FIELD + 4000, 400), Color(0.16, 0.13, 0.12))
	ci.draw_rect(Rect2(-2000, GROUND, FIELD + 4000, 3), Color(0.3, 0.45, 0.3))
	for x in range(-1200, int(FIELD) + 1200, 70):  # gravestones and an iron fence behind
		ci.draw_rect(Rect2(x + 20, GROUND - 26, 14, 26), Color(0.32, 0.3, 0.35))
		ci.draw_circle(Vector2(x + 27, GROUND - 26), 7, Color(0.32, 0.3, 0.35))
	for x in range(-1200, int(FIELD) + 1200, 12):
		ci.draw_rect(Rect2(x, GROUND - 46, 2, 46), Color(0.1, 0.08, 0.12))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 2, GROUND - 46), Vector2(x + 4, GROUND - 46), Vector2(x + 1, GROUND - 52)]), Color(0.1, 0.08, 0.12))
	ci.draw_rect(Rect2(-1200, GROUND - 40, FIELD + 2400, 2), Color(0.1, 0.08, 0.12))
	var now := Time.get_ticks_msec() / 1000.0
	for i in 18:  # fog
		var fx := fmod(i * 140.0 + now * 12.0, FIELD + 600.0) - 300.0
		ci.draw_circle(Vector2(fx, GROUND - 6), 40, Color(0.5, 0.75, 0.55, 0.06))


func _draw_fx(ci: CanvasItem) -> void:
	for f in flashes:
		var r: float = 10.0 + f[1] * 160.0
		var fc: Color = f[2] if f.size() > 2 else Color(1.0, 0.9, 0.5)
		ci.draw_circle(f[0], r, Color(fc.lightened(0.5), maxf(0.0, 0.5 - f[1])))
		ci.draw_arc(f[0], r * 1.2, 0.0, TAU, 32, Color(fc, maxf(0.0, 0.8 - f[1] * 1.6)), 3.0)
	for m in mounts:  # the reins: from the rider's free hand to the iron horse's mouth
		if not m.burst and is_instance_valid(m.torso) and is_instance_valid(m.chassis):
			var hand: Vector2 = m.torso.to_global(Vector2(5 * m.dir, 0))
			var mouth: Vector2 = m.chassis.to_global(Vector2(33 * m.dir, -27))
			var midp := (hand + mouth) * 0.5 + Vector2(0, 4)
			ci.draw_polyline(PackedVector2Array([hand, midp, mouth]), Color(0.35, 0.2, 0.1), 1.2)
	for s in sparks:
		ci.draw_circle(s[0], s[4], Color(s[3], clampf(s[2] * 1.5, 0.0, 1.0)))
	for m in mounts:  # rocket flames
		if m.r.steed == "ROCKET" and is_instance_valid(m.chassis) and mode == "ride" and after == 0.0:
			var back: Vector2 = m.chassis.to_global(Vector2(-22 * m.dir, 0))
			var fl := 10.0 + sin(Time.get_ticks_msec() / 30.0) * 4.0
			ci.draw_colored_polygon(PackedVector2Array([back + Vector2(0, -4), back + Vector2(-fl * m.dir, 0), back + Vector2(0, 4)]), Color(1.0, 0.6, 0.2, 0.9))


func _draw_hud(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 480, 14), Color(0.05, 0.03, 0.07, 0.92))
	txt(ci, Vector2(6, 2), "< BACK", Color(0.9, 0.85, 0.95))
	mid_txt(ci, 240, 2, "DREAD JOUST", Color(0.5, 1.0, 0.6))
	var m := "%d SOULS" % coins
	txt(ci, Vector2(474 - font().get_string_size(m, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x, 2), m, Color(1.0, 0.85, 0.5))
	if mode == "bet":
		mid_txt(ci, 240, 20, EVENT_NAMES[event] + "  -  TAP ONE TO BACK THEM", Color(0.85, 0.8, 0.95))
		for k in 2:
			var r: Dictionary = riders[bout[k]]
			var rc := card_rect(k)
			var on := pick == k
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.2, 0.12, 0.24, 0.92) if not on else Color(0.3, 0.45, 0.3, 0.95)
			sb.border_color = Color(0.5, 1.0, 0.6) if on else Color(0.45, 0.35, 0.5)
			sb.set_border_width_all(2 if on else 1)
			sb.set_corner_radius_all(6)
			ci.draw_style_box(sb, rc)
			txt(ci, rc.position + Vector2(8, 6), r.name, Color(1, 1, 1), 9)
			txt(ci, rc.position + Vector2(8, 22), "A %s ON %s" % [r.body, {"WHEELS": "IRON WHEELS", "TREADS": "TREADS", "ROCKET": "A ROCKET SLED"}[r.steed]], Color(0.8, 0.75, 0.85))
			txt(ci, rc.position + Vector2(8, 36), "%d WINS IN %d BOUTS" % [r.w, r.n], Color(0.7, 0.68, 0.75))
			ci.draw_circle(rc.position + Vector2(rc.size.x - 16, 16), 6, tip_col(r))  # their colour
			txt(ci, rc.position + Vector2(8, 60), "x%.1f" % odds[k], Color(1.0, 0.85, 0.5), 16)
		txt(ci, Vector2(60, 152), "STAKE %d" % stake, Color(0.9, 0.9, 0.95))
		var st := stake_rects()
		for k in st.size():
			ci.draw_rect(st[k], Color(0.3, 0.2, 0.35))
			mid_txt(ci, st[k].get_center().x, st[k].position.y + 4, ["-10", "-1", "+1", "+10", "ALL"][k], Color(1, 1, 1))
		ci.draw_rect(fight_rect(), Color(0.3, 0.6, 0.35))
		mid_txt(ci, 240, 187, "BET AND RIDE" if pick >= 0 else "JUST WATCH", Color(1, 1, 1), 10)
	else:
		if event != "joust":  # the scores
			var sc: Array = arch.get("scores", [0, 0]) if event == "archery" else duel_touches
			for k in 2:
				txt(ci, Vector2(10, 20 + k * 12), "%s  %d" % [riders[bout[k]].name, sc[k]], tip_col(riders[bout[k]]))
		if event == "joust" and inset_t > 0.0 and mounts.size() == 2:  # the close-up from the front: where each lance went
			var box := Rect2(298, 18, 176, 74)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.06, 0.04, 0.08, 0.9)
			sb.border_color = Color(0.6, 0.55, 0.7)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(5)
			ci.draw_style_box(sb, box)
			for k in 2:
				var mm: Dictionary = mounts[k]
				var target: Dictionary = mounts[1 - k]
				var cx := box.position.x + 44.0 + k * 88.0
				var cy := box.position.y + 34.0
				ci.draw_circle(Vector2(cx, cy - 16), 5, Color(0.7, 0.68, 0.72))  # the one they're aiming at, face on
				ci.draw_rect(Rect2(cx - 8, cy - 10, 16, 20), Color(0.5, 0.48, 0.55))
				ci.draw_rect(Rect2(cx - 14, cy - 10, 6, 6), Color(0.45, 0.43, 0.5))
				ci.draw_rect(Rect2(cx + 8, cy - 10, 6, 6), Color(0.45, 0.43, 0.5))
				var tip: Vector2 = Vector2(cx + clampf(mm.lat, -1.8, 1.8) * 12.0, cy + clampf(mm.err * 0.5, -18.0, 14.0))
				ci.draw_circle(tip, 3.5, tip_col(mm.r))
				ci.draw_arc(tip, 5.0, 0.0, TAU, 12, Color(1, 1, 1, 0.7), 1.0)
				var word: String = "WIDE LEFT" if mm.lat < -0.9 else ("WIDE RIGHT" if mm.lat > 0.9 else ("GLANCE" if mm.glanced else ("HIT!" if mm.hit else "...")))
				mid_txt(ci, cx, box.end.y - 13, word, tip_col(mm.r))
		var y := 230.0
		for i in lines.size():
			txt(ci, Vector2(10, y + i * 12), lines[i], Color(1.0, 0.9, 0.6) if i == lines.size() - 1 else Color(0.75, 0.7, 0.8))
	if mode == "result":
		var s := "YOUR BET: " + (("WON %d SOULS!" % payout) if payout > 0 else ("LOST" if pick >= 0 else "NONE"))
		mid_txt(ci, 240, 100, riders[bout[winner]].name + " WINS!", Color(0.5, 1.0, 0.6), 14)
		mid_txt(ci, 240, 122, s, Color(1.0, 0.85, 0.5), 10)
		mid_txt(ci, 240, 142, "TAP FOR THE NEXT BOUT", Color(0.8, 0.8, 0.85))


func _save() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"riders": riders, "coins": coins}))


func _load() -> bool:
	if DisplayServer.get_name() == "headless" or load("res://scripts/main.gd").test_mode or not FileAccess.file_exists(SAVE):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if typeof(d) != TYPE_DICTIONARY:
		return false
	riders = d.riders
	coins = int(d.coins)
	return true


# ── Archery ──────────────────────────────────────────────────────────────────
## Each shoots three arrows (turn about) at a target down the range - real
## arrows, flying and dropping; where it sticks scores (the gold, 10; then 8,
## 6, 4, 2; the ground, nothing). Most wins; level, one more each.

const SHOOT_X := 200.0
const TARGET_X := 820.0
const TARGET_Y := GROUND - 52.0
const ARROW_V := 950.0

var arch := {}
var arrows: Array = []


func _start_archery() -> void:
	_clear()
	arch = {"shooter": 0, "shots": [0, 0], "scores": [0, 0], "wait": 0.8, "flying": null}
	var target := StaticBody2D.new()
	var cs := CollisionShape2D.new()
	var shp := RectangleShape2D.new()
	shp.size = Vector2(6, 80)
	cs.shape = shp
	target.position = Vector2(TARGET_X, TARGET_Y)
	target.collision_layer = 64
	target.add_child(cs)
	add_child(target)
	bits.append(target)
	var face := Painter.new()
	face.z_index = -1
	face.paint = func(ci: CanvasItem):
		ci.draw_rect(Rect2(TARGET_X - 2, TARGET_Y, 4, GROUND - TARGET_Y), Color(0.3, 0.22, 0.15))
		for k in range(5, 0, -1):  # the rings
			ci.draw_circle(Vector2(TARGET_X, TARGET_Y), k * 7.0, [Color(0.95, 0.8, 0.2), Color(0.85, 0.2, 0.2), Color(0.2, 0.4, 0.85), Color(0.1, 0.1, 0.12), Color(0.9, 0.9, 0.88)][k - 1])
		for k in 2:  # the two of them at the line (the one shooting in front)
			var who: int = (int(arch.shooter) + k) % 2
			var x: float = SHOOT_X - k * 46.0
			_draw_archer(ci, Vector2(x, GROUND), riders[bout[who]], k == 0)
	add_child(face)
	bits.append(face)
	say("TO THE BUTTS!")
	_place_camera(true)


func _draw_archer(ci: CanvasItem, at: Vector2, r: Dictionary, shooting: bool) -> void:
	var col: Color = {"SKELETON": Color(0.88, 0.86, 0.78), "ARMOUR": Color(0.55, 0.58, 0.64)}.get(r.body, Color(0.42, 0.55, 0.35))
	ci.draw_line(at + Vector2(-3, 0), at + Vector2(-2, -16), col.darkened(0.2), 3.0)
	ci.draw_line(at + Vector2(3, 0), at + Vector2(2, -16), col.darkened(0.2), 3.0)
	ci.draw_rect(Rect2(at + Vector2(-5, -34), Vector2(10, 18)), col)
	ci.draw_rect(Rect2(at + Vector2(-4.5, -44), Vector2(9, 9)), col.lightened(0.1))
	ci.draw_circle(at + Vector2(2, -40), 1.3, tip_col(r))
	if shooting:
		ci.draw_line(at + Vector2(3, -30), at + Vector2(14, -30), col, 2.0)  # the arm out
		ci.draw_arc(at + Vector2(14, -30), 13.0, -1.3, 1.3, 10, Color(0.4, 0.25, 0.12), 2.0)  # the bow


func _archery_step(dt: float) -> void:
	_place_camera(false)
	if mode != "ride":
		return
	var flying = arch.flying
	if flying != null and is_instance_valid(flying):
		if not flying.freeze:  # (it flies point first)
			flying.rotation = flying.linear_velocity.angle()
		if flying.global_position.y > GROUND + 4.0 and not flying.freeze:
			_arrow_landed(flying, -1)
		return
	arch.wait -= dt
	if arch.wait > 0.0:
		return
	var s: int = arch.shooter
	if arch.shots[0] >= 3 and arch.shots[1] >= 3:
		if arch.scores[0] != arch.scores[1]:
			_finish(0 if arch.scores[0] > arch.scores[1] else 1)
			return
		say("LEVEL! ONE MORE ARROW EACH!")
		arch.shots = [2, 2]
	_shoot(s)


func _shoot(s: int) -> void:
	var r: Dictionary = riders[bout[s]]
	var from := Vector2(SHOOT_X + 14.0, GROUND - 30.0)
	var g := 980.0
	var dx := TARGET_X - from.x
	var up := from.y - TARGET_Y  # (how far up the gold is from the bow)
	var v := ARROW_V * rng.randf_range(0.985, 1.015)
	var root := v * v * v * v - g * (g * dx * dx - 2.0 * up * v * v)
	var ang := atan2(v * v - sqrt(maxf(0.0, root)), g * dx)
	ang += rng.randfn(0.0, 0.004 + (1.0 - r.aim) * 0.03)
	var a := Part.new()
	a.pts = PackedVector2Array([Vector2(-12, -1), Vector2(10, -1), Vector2(13, 0), Vector2(10, 1), Vector2(-12, 1)])
	a.fill = Color(0.6, 0.45, 0.3)
	a.edge = Color(0, 0, 0, 0)
	var tc := tip_col(r)
	a.paint = func(ci: CanvasItem):
		ci.draw_rect(Rect2(-13, -2, 5, 4), tc)  # the fletching, their colour
	var cs := CollisionShape2D.new()
	var shp := RectangleShape2D.new()
	shp.size = Vector2(24, 2)
	cs.shape = shp
	a.add_child(cs)
	a.position = from
	a.mass = 0.1
	a.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	a.linear_damp = 0.0  # (no drag: the arrow flies true)
	a.collision_layer = 0
	a.collision_mask = 64 | G_BIT
	a.contact_monitor = true
	a.max_contacts_reported = 2
	add_child(a)
	a.linear_velocity = Vector2(cos(ang), -sin(ang)) * v
	a.rotation = a.linear_velocity.angle()
	a.body_entered.connect(func(body): _arrow_landed(a, 1 if body.collision_layer == 64 else -1))
	bits.append(a)
	arch.flying = a
	arch.shots[s] += 1


func _arrow_landed(a: RigidBody2D, hit: int) -> void:
	if a.freeze:
		return
	a.set_deferred("freeze", true)
	a.set_deferred("linear_velocity", Vector2.ZERO)
	var s: int = arch.shooter
	var r: Dictionary = riders[bout[s]]
	var pts := 0
	if hit > 0:
		var off := absf(a.to_global(Vector2(13, 0)).y - TARGET_Y)
		pts = maxi(0, 10 - 2 * int(off / 7.0)) if off <= 35.0 else 0
	arch.scores[s] += pts
	if pts > 0:
		_boom(a.to_global(Vector2(13, 0)), tip_col(r), 10 + pts * 2)
	say((["THE GOLD! 10 FOR %s!", "BULLSEYE, %s!"][rng.randi() % 2] % r.name) if pts == 10 else
		(("%s SCORES %d." % [r.name, pts]) if pts > 0 else ["%s MISSES THE TARGET.", "%s HITS THE DIRT. NOTHING."][rng.randi() % 2] % r.name))
	arch.flying = null
	arch.shooter = 1 - s
	arch.wait = 1.1


# ── The duel: rapiers ────────────────────────────────────────────────────────
## Two of them on foot (the dead don't walk well - something unholy holds them
## up and pushes them about), rapier in hand: they edge in, lunge, fall back.
## The blades are real - they clash, they parry. A blade's tip into the other
## one: a touch (a burst of their colour). Three touches wins - and the last
## one bursts the loser apart.

const DUEL_X := 700.0
var fencers: Array = []
var duel_touches := [0, 0]
var duel_t := 0.0


func _start_duel() -> void:
	_clear()
	duel_touches = [0, 0]
	duel_t = 0.0
	fencers = [_fencer(riders[bout[0]], 1, DUEL_X - 90.0, 0), _fencer(riders[bout[1]], -1, DUEL_X + 90.0, 1)]
	say("EN GARDE!")
	_place_camera(true)


func _fencer(r: Dictionary, dir: int, x: float, side: int) -> Dictionary:
	var node := Node2D.new()
	add_child(node)
	var me := 2 if side == 0 else 4
	var them := 4 if side == 0 else 2
	var blade_me := 8 if side == 0 else 16
	var blade_them := 16 if side == 0 else 8
	var col: Color = {"SKELETON": Color(0.88, 0.86, 0.78), "ARMOUR": Color(0.55, 0.58, 0.64)}.get(r.body, Color(0.42, 0.55, 0.35))
	var f := {"node": node, "r": r, "dir": dir, "side": side, "state": "advance", "timer": rng.randf_range(0.3, 1.0), "cool": 0.0, "burst": false}
	var hip := Vector2(x, GROUND - 26)
	var torso := _body(node, _flip(Art.box_pts(10, 20), dir), hip + Vector2(0, -10), 2.0, me, G_BIT | them | blade_them, col)
	var head := _body(node, _flip(Art.box_pts(9, 9), dir), hip + Vector2(0, -25), 0.6, me, G_BIT | them | blade_them, col.lightened(0.1))
	var tc := tip_col(r)
	head.paint = func(ci: CanvasItem):
		ci.draw_circle(Vector2(2 * dir, -1), 1.3, tc)
	var legs := []
	for k in 2:
		legs.append(_body(node, _flip(Art.box_pts(4, 24), dir), hip + Vector2((k * 6 - 3) * dir, 12), 0.6, 0, G_BIT, col.darkened(0.2 + k * 0.1)))
	var arm := _body(node, _flip(PackedVector2Array([Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(12, 3), Vector2(11, 5)]), dir), hip + Vector2(2 * dir, -17), 0.4, me, G_BIT, col.darkened(0.1))
	var grip := hip + Vector2(14 * dir, -13)
	var blade := _body(node, _flip(PackedVector2Array([Vector2(-4, -1.5), Vector2(52, -0.6), Vector2(54, 0), Vector2(52, 0.6), Vector2(-4, 1.5)]), dir), grip, 0.4, blade_me, them | blade_them, Color(0.8, 0.82, 0.88))
	blade.center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	blade.center_of_mass = Vector2.ZERO
	blade.paint = func(ci: CanvasItem):
		ci.draw_circle(Vector2(54 * dir, 0), 1.8, tc)
		ci.draw_line(Vector2(0, -4), Vector2(0, 4), Color(0.6, 0.5, 0.2), 2.0)  # the guard
	blade.contact_monitor = true
	blade.max_contacts_reported = 4
	blade.body_entered.connect(_blade_hit.bind(f))
	f.torso = torso
	f.head = head
	f.legs = legs
	f.arm = arm
	f.blade = blade
	f.parts = [torso, head, arm, blade] + legs
	for p in [torso, head]:
		p.set_meta("fencer_of", f)
	f.joints = [_pin(node, torso, head, hip + Vector2(0, -20)), _pin(node, torso, legs[0], hip), _pin(node, torso, legs[1], hip),
		_pin(node, torso, arm, hip + Vector2(2 * dir, -17)), _pin(node, arm, blade, grip)]
	f.err = rng.randfn(0.0, 2.0 + (1.0 - r.blade) * 9.0)
	return f


func _duel_step(dt: float) -> void:
	if fencers.size() < 2:
		return
	duel_t += dt
	for i in 2:
		var f: Dictionary = fencers[i]
		if f.burst or not is_instance_valid(f.torso):
			continue
		var o: Dictionary = fencers[1 - i]
		var tor: RigidBody2D = f.torso
		# held up and upright by whatever unholy thing moves them
		var h: float = GROUND - tor.global_position.y
		tor.apply_central_force(Vector2(0, -((36.0 - h) * 900.0 + tor.linear_velocity.y * 90.0 + 4.6 * 980.0)))
		tor.apply_torque(-wrapf(tor.rotation, -PI, PI) * 60000.0 - tor.angular_velocity * 3000.0)
		_muscle(f.head, tor, 0.0, 9000.0, 300.0)
		for k in 2:
			_muscle(f.legs[k], tor, sin(duel_t * 6.0 + k * PI) * 0.25 * (1.0 if f.state != "guard" else 0.2), 6000.0, 200.0)
		_muscle(f.arm, tor, 0.0, 9000.0, 250.0)
		# the blade at the other one (a lunge: straight at them)
		var want := 0.0
		if not o.burst and is_instance_valid(o.torso):
			var to: Vector2 = o.torso.global_position + Vector2(0, f.err) - f.blade.global_position
			want = wrapf(clampf(wrapf(to.angle() - (0.0 if f.dir > 0 else PI), -PI, PI), -0.5, 0.5) - tor.rotation, -PI, PI)
		_muscle(f.blade, tor, want, 12000.0, 300.0)
		# edge in, lunge, fall back
		f.timer -= dt
		f.cool = maxf(0.0, f.cool - dt)
		var dist: float = absf(o.torso.global_position.x - tor.global_position.x) if is_instance_valid(o.torso) else 999.0
		var skill: float = f.r.blade
		match f.state:
			"advance":
				if dist > 80.0:
					tor.apply_central_force(Vector2(f.dir * 1400.0, 0))
				elif f.timer <= 0.0:
					f.state = "lunge"
					f.timer = 0.35
					tor.apply_central_impulse(Vector2(f.dir * (420.0 + 200.0 * skill), -60.0))
			"lunge":
				if f.timer <= 0.0:
					f.state = "back"
					f.timer = rng.randf_range(0.4, 0.9)
			"back":
				tor.apply_central_force(Vector2(-f.dir * 1600.0, 0))
				if f.timer <= 0.0:
					f.state = "advance"
					f.timer = rng.randf_range(0.2, 1.2) * (1.4 - skill)
		tor.apply_central_force(Vector2(-tor.linear_velocity.x * 6.0, 0))
	if mode == "ride":
		if duel_t > 40.0 and after == 0.0:
			var w := 0 if duel_touches[0] > duel_touches[1] else (1 if duel_touches[1] > duel_touches[0] else rng.randi() % 2)
			say("TIME! THE JUDGES (DEAD) GIVE IT TO %s." % riders[bout[w]].name)
			_finish(w)
		if after > 0.0:
			after += dt
			if after > 2.0:
				_finish(0 if duel_touches[0] >= 3 else 1)
	_place_camera(false)


func _blade_hit(body: Node, f: Dictionary) -> void:
	if mode != "ride" or f.burst or f.cool > 0.0 or after > 0.0 or not body.has_meta("fencer_of"):
		return
	var o: Dictionary = body.get_meta("fencer_of")
	if o == f or o.burst:
		return
	var rel: float = (f.blade.linear_velocity - (body as RigidBody2D).linear_velocity).length()
	if rel < 45.0:
		return
	f.cool = 0.9
	var k: int = f.side
	duel_touches[k] += 1
	var at: Vector2 = f.blade.to_global(Vector2(54 * f.dir, 0))
	(body as RigidBody2D).apply_central_impulse(Vector2(f.dir * 220.0, -40.0))
	if duel_touches[k] >= 3:
		_boom.call_deferred(at, tip_col(f.r), 40)
		_burst_fencer.call_deferred(o, at)
		say("THE LAST TOUCH! %s BURSTS APART!" % o.r.name)
		after = 0.001
	else:
		_boom.call_deferred(at, tip_col(f.r), 14)
		say(["TOUCH! %s!", "%s GETS ONE IN!", "A HIT FOR %s!"][rng.randi() % 3] % f.r.name)


func _burst_fencer(f: Dictionary, at: Vector2) -> void:
	f.burst = true
	for j in f.joints:
		if is_instance_valid(j):
			j.queue_free()
	if is_instance_valid(f.blade):
		f.blade.apply_central_impulse(Vector2(rng.randf_range(-60, 60), -100))
	_pieces(f.r.body, f.torso, f.head, at, [f.torso, f.head, f.arm] + f.legs)
