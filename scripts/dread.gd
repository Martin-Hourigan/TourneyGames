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
			"speed": rng.randf_range(0.4, 1.0), "aim": rng.randf_range(0.3, 0.95), "grit": rng.randf_range(0.4, 1.0), "w": 0, "n": 0})
	coins = 1000000 if load("res://scripts/main.gd").test_mode else 100


func _next_bout() -> void:
	var a := rng.randi() % riders.size()
	var b := (a + 1 + rng.randi() % (riders.size() - 1)) % riders.size()
	bout = [a, b]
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

func _start() -> void:
	mode = "ride"
	pass_n = 0
	lines = []
	_start_pass()


func _start_pass() -> void:
	_clear()
	pass_n += 1
	t = 0.0
	after = 0.0
	mounts = [_mount(riders[bout[0]], 1, 60.0, 0), _mount(riders[bout[1]], -1, FIELD - 60.0, 1)]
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
		ci.draw_circle(Vector2(76 * dir, 0), 1.8, Color(0.5, 1.0, 0.6))  # a witch-light on the tip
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
	if mode == "bet" or mounts.is_empty():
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
		_muscle(m.torso, ch, 0.0, 40000.0, 1500.0)
		_muscle(m.head, m.torso, 0.0, 8000.0, 250.0)
		_muscle(m.leg, m.torso, 0.0, 20000.0, 600.0)
		_muscle(m.arm, m.torso, 0.0, 15000.0, 400.0)
		var other: Dictionary = mounts[1 - i]
		var want := 0.0
		if is_instance_valid(m.lance) and not other.burst and is_instance_valid(other.torso):
			var to: Vector2 = other.torso.global_position + Vector2(0, m.err) - m.lance.global_position
			var ang: float = clampf(wrapf(to.angle() - (0.0 if m.dir > 0 else PI), -PI, PI), -0.3, 0.3)
			want = wrapf(ang - m.torso.rotation, -PI, PI)
		if is_instance_valid(m.lance):
			_muscle(m.lance, m.torso, want, 30000.0, 900.0)
	# the pass: they've gone by each other / someone's in bits / it's dragging on
	if mode == "ride":
		var a: Dictionary = mounts[0]
		var b: Dictionary = mounts[1]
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
	var at: Vector2 = (hit as Node2D).global_position
	_explode.call_deferred(at, victim, m)


func _explode(at: Vector2, victim: Dictionary, m: Dictionary) -> void:
	for i in 40:  # fire and witch-light
		var c := Color(1.0, rng.randf_range(0.4, 0.9), 0.2) if i % 3 != 0 else Color(0.45, 1.0, 0.55)
		sparks.append([at, Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(60, 320), rng.randf_range(0.4, 1.0), c, rng.randf_range(1.5, 3.5)])
	flashes.append([at, 0.0])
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


func _burst(m: Dictionary, at: Vector2) -> void:
	if m.burst:
		return
	m.burst = true
	for j in m.joints + m.seat:
		if is_instance_valid(j):
			j.queue_free()
	for p in m.parts:
		if is_instance_valid(p):
			var d: Vector2 = (p as Node2D).global_position - at + Vector2(rng.randf_range(-3, 3), -6)
			(p as RigidBody2D).apply_central_impulse(d.normalized() * rng.randf_range(160, 320) * (p as RigidBody2D).mass)
			(p as RigidBody2D).angular_velocity = rng.randf_range(-25, 25)


## The camera: on the middle of them, pulled back to keep both in, closing
## in as they close.
func _place_camera(snap: bool) -> void:
	var xs: Array = [60.0, FIELD - 60.0]
	if mounts.size() == 2 and is_instance_valid(mounts[0].chassis) and is_instance_valid(mounts[1].chassis):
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
		ci.draw_circle(f[0], r, Color(1.0, 0.9, 0.5, maxf(0.0, 0.5 - f[1])))
		ci.draw_arc(f[0], r * 1.2, 0.0, TAU, 32, Color(0.5, 1.0, 0.6, maxf(0.0, 0.8 - f[1] * 1.6)), 3.0)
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
		mid_txt(ci, 240, 20, "THE NEXT BOUT - TAP A RIDER TO BACK THEM", Color(0.85, 0.8, 0.95))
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
			txt(ci, rc.position + Vector2(8, 60), "x%.1f" % odds[k], Color(1.0, 0.85, 0.5), 16)
		txt(ci, Vector2(60, 152), "STAKE %d" % stake, Color(0.9, 0.9, 0.95))
		var st := stake_rects()
		for k in st.size():
			ci.draw_rect(st[k], Color(0.3, 0.2, 0.35))
			mid_txt(ci, st[k].get_center().x, st[k].position.y + 4, ["-10", "-1", "+1", "+10", "ALL"][k], Color(1, 1, 1))
		ci.draw_rect(fight_rect(), Color(0.3, 0.6, 0.35))
		mid_txt(ci, 240, 187, "BET AND RIDE" if pick >= 0 else "JUST WATCH", Color(1, 1, 1), 10)
	else:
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
