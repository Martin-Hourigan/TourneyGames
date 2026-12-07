extends Control
## TOURNEY GAMES: a betting game about a ridiculous medieval tournament. You're
## a commoner with a few pennies (your wage each morning), walking about the
## tournament ground (tap where to go): THE LISTS (jousting), THE RING
## (running at the ring), THE QUINTAIN; the HERALD has the day's order of
## contests; the ROLL OF ARMS everyone's record; YOUR TENT is where you
## sleep (a new day). Walk to where the next contest is: bet on it with the
## bookmaker there, or just watch. Each plays out side-on, with a commentator.

const Knights = preload("res://scripts/knights.gd")
const Events = preload("res://scripts/events.gd")
const Update = preload("res://scripts/update.gd")
const SAVE := "user://tourney.json"
const TEST_SAVE := "user://tourney_test.json"
const SETTINGS := "user://settings.cfg"
const SIZES := {1: 8, 2: 12, 3: 18, 4: 26}
const W := 480.0
const H := 270.0
const VENUE_OF := {"joust": "lists", "ring": "ring", "quintain": "quintain"}

## The ground, seen from above: where each place is, and where you stand to use it.
const PLACES := {
	"lists": {"rect": Rect2(14, 30, 214, 78), "at": Vector2(121, 118), "name": "THE LISTS"},
	"ring": {"rect": Rect2(244, 30, 100, 70), "at": Vector2(294, 112), "name": "THE RING"},
	"quintain": {"rect": Rect2(362, 30, 104, 70), "at": Vector2(414, 112), "name": "THE QUINTAIN"},
	"herald": {"rect": Rect2(148, 146, 60, 42), "at": Vector2(178, 198), "name": "HERALD"},
	"roll": {"rect": Rect2(236, 146, 66, 42), "at": Vector2(269, 198), "name": "ROLL OF ARMS"},
	"tent": {"rect": Rect2(398, 160, 64, 54), "at": Vector2(430, 222), "name": "YOUR TENT"},
}
const FOLK_LINES := ["I BET ON THE HORSE ONCE. NOT THE KNIGHT. THE HORSE.", "NEVER BACK A NERVOUS ONE.",
	"SIR CUTHBERT OWES ME A CABBAGE.", "THE QUINTAIN GOT MY UNCLE. TWICE.", "I'VE SEEN A RING SPEARED. ONCE.",
	"THE ONES WHO WAVE TO THE CROWD NEVER WIN.", "HAVE YOU SEEN MY GOOSE?", "THE PIES HERE ARE MOSTLY GRAVEL."]

static var test_mode := false  # testing mode: a fortune, every contest open, its own save

var rng := RandomNumberGenerator.new()
var roster: Array = []
var coins := 0
var day := 1
var card: Array = []
var mode := "title"  # title, ground, venue, herald, roll, tent, watch, result, morning
# the ground
var me := Vector2(430, 222)
var walk_to := Vector2(430, 222)
var going := ""
var step_t := 0.0
var folk: Array = []  # {p, to, wait, color, line, say_t}
var page := 0
# betting
var at_venue := ""
var cur := -1  # the contest (its place on the card) being bet on / watched
var pick := -1
var stake := 10
var bet := {}  # {slot, stake, odds}
var odds: Array = []
var payout := 0
# watching
var res := {}
var ri := 0  # the run
var rt := 0.0  # time into it
var hit_done := false
var fast := false
var lines: Array = []
var parts: Array = []  # [p, v, life, colour, size]
var bodies: Array = []  # knights off their horses: {p, v, a, av, k, s, ground, rest}
var ring_state := {}  # the ring: {mode (hang, speared, swing), swing, sv, p}
var arm := {}  # the quintain's arm: {phi, w}
var cheer := 0.0
var end_wait := 0.0
var pops: Array = []  # [text, p, life]
# updates (phones)
var http: HTTPRequest
var download: HTTPRequest
var update_state := ""
var update_tag := ""
var update_url := ""
var update_page := ""
var update_asked := false
var update_note := 0.0
var _font: Font


func _ready() -> void:
	rng.randomize()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_load_settings()
	for k in 5:
		folk.append({"p": Vector2(rng.randf_range(40, 380), rng.randf_range(124, 220)), "to": Vector2.ZERO, "wait": rng.randf() * 3.0,
			"color": Color.from_hsv(rng.randf(), 0.35, rng.randf_range(0.45, 0.75)), "line": "", "say_t": 0.0})
	if FileAccess.file_exists(Update.APK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Update.APK))
	if OS.has_feature("mobile"):
		_check_update()
	var args := OS.get_cmdline_args()
	for ev in Knights.EVENTS:  # (screenshots: straight into a contest)
		if ("--watch-" + ev) in args:
			start_game()
			for i in card.size():
				if card[i].event == ev:
					cur = i
					break
			just_watch()


## PLAY: your game (or the testing one) where you left it.
func start_game() -> void:
	if not _load():
		new_game()
	mode = "ground"
	walk_to = me
	going = ""


func new_game() -> void:
	roster = Knights.make(rng)
	Knights.new_moods(roster, rng)
	coins = Knights.TEST_MONEY if test_mode else Knights.START
	day = 1
	card = Knights.card(rng)
	me = PLACES.tent.at
	_save()


## The next contest on the card (-1: none left today).
func next_contest() -> int:
	for i in card.size():
		if not card[i].done:
			return i
	return -1


## What's on at a venue now: the next contest if it's there (testing mode: the
## next one there, whatever the order). -1: nothing.
func contest_at(venue: String) -> int:
	if test_mode:
		for i in card.size():
			if not card[i].done and VENUE_OF[card[i].event] == venue:
				return i
		return -1
	var n := next_contest()
	return n if n >= 0 and VENUE_OF[card[n].event] == venue else -1


func ks_of(i: int) -> Array:
	return card[i].knights.map(func(x): return roster[x])


# ── Each frame ───────────────────────────────────────────────────────────────

func _process(dt: float) -> void:
	update_note -= dt
	cheer = maxf(0.0, cheer - dt)
	end_wait = maxf(0.0, end_wait - dt)
	if mode == "ground":
		_walk(dt)
		_folk(dt)
	if mode == "watch":
		for k in (3 if fast else 1):
			step_watch(dt)
	elif mode == "result":
		_fx(dt)
	queue_redraw()


func _walk(dt: float) -> void:
	var d := walk_to - me
	if d.length() > 1.0:
		me += d.normalized() * minf(d.length(), 110.0 * dt)
		step_t += dt
	elif going != "":
		var g := going
		going = ""
		arrive(g)


func _folk(dt: float) -> void:
	for f in folk:
		f.say_t = maxf(0.0, f.say_t - dt)
		f.wait -= dt
		if f.wait <= 0.0:
			f.wait = rng.randf_range(2.0, 6.0)
			f.to = Vector2(rng.randf_range(30, 390), rng.randf_range(124, 222))
		if f.to != Vector2.ZERO:
			var d: Vector2 = f.to - f.p
			if d.length() > 1.0:
				f.p += d.normalized() * minf(d.length(), 22.0 * dt)


# ── Taps ─────────────────────────────────────────────────────────────────────

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and not e.pressed:
		tap(e.position)
		get_viewport().set_input_as_handled()


func tap(p: Vector2) -> void:
	match mode:
		"title":
			var t := title_buttons()
			if t.play.has_point(p):
				start_game()
			elif t.testing.has_point(p):
				test_mode = not test_mode
				_save_settings()
			elif t.update.has_point(p):
				update_tap()
		"ground":
			if menu_rect().has_point(p):
				mode = "title"
				return
			for f in folk:
				if p.distance_to(f.p + Vector2(0, -6)) < 9.0:
					f.line = FOLK_LINES[rng.randi() % FOLK_LINES.size()]
					f.say_t = 3.5
					return
			for id in PLACES:
				if PLACES[id].rect.grow(3).has_point(p):
					walk_to = PLACES[id].at
					going = id
					return
			walk_to = Vector2(clampf(p.x, 10, 470), clampf(p.y, 118, 228))
			going = ""
		"venue":
			_tap_venue(p)
		"herald", "roll":
			var b := panel_buttons()
			if b.back.has_point(p):
				mode = "ground"
			elif mode == "roll" and b.next.has_point(p):
				page = (page + 1) % ceili(roster.size() / 8.0)
		"tent":
			var b := panel_buttons()
			if b.sleep.has_point(p):
				sleep()
			elif b.back.has_point(p):
				mode = "ground"
		"watch":
			if fast_rect().grow(4).has_point(p):
				fast = not fast
		"result":
			if end_wait <= 0.0:
				mode = "ground"
		"morning":
			mode = "ground"


## Walked up to a place: use it.
func arrive(id: String) -> void:
	match id:
		"lists", "ring", "quintain":
			at_venue = id
			cur = contest_at(id)
			pick = -1
			if cur >= 0:
				odds = Knights.odds(roster, card[cur].knights, card[cur].event)
			stake = clampi(stake, mini(1, coins), coins)
			mode = "venue"
		"herald":
			mode = "herald"
		"roll":
			page = 0
			mode = "roll"
		"tent":
			mode = "tent"


func _tap_venue(p: Vector2) -> void:
	var b := venue_buttons()
	if b.back.has_point(p):
		mode = "ground"
		return
	if cur < 0:
		return
	var rows := venue_rows()
	for i in rows.size():
		if rows[i].has_point(p):
			pick = i if pick != i else -1
			return
	var st := stake_rects()
	var steps := [-10, -1, 1, 10]
	for k in st.size():
		if st[k].grow(2).has_point(p):
			stake = coins if k == 4 else clampi(stake + steps[k], 0, coins)
			return
	if b.bet.has_point(p):
		place_bet()
	elif b.watch.has_point(p):
		just_watch()


func can_bet() -> bool:
	return cur >= 0 and pick >= 0 and stake > 0 and stake <= coins


func place_bet() -> void:
	if not can_bet():
		return
	coins -= stake
	bet = {"slot": pick, "stake": stake, "odds": odds[pick]}
	_start_watch()


func just_watch() -> void:
	if cur < 0:
		return
	bet = {}
	_start_watch()


## TENT: sleep - the rest of today's contests go on without you; your wage;
## a new day's card.
func sleep() -> void:
	for i in card.size():
		if not card[i].done:
			_settle_quietly(i)
	Knights.simulate_day(roster, rng)
	Knights.new_moods(roster, rng)
	day += 1
	coins += Knights.WAGE
	card = Knights.card(rng)
	mode = "morning"
	_save()


func _settle_quietly(i: int) -> void:
	var r: Dictionary = Events.play(card[i].event, ks_of(i), rng)
	Knights.record(roster, card[i].knights, card[i].event, card[i].knights[r.winner])
	card[i].done = true
	card[i].winner = card[i].knights[r.winner]


# ── Watching a contest ───────────────────────────────────────────────────────

func _start_watch() -> void:
	res = Events.play(card[cur].event, ks_of(cur), rng)
	ri = 0
	rt = 0.0
	hit_done = false
	fast = false
	lines = [["%s!" % Knights.EVENT_NAMES[card[cur].event], 0.0]]
	parts.clear()
	bodies.clear()
	pops.clear()
	_reset_props()
	mode = "watch"


func _reset_props() -> void:
	ring_state = {"mode": "hang", "swing": 0.0, "sv": 0.0, "p": Vector2.ZERO}
	arm = {"phi": 0.0, "w": 0.0}


func run_now() -> Dictionary:
	return res.runs[ri] if ri < res.runs.size() else {}


## How long a run takes, and when the moment comes (the lances meet, the
## lance reaches the ring / the shield).
func run_len(r: Dictionary) -> float:
	if r.get("mishap", "") == "coin" or r.get("result", "") == "coin":
		return 2.2
	match res.event:
		"joust":
			return 3.4
		"ring":
			return 2.4
	return 3.0


func hit_time(r: Dictionary) -> float:
	if r.get("mishap", "") == "coin" or r.get("result", "") == "coin":
		return 1.0
	match res.event:
		"joust":
			if r.mishap == "fall":
				return 0.85
			if r.mishap == "refuse":
				return 1.0
			return (620.0 - 70.0) / 420.0
		"ring":
			return (RING_X - LANCE + 80.0) / RING_V
	return (POST_X - LANCE + 80.0) / quintain_v(r)


func step_watch(dt: float) -> void:
	var r := run_now()
	if r.is_empty():
		return
	rt += dt
	if not hit_done and rt >= hit_time(r):
		hit_done = true
		_moment(r)
	_props(dt, r)
	_fx(dt)
	if rt >= run_len(r):
		ri += 1
		rt = 0.0
		hit_done = false
		bodies.clear()
		_reset_props()
		if ri >= res.runs.size():
			_finish()


## The moment of each run: the commentator, and what it looks like.
func _moment(r: Dictionary) -> void:
	lines.append([r.line, 0.0])
	while lines.size() > 3:
		lines.pop_front()
	match res.event:
		"joust":
			_joust_moment(r)
		"ring":
			_ring_moment(r)
		"quintain":
			_quintain_moment(r)


func _finish() -> void:
	var c: Dictionary = card[cur]
	var w_id: int = c.knights[res.winner]
	Knights.record(roster, c.knights, c.event, w_id)
	c.done = true
	c.winner = w_id
	payout = 0
	if not bet.is_empty() and bet.slot == res.winner:
		payout = roundi(bet.stake * bet.odds)
		coins += payout
	mode = "result"
	end_wait = 1.0
	cheer = 1.5
	_save()


func _fx(dt: float) -> void:
	for p in parts:
		p[0] += p[1] * dt
		p[1].y += 260.0 * dt
		p[2] -= dt
	parts = parts.filter(func(p): return p[2] > 0.0)
	for b in bodies:
		if b.rest:
			continue
		b.p += b.v * dt
		b.v.y += 420.0 * dt
		b.a += b.av * dt
		if b.p.y >= b.ground:
			b.p.y = b.ground
			if absf(b.v.y) > 80.0:
				b.v = Vector2(b.v.x * 0.5, -b.v.y * 0.3)
				b.av *= 0.5
				_burst(b.p, Color(0.75, 0.65, 0.45), 6, 60.0)
			else:
				b.rest = true
				b.a = PI * 0.5 * signf(b.av if b.av != 0.0 else 1.0)
	for l in lines:
		l[1] += dt
	for p in pops:
		p[2] -= dt
		p[1].y -= 14.0 * dt
	pops = pops.filter(func(p): return p[2] > 0.0)


func _burst(at: Vector2, col: Color, n: int, spd: float) -> void:
	for k in n:
		parts.append([at, Vector2(rng.randf_range(-1, 1), rng.randf_range(-1.2, -0.2)) * rng.randf_range(spd * 0.4, spd), rng.randf_range(0.4, 0.9), col, rng.randf_range(1.0, 2.2)])


func _splinters(at: Vector2, k: Dictionary) -> void:
	for n in 14:
		var col := Color(k.arms.field) if n % 2 == 0 else Color(0.85, 0.75, 0.55)
		parts.append([at, Vector2(rng.randf_range(-1, 1), rng.randf_range(-1.3, 0.2)) * rng.randf_range(40, 150), rng.randf_range(0.5, 1.1), col, rng.randf_range(1.0, 2.5)])


func _pop(text_s: String, at: Vector2) -> void:
	pops.append([text_s, at, 1.0])


# ── The joust, side-on ───────────────────────────────────────────────────────

const NEAR_Y := 210.0  # the near rider's hooves
const FAR_Y := 182.0
const FAR_S := 0.82
const LANCE := 74.0


func joust_x(s: int, r: Dictionary, t: float) -> float:
	var x := -70.0 + 210.0 * t if s == 0 else 550.0 - 210.0 * t
	if r.get("mishap", "") == "refuse" and r.who == s:  # pulls up and won't go on
		var stop := 0.9
		var tt := minf(t, stop) + maxf(0.0, t - stop) * 0.0
		x = -70.0 + 210.0 * tt if s == 0 else 550.0 - 210.0 * tt
	return x


func _joust_moment(r: Dictionary) -> void:
	var ks := ks_of(cur)
	if r.mishap == "coin":
		cheer = 1.0
		return
	if r.mishap == "fall":
		var s: int = r.who
		_unhorse(s, ks[s], Vector2(110.0 * (1 if s == 0 else -1), -40.0))
		return
	if r.mishap == "refuse":
		_pop("NOPE", Vector2(joust_x(r.who, r, rt), (NEAR_Y if r.who == 0 else FAR_Y) - 60))
		return
	for s in 2:
		var h: Dictionary = r.hits[s]
		var d := 1 - s  # who's hit
		var dy := (NEAR_Y if d == 0 else FAR_Y) - 40.0 * (1.0 if d == 0 else FAR_S)
		var at := Vector2(joust_x(d, r, rt), dy)
		match h.get("result", "miss"):
			"break":
				_splinters(at, ks[s])
				cheer = 1.0
			"helm":
				_splinters(at + Vector2(0, -12), ks[s])
				_pop("CLANG!", at + Vector2(0, -22))
				cheer = 1.2
			"glance":
				_burst(at, Color(1, 0.95, 0.7), 6, 80.0)
			"tilt":
				_splinters(Vector2(at.x, 186), ks[s])
	for s in 2:
		if r.off[s]:
			_unhorse(s, ks[s], Vector2(-150.0 * (1 if s == 0 else -1), -150.0))
			cheer = 1.5


func _unhorse(s: int, k: Dictionary, v: Vector2) -> void:
	var sc := 1.0 if s == 0 else FAR_S
	var ground := NEAR_Y if s == 0 else FAR_Y
	var r := run_now()
	var x := joust_x(s, r, rt) if res.event == "joust" else rider_x(r, rt)
	bodies.append({"p": Vector2(x, ground - 40.0 * sc), "v": v, "a": 0.0, "av": rng.randf_range(6.0, 10.0) * (1 if v.x > 0 else -1),
		"k": k, "s": sc, "ground": ground - 6.0 * sc, "rest": false, "who": s})


func rider_off(s: int) -> bool:
	for b in bodies:
		if b.get("who", -1) == s:
			return true
	return false


func _draw_joust() -> void:
	var r := run_now()
	if r.is_empty():
		r = res.runs[-1]
	var ks := ks_of(cur)
	var t := rt if mode == "watch" else run_len(r)
	var lance_state := ["whole", "whole"]
	for s in 2:
		if hit_done and r.get("hits", [{}, {}])[s].get("result", "") in ["break", "helm", "tilt"]:
			lance_state[s] = "broken"
	var rear := 0.0
	# the far rider, the barrier, the near rider
	var bx := joust_x(1, r, t)
	if r.get("mishap", "") == "refuse" and r.who == 1:
		rear = clampf((t - 0.9) * 2.0, 0.0, 0.5)
	draw_horse(Vector2(bx, FAR_Y), -1, ks[1], t * 14.0, FAR_S, not rider_off(1), lance_state[1], 0.0, _waving(r, 1), rear)
	for x in range(0, 481, 6):
		draw_rect(Rect2(x, 174, 3, 18), Color(0.55, 0.38, 0.22))
	draw_rect(Rect2(0, 176, W, 4), Color(0.85, 0.82, 0.7))
	draw_rect(Rect2(0, 184, W, 4), Color(0.75, 0.25, 0.22))
	rear = 0.0
	if r.get("mishap", "") == "refuse" and r.who == 0:
		rear = clampf((t - 0.9) * 2.0, 0.0, 0.5)
	draw_horse(Vector2(joust_x(0, r, t), NEAR_Y), 1, ks[0], t * 14.0 + 1.0, 1.0, not rider_off(0), lance_state[0], 0.0, _waving(r, 0), rear)


func _waving(r: Dictionary, s: int) -> bool:
	var h: Dictionary = r.get("hits", [{}, {}])[s]
	return h.get("waved", false) and rt > 0.6 and rt < 1.6


# ── Running at the ring, side-on ─────────────────────────────────────────────

const RING_X := 300.0
const RING_Y := 168.0
const RING_V := 230.0


func rider_x(r: Dictionary, t: float) -> float:
	var v := RING_V if res.event == "ring" else quintain_v(r)
	return -80.0 + v * t


func _ring_moment(r: Dictionary) -> void:
	if r.result == "coin":
		return
	match r.result:
		"speared":
			ring_state.mode = "speared"
			_burst(Vector2(RING_X, RING_Y), Color(1, 0.95, 0.5), 10, 70.0)
			_pop("PING!", Vector2(RING_X, RING_Y - 26))
			cheer = 1.2
		"clipped":
			ring_state.mode = "swing"
			ring_state.sv = 9.0
			_burst(Vector2(RING_X, RING_Y), Color(1, 0.95, 0.7), 5, 50.0)


func _props(dt: float, r: Dictionary) -> void:
	if res.event == "ring" and ring_state.mode == "swing":
		ring_state.sv -= ring_state.swing * 40.0 * dt
		ring_state.sv *= exp(-1.2 * dt)
		ring_state.swing += ring_state.sv * dt
	if res.event == "quintain" and arm.w != 0.0:
		arm.phi += arm.w * dt
		arm.w *= exp(-0.35 * dt)
		var k: Dictionary = ks_of(cur)[r.rider] if r.has("rider") else {}
		if r.get("whacked", false) and not r.get("thumped", false) and sandbag_pos().distance_to(rider_head(r)) < 12.0:
			r.thumped = true
			_pop("WHACK!", rider_head(r) + Vector2(0, -14))
			_burst(rider_head(r), Color(1, 1, 0.6), 10, 90.0)
			cheer = 1.5
			if r.falls:
				_unhorse(0, k, Vector2(160.0, -120.0))


func lance_tilt(r: Dictionary) -> float:
	if res.event == "ring" and r.get("result", "") == "miss":
		return -0.12 if r.round % 2 == 0 else 0.1
	return -0.02


func _draw_ring() -> void:
	var r := run_now()
	if r.is_empty():
		r = res.runs[-1]
	var ks := ks_of(cur)
	var t := rt if mode == "watch" else run_len(r)
	# the post: an upright, an arm out over the track, the ring on a string
	draw_rect(Rect2(RING_X + 26, 96, 5, NEAR_Y - 96 - 12), Color(0.5, 0.34, 0.2))
	draw_rect(Rect2(RING_X - 4, 96, 36, 4), Color(0.5, 0.34, 0.2))
	var size_r: float = Events.RING_SIZE[clampi(r.get("size", 0), 0, 2)]
	var hang := Vector2(RING_X, 100)
	var ring_at := Vector2(RING_X, RING_Y)
	if ring_state.mode == "swing":
		ring_at = hang + Vector2(sin(ring_state.swing), cos(ring_state.swing)) * (RING_Y - 100)
	var rider_on := not rider_off(0)
	var x := rider_x(r, t)
	var tip := Vector2(x, NEAR_Y) + Vector2(6 + LANCE * cos(lance_tilt(r)), -36 + LANCE * sin(lance_tilt(r)))
	if ring_state.mode != "speared":
		draw_line(hang, ring_at, Color(0.3, 0.25, 0.2), 1.0)
		draw_arc(ring_at, size_r, 0.0, TAU, 16, Color(0.95, 0.8, 0.3), 1.6)
	var k: Dictionary = ks[r.rider] if r.get("result", "") != "coin" else ks[r.rider]
	var lance := "dropped" if r.get("result", "") == "drop" and t > 0.7 else "whole"
	draw_horse(Vector2(x, NEAR_Y), 1, k, t * 14.0, 1.0, rider_on, lance, lance_tilt(r), r.get("line", "").contains("WAVES") and t > 0.6 and t < 1.6)
	if ring_state.mode == "speared":  # on the lance tip, riding off with it
		draw_arc(tip, size_r, 0.0, TAU, 16, Color(0.95, 0.8, 0.3), 1.6)
		draw_line(hang, hang + Vector2(0, 10), Color(0.3, 0.25, 0.2), 1.0)
	if lance == "dropped":
		var fall_t := t - 0.7
		var lp := Vector2(x - 60 * fall_t, NEAR_Y - 30 + minf(24.0, 120.0 * fall_t * fall_t))
		draw_line(lp, lp + Vector2(70, 6), Color(k.arms.field), 2.0)


# ── The quintain, side-on ────────────────────────────────────────────────────

const POST_X := 300.0
const ARM_Y := 142.0
const ARM_L := 36.0


func quintain_v(r: Dictionary) -> float:
	if not r.has("rider"):
		return 220.0
	var k: Dictionary = ks_of(cur)[r.rider]
	var v: float = 150.0 + 120.0 * k.speed
	if r.get("whacked", false):  # (too slow away: the sandbag catches them)
		v = minf(v, 175.0)
	return v


func _quintain_moment(r: Dictionary) -> void:
	if r.result == "coin" or r.result == "miss":
		return
	_burst(Vector2(POST_X, ARM_Y + 18), Color(1, 0.95, 0.7), 8, 80.0)
	if r.pts >= 3:
		_pop("THWACK!", Vector2(POST_X, ARM_Y - 10))
	cheer = 0.8
	if r.whacked:  # spun just fast enough to catch them in the back of the head
		var head_t := LANCE / quintain_v(r) + 0.06
		arm.w = (PI + asin(clampf((quintain_v(r) * 0.06) / ARM_L, 0.0, 1.0))) / maxf(0.2, head_t)
	else:
		arm.w = 3.0 + r.power * 7.0


## Where the arm's ends are (side-on: it turns about the post).
func shield_pos() -> Vector2:
	return Vector2(POST_X + sin(arm.phi) * ARM_L, ARM_Y + 18)


func sandbag_pos() -> Vector2:
	return Vector2(POST_X - sin(arm.phi) * ARM_L, ARM_Y + 14)


func rider_head(r: Dictionary) -> Vector2:
	return Vector2(rider_x(r, rt) - 1, NEAR_Y - 50)


func _draw_quintain() -> void:
	var r := run_now()
	if r.is_empty():
		r = res.runs[-1]
	var ks := ks_of(cur)
	var t := rt if mode == "watch" else run_len(r)
	var shield_front := cos(arm.phi) > 0.0  # (the shield's this side of the post)
	var sb := sandbag_pos()
	var sh := shield_pos()
	var draw_bag := func():
		draw_line(Vector2(sb.x, ARM_Y), sb + Vector2(0, -6), Color(0.3, 0.25, 0.2), 1.0)
		draw_circle(sb, 7.0 * (1.0 if not shield_front else 0.85), Color(0.72, 0.62, 0.42) if not shield_front else Color(0.6, 0.52, 0.36))
		draw_arc(sb, 7.0, 0.0, TAU, 12, Color(0.4, 0.32, 0.2), 1.0)
	var draw_shield := func():
		var shc := Color(0.75, 0.2, 0.2) if shield_front else Color(0.5, 0.15, 0.15)
		var pts := PackedVector2Array([sh + Vector2(-8, -9), sh + Vector2(8, -9), sh + Vector2(8, 2), sh + Vector2(0, 10), sh + Vector2(-8, 2)])
		draw_colored_polygon(pts, shc)
		draw_circle(sh, 3.0, Color(0.95, 0.85, 0.4))
	# what's behind the post first
	if shield_front:
		draw_bag.call()
	else:
		draw_shield.call()
	draw_rect(Rect2(POST_X - 3, ARM_Y - 4, 6, NEAR_Y - ARM_Y - 8), Color(0.5, 0.34, 0.2))
	draw_line(Vector2(POST_X + sin(arm.phi) * ARM_L, ARM_Y), Vector2(POST_X - sin(arm.phi) * ARM_L, ARM_Y), Color(0.45, 0.3, 0.18), 3.0)
	if not r.has("rider"):
		return
	var x := rider_x(r, t)
	var k: Dictionary = ks[r.rider]
	var slumped: bool = r.get("thumped", false) and not r.falls
	draw_horse(Vector2(x, NEAR_Y), 1, k, t * 14.0, 1.0, not rider_off(0), "whole", -0.02, false, 0.0, 0.5 if slumped else 0.0)
	if shield_front:
		draw_shield.call()
	else:
		draw_bag.call()
	if slumped:  # stars round the head
		for n in 4:
			var a := Time.get_ticks_msec() / 200.0 + n * TAU / 4.0
			draw_circle(rider_head(r) + Vector2(cos(a) * 9, sin(a) * 3 - 8), 1.5, Color(1, 0.95, 0.4))


# ── Drawing: knights, horses, shields, faces ─────────────────────────────────

## A horse and (maybe) its rider, side-on, facing dir (1 right, -1 left),
## galloping (phase); the lance couched (whole, broken, dropped).
func draw_horse(base: Vector2, dir: int, k: Dictionary, phase: float, s: float, rider: bool, lance: String, tilt: float,
		wave := false, rear := 0.0, slump := 0.0) -> void:
	var hc := Color(k.horse)
	var field := Color(k.arms.field)
	var second := Color(k.arms.second)
	draw_set_transform(base, -rear * dir, Vector2(dir * s, s))
	draw_circle(Vector2(0, 0), 2.0, Color(0, 0, 0, 0))
	draw_set_transform(base, -rear * dir, Vector2(dir * s, s))
	# shadow
	draw_colored_polygon(_ellipse(Vector2(0, 0), 20, 3), Color(0, 0, 0, 0.25))
	# legs (far pair darker), galloping
	for n in 4:
		var hip := Vector2([-11, -7, 8, 12][n], -16)
		var swing := sin(phase + [0.0, 2.2, 1.0, 3.2][n]) * 0.55 * (0.0 if rear > 0.2 and n < 2 else 1.0)
		var knee := hip + Vector2(sin(swing), cos(swing)) * 8.0
		var hoof := knee + Vector2(sin(swing * 1.6 - 0.3), cos(swing * 1.6 - 0.3)) * 8.0
		var lc := hc.darkened(0.35 if n % 2 == 0 else 0.1)
		draw_line(hip, knee, lc, 3.0)
		draw_line(knee, hoof, lc, 2.4)
		draw_rect(Rect2(hoof - Vector2(1.5, 1), Vector2(3, 2)), Color(0.15, 0.12, 0.1))
	# tail, body, neck, head
	var tail_w := sin(phase * 0.5) * 3.0
	draw_line(Vector2(-15, -24), Vector2(-21, -14 + tail_w), hc.darkened(0.4), 3.0)
	draw_colored_polygon(_ellipse(Vector2(0, -22), 16, 7.5), hc)
	draw_colored_polygon(PackedVector2Array([Vector2(9, -27), Vector2(16, -38), Vector2(21, -37), Vector2(15, -21)]), hc)
	draw_colored_polygon(PackedVector2Array([Vector2(16, -39), Vector2(27, -34), Vector2(26, -30), Vector2(15, -33)]), hc)
	draw_circle(Vector2(20, -36), 0.9, Color(0.05, 0.05, 0.05))
	draw_line(Vector2(15, -39), Vector2(17, -43), hc.darkened(0.2), 1.5)  # an ear
	# the caparison: cloth in their colours, hanging nearly to the knees
	var cap := PackedVector2Array([Vector2(-17, -27), Vector2(13, -27), Vector2(16, -21), Vector2(14, -11), Vector2(-16, -11), Vector2(-18, -20)])
	draw_colored_polygon(cap, field)
	draw_line(Vector2(-16, -12), Vector2(14, -12), second, 2.0)
	draw_line(Vector2(-2, -26), Vector2(-2, -12), second, 1.5)
	if rider:
		var lean := slump * 6.0
		# leg, body (a surcoat in their colours over mail), helm with a plume
		draw_line(Vector2(0, -28), Vector2(3, -17), Color(0.55, 0.57, 0.6), 3.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-4, -29), Vector2(4, -29), Vector2(4 + lean, -44), Vector2(-4 + lean, -44)]), field)
		draw_line(Vector2(-4 + lean, -37), Vector2(4 + lean, -37), second, 1.5)
		var helm := Vector2(-3.5 + lean * 1.2, -53)
		draw_rect(Rect2(helm, Vector2(7, 9)), Color(0.72, 0.74, 0.78))
		draw_rect(Rect2(helm + Vector2(3, 3), Vector2(4, 1)), Color(0.1, 0.1, 0.12))  # the eye slit
		draw_colored_polygon(PackedVector2Array([helm + Vector2(1, 0), helm + Vector2(-6, -5), helm + Vector2(-9, 1), helm + Vector2(3, 0.5)]), second)
		# shield on the arm
		draw_arms(Vector2(-1 + lean, -38), 7.0, 9.0, k.arms)
		# the lance, couched (or the arm up, waving)
		var hand := Vector2(5 + lean, -36)
		if wave:
			draw_line(hand, hand + Vector2(2, -12), Color(0.55, 0.57, 0.6), 2.0)
			draw_line(hand, hand + Vector2(30, -50), Color(0.85, 0.75, 0.55), 2.0)
		elif lance != "dropped" and lance != "none":
			var length := LANCE if lance == "whole" else 22.0
			var dirv := Vector2(cos(tilt), sin(tilt))
			for n in int(length / 6.0):  # striped in their colours
				var a := hand + dirv * n * 6.0
				draw_line(a, a + dirv * 6.0, field if n % 2 == 0 else second, 2.2)
			draw_circle(hand + dirv * 4.0, 3.0, Color(0.72, 0.74, 0.78))  # the vamplate
			if lance == "broken":
				draw_line(hand + dirv * length, hand + dirv * length + Vector2(3, -2), Color(0.85, 0.75, 0.55), 1.5)
				draw_line(hand + dirv * length, hand + dirv * length + Vector2(3, 2), Color(0.85, 0.75, 0.55), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A knight off their horse, tumbling (or flat on their back).
func draw_body(b: Dictionary) -> void:
	var k: Dictionary = b.k
	var field := Color(k.arms.field)
	draw_set_transform(b.p, b.a, Vector2(b.s, b.s))
	draw_line(Vector2(-2, 6), Vector2(-3, 16), Color(0.55, 0.57, 0.6), 3.0)
	draw_line(Vector2(2, 6), Vector2(4, 16), Color(0.55, 0.57, 0.6), 3.0)
	draw_rect(Rect2(-4, -8, 8, 15), field)
	draw_rect(Rect2(-3.5, -17, 7, 9), Color(0.72, 0.74, 0.78))
	draw_colored_polygon(PackedVector2Array([Vector2(-2, -17), Vector2(-8, -21), Vector2(-10, -16), Vector2(3, -16.5)]), Color(k.arms.second))
	draw_line(Vector2(4, -4), Vector2(10, 2 + sin(Time.get_ticks_msec() / 90.0) * 3.0 * (1.0 if b.rest else 0.0)), Color(0.55, 0.57, 0.6), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _ellipse(c: Vector2, rx: float, ry: float, n := 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## A coat of arms on a heater shield (centre c, half-width w, height h).
func draw_arms(c: Vector2, w: float, h: float, arms: Dictionary) -> void:
	var shield := PackedVector2Array([c + Vector2(-w, -h * 0.5), c + Vector2(w, -h * 0.5), c + Vector2(w, h * 0.05),
		c + Vector2(w * 0.6, h * 0.35), c + Vector2(0, h * 0.55), c + Vector2(-w * 0.6, h * 0.35), c + Vector2(-w, h * 0.05)])
	var f := Color(arms.field)
	var s2 := Color(arms.second)
	draw_colored_polygon(shield, f)
	var shapes := []
	var t := h * 0.18
	match arms.division:
		"pale":
			shapes.append(_rect_pts(c + Vector2(0, -h), Vector2(w * 2, h * 2)))
		"fess":
			shapes.append(_rect_pts(c + Vector2(-w * 2, 0), Vector2(w * 4, h * 2)))
		"bend":
			shapes.append(PackedVector2Array([c + Vector2(-w - t, -h * 0.5 - t), c + Vector2(-w + t, -h * 0.5 - t), c + Vector2(w + t, h * 0.6), c + Vector2(w - t, h * 0.6)]))
		"chevron":
			shapes.append(PackedVector2Array([c + Vector2(-w * 1.2, h * 0.4), c + Vector2(0, -h * 0.1), c + Vector2(w * 1.2, h * 0.4), c + Vector2(w * 1.2, h * 0.4 - t * 1.6), c + Vector2(0, -h * 0.1 - t * 1.6), c + Vector2(-w * 1.2, h * 0.4 - t * 1.6)]))
		"quarterly":
			shapes.append(_rect_pts(c + Vector2(0, -h), Vector2(w * 2, h)))
			shapes.append(_rect_pts(c + Vector2(-w * 2, 0), Vector2(w * 2, h)))
		"cross":
			shapes.append(_rect_pts(c + Vector2(-t * 0.6, -h), Vector2(t * 1.2, h * 2)))
			shapes.append(_rect_pts(c + Vector2(-w * 2, -t * 0.6 - h * 0.05), Vector2(w * 4, t * 1.2)))
		"saltire":
			shapes.append(PackedVector2Array([c + Vector2(-w - t, -h * 0.5), c + Vector2(-w + t, -h * 0.5), c + Vector2(w + t, h * 0.6), c + Vector2(w - t, h * 0.6)]))
			shapes.append(PackedVector2Array([c + Vector2(w - t, -h * 0.5), c + Vector2(w + t, -h * 0.5), c + Vector2(-w + t, h * 0.6), c + Vector2(-w - t, h * 0.6)]))
	for sh in shapes:
		for piece in Geometry2D.intersect_polygons(shield, sh):
			if piece.size() >= 3:
				draw_colored_polygon(piece, s2)
	var cc := c + Vector2(0, -h * 0.05)
	var cr := minf(w, h) * 0.32
	var charge_col := s2 if arms.division in ["plain", "bend", "chevron", "saltire"] else f.lerp(s2, 0.5).darkened(0.3)
	match arms.charge:
		"roundel":
			draw_circle(cc, cr, charge_col)
		"lozenge":
			draw_colored_polygon(PackedVector2Array([cc + Vector2(0, -cr * 1.3), cc + Vector2(cr, 0), cc + Vector2(0, cr * 1.3), cc + Vector2(-cr, 0)]), charge_col)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI * 0.5 + TAU * i / 10.0
				pts.append(cc + Vector2(cos(a), sin(a)) * (cr * 1.2 if i % 2 == 0 else cr * 0.5))
			draw_colored_polygon(pts, charge_col)
	draw_polyline(shield + PackedVector2Array([shield[0]]), Color(0.15, 0.12, 0.1), 1.0)


static func _rect_pts(p: Vector2, sz: Vector2) -> PackedVector2Array:
	return PackedVector2Array([p, p + Vector2(sz.x, 0), p + sz, p + Vector2(0, sz.y)])


## Their face (helm off, in the herald's lists): it shows their temperament.
func draw_face(c: Vector2, r: float, temper: String, dame: bool) -> void:
	var ink := Color(0.12, 0.1, 0.1)
	if dame:
		draw_circle(c + Vector2(0, -1), r * 1.12, Color(0.55, 0.35, 0.2))
	else:
		draw_circle(c + Vector2(0, -r * 0.5), r * 0.9, Color(0.45, 0.3, 0.18))
	draw_circle(c, r, Color(0.95, 0.8, 0.65))
	var e1 := c + Vector2(-r * 0.38, -r * 0.1)
	var e2 := c + Vector2(r * 0.38, -r * 0.1)
	match temper:
		"reckless":  # wild eyes, a grin
			draw_circle(e1, 1.3, ink)
			draw_circle(e2, 1.3, ink)
			draw_line(e1 + Vector2(-2, -3), e1 + Vector2(1.5, -1.5), ink, 1.0)
			draw_line(e2 + Vector2(2, -3), e2 + Vector2(-1.5, -1.5), ink, 1.0)
			draw_arc(c + Vector2(0, r * 0.25), r * 0.45, 0.2, PI - 0.2, 6, ink, 1.0)
		"cautious":  # narrowed eyes, a flat mouth
			draw_line(e1 - Vector2(1.5, 0), e1 + Vector2(1.5, 0), ink, 1.0)
			draw_line(e2 - Vector2(1.5, 0), e2 + Vector2(1.5, 0), ink, 1.0)
			draw_line(c + Vector2(-2, r * 0.45), c + Vector2(2, r * 0.45), ink, 1.0)
		"showoff":  # a wink and a big smile
			draw_circle(e1, 1.0, ink)
			draw_arc(e2, 1.5, PI, TAU, 4, ink, 1.0)
			draw_arc(c + Vector2(0, r * 0.15), r * 0.55, 0.3, PI - 0.3, 6, ink, 1.0)
		"nervous":  # wide eyes, a wobbly mouth, a drop of sweat
			draw_circle(e1, 1.6, Color.WHITE)
			draw_circle(e2, 1.6, Color.WHITE)
			draw_circle(e1, 0.7, ink)
			draw_circle(e2, 0.7, ink)
			draw_line(c + Vector2(-2.5, r * 0.5), c + Vector2(-0.8, r * 0.38), ink, 1.0)
			draw_line(c + Vector2(-0.8, r * 0.38), c + Vector2(0.8, r * 0.5), ink, 1.0)
			draw_line(c + Vector2(0.8, r * 0.5), c + Vector2(2.5, r * 0.38), ink, 1.0)
			draw_circle(c + Vector2(r * 0.85, -r * 0.4), 1.0, Color(0.6, 0.8, 1.0))
		_:  # steady
			draw_circle(e1, 1.0, ink)
			draw_circle(e2, 1.0, ink)
			draw_arc(c + Vector2(0, r * 0.3), r * 0.3, 0.4, PI - 0.4, 5, ink, 1.0)


## A person seen from above (you, the crowd about the ground).
func draw_person(at: Vector2, shirt: Color, walking: bool, hat := false) -> void:
	var bob := sin(step_t * 14.0) * 1.0 if walking else 0.0
	draw_colored_polygon(_ellipse(at + Vector2(0, 1), 5, 2), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(at + Vector2(-3, -3 + bob), Vector2(2, 4)), Color(0.3, 0.25, 0.2))
	draw_rect(Rect2(at + Vector2(1, -3 - bob), Vector2(2, 4)), Color(0.3, 0.25, 0.2))
	draw_rect(Rect2(at + Vector2(-4, -11), Vector2(8, 9)), shirt)
	draw_circle(at + Vector2(0, -14), 3.8, Color(0.95, 0.8, 0.65))
	if hat:  # a commoner's floppy hat
		draw_colored_polygon(PackedVector2Array([at + Vector2(-5, -16), at + Vector2(5, -16), at + Vector2(3, -20), at + Vector2(-2, -21)]), Color(0.35, 0.55, 0.3))


# ── Text and buttons ─────────────────────────────────────────────────────────

func font() -> Font:
	if _font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Roboto", "Segoe UI", "Arial", "sans-serif"])
		sf.font_weight = 700
		_font = sf
	return _font


func w(s: String, scale := 1) -> float:
	return font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[scale]).x


func text(at: Vector2, s: String, col: Color, scale := 1, outline := false) -> void:
	var size: int = SIZES[scale]
	var pos := Vector2(at.x, at.y + roundf(size * 0.74))
	if outline or scale >= 3:
		draw_string_outline(font(), pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(0, 0, 0, 0.75))
	draw_string(font(), pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func mid(x: float, y: float, s: String, col: Color, scale := 1, outline := false) -> void:
	text(Vector2(x - w(s, scale) * 0.5, y), s, col, scale, outline)


func box(r: Rect2, bg: Color, edge := Color(0, 0, 0, 0.5), radius := 5, shadow := true, edge_w := 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = edge
	sb.set_border_width_all(edge_w)
	sb.anti_aliasing = true
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = 3
		sb.shadow_offset = Vector2(0, 2)
	draw_style_box(sb, r)


func button(r: Rect2, label: String, tint: Color, on := true) -> void:
	var c := tint if on else tint.darkened(0.45)
	box(Rect2(r.position + Vector2(0, 2), r.size), c.darkened(0.45), Color(0, 0, 0, 0.5), 5)
	box(r, c, c.darkened(0.5), 5, false)
	box(Rect2(r.position + Vector2(2, 1.5), Vector2(r.size.x - 4, r.size.y * 0.45)), Color(1, 1, 1, 0.2), Color(0, 0, 0, 0), 4, false, 0)
	var ink := Color(0.12, 0.1, 0.1) if c.get_luminance() > 0.45 else Color(0.97, 0.95, 0.9)
	mid(r.get_center().x, r.get_center().y - 4.5, label, ink)


func parchment(r: Rect2) -> void:
	box(r, Color(0.93, 0.88, 0.74), Color(0.45, 0.3, 0.15), 6, true, 2)


static func money(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out + "p"


# ── Where things are ─────────────────────────────────────────────────────────

func title_buttons() -> Dictionary:
	return {"play": Rect2(190, 150, 100, 24), "testing": Rect2(170, 182, 140, 18), "update": Rect2(170, 206, 140, 18)}


func menu_rect() -> Rect2:
	return Rect2(4, 18, 34, 12)


func venue_rows() -> Array:
	var out := []
	if cur < 0:
		return out
	var n: int = card[cur].knights.size()
	var h := 22.0 if n > 2 else 30.0
	for i in n:
		out.append(Rect2(52, 60 + i * (h + 2), 376, h))
	return out


func stake_rects() -> Array:
	var out := []
	for k in 5:
		out.append(Rect2(224 + k * 34, 196, 30, 15))
	return out


func venue_buttons() -> Dictionary:
	return {"bet": Rect2(130, 220, 100, 20), "watch": Rect2(240, 220, 100, 20), "back": Rect2(350, 220, 70, 20)}


func panel_buttons() -> Dictionary:
	return {"back": Rect2(350, 232, 80, 20), "next": Rect2(250, 232, 90, 20), "sleep": Rect2(170, 150, 140, 24)}


func fast_rect() -> Rect2:
	return Rect2(440, 18, 34, 16)


# ── Drawing ──────────────────────────────────────────────────────────────────

func _draw() -> void:
	draw_rect(Rect2(-200, -200, W + 400, H + 400), Color(0.08, 0.07, 0.06))
	match mode:
		"title":
			_draw_title()
			return
		"watch", "result":
			_draw_watch()
		_:
			_draw_ground()
	match mode:
		"venue":
			_draw_venue()
		"herald":
			_draw_herald()
		"roll":
			_draw_roll()
		"tent":
			draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.5))
			parchment(Rect2(120, 80, 240, 110))
			mid(240, 92, "YOUR TENT", Color(0.3, 0.18, 0.1), 3)
			var left := card.filter(func(c): return not c.done).size()
			mid(240, 120, ("%d CONTESTS LEFT TODAY - THEY'LL GO ON WITHOUT YOU" % left) if left > 0 else "A GOOD DAY'S WATCHING.", Color(0.35, 0.28, 0.2))
			mid(240, 134, "+%s WAGES IN THE MORNING" % money(Knights.WAGE), Color(0.35, 0.28, 0.2))
			button(panel_buttons().sleep, "SLEEP", Color(0.55, 0.6, 0.9))
			button(panel_buttons().back, "BACK", Color(0.8, 0.75, 0.65))
		"result":
			_draw_result()
		"morning":
			draw_rect(Rect2(0, 0, W, H), Color(0.15, 0.12, 0.3, 0.6))
			mid(240, 90, "A NEW DAY OF THE TOURNEY!", Color(1.0, 0.85, 0.4), 3)
			mid(240, 122, "DAY %d.  +%s WAGES" % [day, money(Knights.WAGE)], Color(0.95, 0.93, 0.9))
			mid(240, 140, money(coins), Color(1.0, 0.85, 0.4), 2)
			mid(240, 170, "TAP", Color(0.8, 0.8, 0.85))
	_draw_strip()


func _draw_strip() -> void:
	draw_rect(Rect2(0, 0, W, 14), Color(0.1, 0.07, 0.05, 0.92))
	draw_rect(Rect2(0, 14, W, 1), Color(0.85, 0.65, 0.25))
	text(Vector2(5, 3), "DAY %d" % day, Color(0.95, 0.9, 0.8))
	var m := money(coins)
	draw_circle(Vector2(240 - w(m) * 0.5 - 7, 7), 4, Color(0.8, 0.8, 0.85))
	text(Vector2(240 - w(m) * 0.5, 3), m, Color(1.0, 0.88, 0.5))
	var n := next_contest()
	var nx := "TODAY'S DONE - TO YOUR TENT" if n < 0 else "NEXT: %s AT %s" % [Knights.EVENT_SHORT[card[n].event], PLACES[VENUE_OF[card[n].event]].name]
	if test_mode:
		nx = "TESTING  " + nx
	text(Vector2(W - 5 - w(nx), 3), nx, Color(0.85, 0.8, 0.7))


func _draw_title() -> void:
	# the lists at dusk, banners, the name
	draw_rect(Rect2(0, 0, W, H), Color(0.3, 0.35, 0.6))
	draw_rect(Rect2(0, 150, W, 120), Color(0.3, 0.5, 0.28))
	for i in 9:
		var x := 30.0 + i * 54.0
		draw_rect(Rect2(x, 40, 2, 110), Color(0.4, 0.3, 0.2))
		var col := Color.from_hsv(fposmod(i * 0.17, 1.0), 0.6, 0.8)
		var wv := sin(Time.get_ticks_msec() / 300.0 + i) * 3.0
		draw_colored_polygon(PackedVector2Array([Vector2(x + 2, 42), Vector2(x + 26, 46 + wv), Vector2(x + 2, 54)]), col)
	mid(240, 70, "TOURNEY GAMES", Color(1.0, 0.85, 0.35), 4, true)
	mid(240, 104, "BET ON THE KNIGHTS. WATCH THEM FALL OFF.", Color(0.95, 0.92, 0.85), 1, true)
	var t := title_buttons()
	button(t.play, "PLAY", Color(1.0, 0.8, 0.3))
	button(t.testing, "TESTING MODE: " + ("ON" if test_mode else "OFF"), Color(0.85, 0.6, 0.3) if test_mode else Color(0.75, 0.72, 0.65))
	button(t.update, update_label(), Color(0.6, 0.7, 0.85))
	text(Vector2(W - 6 - w("V" + Update.current()), H - 12), "V" + Update.current(), Color(0.85, 0.85, 0.9))
	if test_mode:
		mid(240, 230, "A FORTUNE TO BET, EVERY CONTEST OPEN, ITS OWN SAVE", Color(0.95, 0.9, 0.8), 1, true)


## The tournament ground from above.
func _draw_ground() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.36, 0.56, 0.3))
	for y in range(15, int(H), 20):
		draw_rect(Rect2(0, y, W, 10), Color(0.39, 0.6, 0.32))
	var n := next_contest()
	var next_venue: String = "" if n < 0 else VENUE_OF[card[n].event]
	# THE LISTS: a fenced yard, the tilt down the middle, a stand with banners
	var l: Rect2 = PLACES.lists.rect
	draw_rect(l, Color(0.82, 0.74, 0.55))
	draw_rect(l, Color(0.5, 0.34, 0.2), false, 2.0)
	draw_rect(Rect2(l.position.x + 10, l.get_center().y - 1, l.size.x - 20, 3), Color(0.75, 0.25, 0.22))
	draw_rect(Rect2(l.position.x + 4, l.position.y - 6, l.size.x - 8, 10), Color(0.5, 0.34, 0.22))
	for i in 18:
		draw_circle(Vector2(l.position.x + 10 + i * 11.5, l.position.y - 2), 2.6, Color.from_hsv(fposmod(i * 0.29, 1.0), 0.35, 0.75))
	_draw_venue_ground_label("lists", next_venue)
	# THE RING: a track, the post with its ring
	var rg: Rect2 = PLACES.ring.rect
	draw_rect(Rect2(rg.position.x, rg.get_center().y - 6, rg.size.x, 12), Color(0.82, 0.74, 0.55))
	draw_rect(Rect2(rg.get_center().x, rg.get_center().y - 12, 3, 8), Color(0.5, 0.34, 0.2))
	draw_arc(Vector2(rg.get_center().x + 1, rg.get_center().y - 2), 3, 0.0, TAU, 10, Color(0.95, 0.8, 0.3), 1.2)
	_draw_venue_ground_label("ring", next_venue)
	# THE QUINTAIN: a track, the post and its arm
	var q: Rect2 = PLACES.quintain.rect
	draw_rect(Rect2(q.position.x, q.get_center().y - 6, q.size.x, 12), Color(0.82, 0.74, 0.55))
	var qc := q.get_center() + Vector2(0, -12)
	draw_circle(qc, 3, Color(0.5, 0.34, 0.2))
	draw_line(qc + Vector2(-12, 4), qc + Vector2(12, -4), Color(0.45, 0.3, 0.18), 2.0)
	draw_circle(qc + Vector2(-12, 4), 3, Color(0.75, 0.2, 0.2))
	draw_circle(qc + Vector2(12, -4), 3, Color(0.72, 0.62, 0.42))
	_draw_venue_ground_label("quintain", next_venue)
	# the HERALD's stand, the ROLL OF ARMS, YOUR TENT
	var hr: Rect2 = PLACES.herald.rect
	box(Rect2(hr.position.x + 6, hr.position.y + 12, hr.size.x - 12, hr.size.y - 14), Color(0.55, 0.38, 0.22), Color(0.3, 0.2, 0.1), 2)
	draw_person(hr.get_center() + Vector2(0, 2), Color(0.75, 0.2, 0.2), false)
	draw_line(hr.get_center() + Vector2(4, -10), hr.get_center() + Vector2(16, -14), Color(0.95, 0.8, 0.3), 2.0)  # a trumpet
	_label(hr, "HERALD")
	var ro: Rect2 = PLACES.roll.rect
	box(Rect2(ro.position.x + 4, ro.position.y + 4, ro.size.x - 8, ro.size.y - 10), Color(0.5, 0.36, 0.22), Color(0.3, 0.2, 0.1), 2)
	for i in 8:
		var kk: Dictionary = roster[i] if i < roster.size() else {}
		if not kk.is_empty():
			draw_arms(ro.position + Vector2(12 + (i % 4) * 14, 14 + (i / 4) * 14), 4.5, 6.0, kk.arms)
	_label(ro, "ROLL OF ARMS")
	var tn: Rect2 = PLACES.tent.rect
	var tc := tn.get_center() + Vector2(0, -4)
	for i in 8:
		var a0 := TAU * i / 8.0
		draw_colored_polygon(PackedVector2Array([tc, tc + Vector2(cos(a0), sin(a0)) * 24, tc + Vector2(cos(a0 + TAU / 8.0), sin(a0 + TAU / 8.0)) * 24]),
			Color(0.85, 0.82, 0.72) if i % 2 == 0 else Color(0.35, 0.55, 0.35))
	draw_circle(tc, 2, Color(0.5, 0.34, 0.2))
	_label(tn, "YOUR TENT")
	# the knights' own tents along the bottom
	for i in 8:
		var kk2: Dictionary = roster[i + 8] if i + 8 < roster.size() else {}
		if kk2.is_empty():
			continue
		var c := Vector2(24 + i * 44, 252)
		for j in 6:
			var a1 := TAU * j / 6.0
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a1), sin(a1)) * 15, c + Vector2(cos(a1 + TAU / 6.0), sin(a1 + TAU / 6.0)) * 15]),
				Color(kk2.arms.field) if j % 2 == 0 else Color(kk2.arms.second))
	# the folk, you
	for f in folk:
		draw_person(f.p, f.color, f.to != Vector2.ZERO and f.p.distance_to(f.to) > 1.0)
		if f.say_t > 0.0:
			var tw := w(f.line) + 8
			var bx := clampf(f.p.x - tw * 0.5, 2, W - tw - 2)
			box(Rect2(bx, f.p.y - 34, tw, 12), Color(0.98, 0.96, 0.9), Color(0.2, 0.2, 0.2), 5, false)
			text(Vector2(bx + 4, f.p.y - 32), f.line, Color(0.15, 0.12, 0.1))
	draw_person(me, Color(0.55, 0.45, 0.3), me.distance_to(walk_to) > 1.0, true)
	if mode == "ground":
		box(menu_rect(), Color(0, 0, 0, 0.45), Color(1, 1, 1, 0.25), 4, false)
		text(menu_rect().position + Vector2(3, 1.5), "< MENU", Color(0.95, 0.95, 0.9))


func _draw_venue_ground_label(id: String, next_venue: String) -> void:
	var r: Rect2 = PLACES[id].rect
	_label(r, PLACES[id].name)
	if id == next_venue:  # a flag and a bouncing arrow: the next contest's here
		var fx := r.end.x - 10
		draw_rect(Rect2(fx, r.position.y - 16, 2, 22), Color(0.4, 0.28, 0.18))
		var wv := sin(Time.get_ticks_msec() / 180.0) * 2.0
		draw_colored_polygon(PackedVector2Array([Vector2(fx + 2, r.position.y - 16), Vector2(fx + 16, r.position.y - 12 + wv), Vector2(fx + 2, r.position.y - 8)]), Color(0.95, 0.75, 0.2))
		var bob := absf(sin(Time.get_ticks_msec() / 220.0)) * 4.0
		var ac := Vector2(r.get_center().x, r.end.y - 6 - bob)
		draw_colored_polygon(PackedVector2Array([ac + Vector2(-5, -6), ac + Vector2(5, -6), ac]), Color(1.0, 0.9, 0.3))
		mid(r.get_center().x, ac.y - 17, "NEXT", Color(1.0, 0.92, 0.5), 1, true)


func _label(r: Rect2, s: String) -> void:
	var tw := w(s) + 8
	box(Rect2(r.get_center().x - tw * 0.5, r.end.y - 2, tw, 11), Color(0.15, 0.1, 0.06, 0.85), Color(0.85, 0.65, 0.25), 4, false)
	mid(r.get_center().x, r.end.y - 0.5, s, Color(0.98, 0.9, 0.65))


## A venue's bookmaker: the contest on now, its entrants (arms, face, record,
## odds); tap one to back it; your stake; BET or JUST WATCH.
func _draw_venue() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.5))
	parchment(Rect2(40, 20, 400, 246))
	var ink := Color(0.15, 0.1, 0.08)
	var pencil := Color(0.45, 0.38, 0.3)
	var b := venue_buttons()
	if cur < 0:
		mid(240, 34, PLACES[at_venue].name, ink, 3)
		var n := next_contest()
		mid(240, 80, "NOTHING ON HERE JUST NOW.", ink, 2)
		mid(240, 100, ("NEXT: %s, AT %s." % [Knights.EVENT_NAMES[card[n].event], PLACES[VENUE_OF[card[n].event]].name]) if n >= 0 else "THAT'S ALL TODAY. GO AND SLEEP.", pencil)
		button(b.back, "BACK", Color(0.8, 0.75, 0.65))
		return
	var c: Dictionary = card[cur]
	mid(240, 26, Knights.EVENT_NAMES[c.event], ink, 3)
	mid(240, 46, "CONTEST %d OF %d  -  %d %s" % [cur + 1, card.size(), c.knights.size(), "RIDERS" if c.event != "joust" else "KNIGHTS"], pencil)
	var rows := venue_rows()
	for i in rows.size():
		var r: Rect2 = rows[i]
		var k: Dictionary = roster[c.knights[i]]
		var on := pick == i
		box(r, Color(1.0, 0.85, 0.45) if on else Color(0.86, 0.8, 0.66), Color(0.3, 0.2, 0.12) if on else Color(0.6, 0.52, 0.4), 4, false, 2 if on else 1)
		draw_arms(r.position + Vector2(11, r.size.y * 0.5), 6.0, 13.0, k.arms)
		draw_face(r.position + Vector2(28, r.size.y * 0.5), 6.0, k.temper, k.dame)
		text(r.position + Vector2(40, r.size.y * 0.5 - 9), k.name, ink)
		var rec: Dictionary = k.rec[c.event]
		text(r.position + Vector2(40, r.size.y * 0.5 + 1), "%s: %d WINS IN %d" % [Knights.EVENT_SHORT[c.event], rec.w, rec.n], pencil)
		for f in rec.form.size():
			draw_circle(r.position + Vector2(160 + f * 7, r.size.y * 0.5 + 5), 2.5, Color(0.3, 0.65, 0.3) if rec.form[f] == "W" else Color(0.75, 0.3, 0.25))
		var od := "x%.1f" % odds[i]
		var bw := w(od) + 10
		box(Rect2(r.end.x - bw - 6, r.get_center().y - 6, bw, 12), Color(0.2, 0.12, 0.08), Color(1.0, 0.8, 0.3), 6, false)
		text(Vector2(r.end.x - bw - 1, r.get_center().y - 4.5), od, Color(1.0, 0.88, 0.45))
	var sr := stake_rects()
	text(Vector2(56, 199), "STAKE " + money(stake), ink)
	if pick >= 0:
		text(Vector2(56, 209), "PAYS %s" % money(roundi(stake * odds[pick])), pencil)
	else:
		text(Vector2(56, 209), "TAP A KNIGHT TO BACK THEM", pencil)
	for k in sr.size():
		button(sr[k], ["-10", "-1", "+1", "+10", "ALL"][k], Color(0.8, 0.74, 0.6))
	button(b.bet, "BET", Color(1.0, 0.78, 0.3), can_bet())
	button(b.watch, "JUST WATCH", Color(0.8, 0.75, 0.65))
	button(b.back, "BACK", Color(0.8, 0.75, 0.65))


## The herald: today's order of contests (who won those done).
func _draw_herald() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.5))
	parchment(Rect2(40, 20, 400, 246))
	var ink := Color(0.15, 0.1, 0.08)
	mid(240, 26, "THE ORDER OF THE DAY", ink, 3)
	var n := next_contest()
	for i in card.size():
		var c: Dictionary = card[i]
		var y := 58.0 + i * 32.0
		var r := Rect2(60, y, 360, 28)
		box(r, Color(1.0, 0.85, 0.45) if i == n else Color(0.86, 0.8, 0.66), Color(0.6, 0.52, 0.4), 4, false)
		text(r.position + Vector2(8, 4), "%d. %s" % [i + 1, Knights.EVENT_NAMES[c.event]], ink)
		text(r.position + Vector2(8, 15), "AT %s  -  %d ENTERED" % [PLACES[VENUE_OF[c.event]].name, c.knights.size()], Color(0.45, 0.38, 0.3))
		var status: String = "NEXT" if i == n else ("WON BY " + roster[c.winner].name if c.done else "")
		text(Vector2(r.end.x - 8 - w(status), r.position.y + 9), status, Color(0.3, 0.45, 0.2) if c.done else Color(0.6, 0.35, 0.1))
	button(panel_buttons().back, "BACK", Color(0.8, 0.75, 0.65))


## The roll of arms: everyone, their records at each event.
func _draw_roll() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.5))
	parchment(Rect2(40, 20, 400, 246))
	var ink := Color(0.15, 0.1, 0.08)
	mid(240, 26, "THE ROLL OF ARMS", ink, 3)
	text(Vector2(282, 46), "JOUST    RING    QUINTAIN", Color(0.45, 0.38, 0.3))
	for i in 8:
		var idx := page * 8 + i
		if idx >= roster.size():
			break
		var k: Dictionary = roster[idx]
		var y := 58.0 + i * 21.0
		draw_arms(Vector2(62, y + 9), 5.5, 12.0, k.arms)
		draw_face(Vector2(78, y + 9), 5.5, k.temper, k.dame)
		text(Vector2(90, y + 4), k.name, ink)
		var x := 284.0
		for ev in Knights.EVENTS:
			text(Vector2(x, y + 4), "%d/%d" % [k.rec[ev].w, k.rec[ev].n], ink)
			x += 46.0 if ev != "ring" else 40.0
	text(Vector2(56, 236), "WINS / CONTESTS ENTERED", Color(0.45, 0.38, 0.3))
	button(panel_buttons().next, "PAGE %d/%d" % [page + 1, ceili(roster.size() / 8.0)], Color(0.8, 0.75, 0.65))
	button(panel_buttons().back, "BACK", Color(0.8, 0.75, 0.65))


## A contest, side-on: the sky, the stands full of people (cheering at the
## big moments), the field, the contest, the scores, the commentator.
func _draw_watch() -> void:
	draw_rect(Rect2(0, 0, W, 110), Color(0.55, 0.72, 0.9))
	draw_rect(Rect2(0, 60, W, 50), Color(0.62, 0.78, 0.92))
	for i in 5:  # far hills
		draw_colored_polygon(_ellipse(Vector2(40 + i * 110, 112), 80, 22), Color(0.45, 0.62, 0.42))
	# the stands: tiers of people, banners along the top
	draw_rect(Rect2(0, 96, W, 52), Color(0.45, 0.32, 0.2))
	for row in 3:
		for i in 40:
			var x := 6.0 + i * 12.0 + row * 4.0
			var jump := sin(Time.get_ticks_msec() / 70.0 + i * 1.7 + row) * 2.5 if cheer > 0.0 else sin(Time.get_ticks_msec() / 400.0 + i) * 0.5
			var y := 108.0 + row * 13.0 + jump
			draw_rect(Rect2(x - 3, y, 6, 6), Color.from_hsv(fposmod(i * 0.37 + row * 0.2, 1.0), 0.4, 0.7))
			draw_circle(Vector2(x, y - 2), 2.6, Color(0.95, 0.8, 0.65))
	for i in 12:
		var bx := 20.0 + i * 40.0
		draw_colored_polygon(PackedVector2Array([Vector2(bx, 92), Vector2(bx + 14, 92), Vector2(bx + 7, 104)]), Color.from_hsv(fposmod(i * 0.21, 1.0), 0.6, 0.8))
	draw_rect(Rect2(0, 92, W, 3), Color(0.35, 0.22, 0.12))
	draw_rect(Rect2(0, 148, W, 74), Color(0.78, 0.7, 0.5))  # the field
	draw_rect(Rect2(0, 148, W, 4), Color(0.55, 0.4, 0.25))
	if res.is_empty():
		return
	match res.event:
		"joust":
			_draw_joust()
		"ring":
			_draw_ring()
		"quintain":
			_draw_quintain()
	for b in bodies:
		draw_body(b)
	for p in parts:
		draw_rect(Rect2(p[0] - Vector2(p[4], p[4]) * 0.5, Vector2(p[4], p[4] * 0.6)), Color(p[3], clampf(p[2] * 2.0, 0.0, 1.0)))
	for p in pops:
		mid(p[1].x, p[1].y, p[0], Color(1, 0.95, 0.5, clampf(p[2] * 2.0, 0.0, 1.0)), 2, true)
	_draw_scores()
	# the commentator
	box(Rect2(4, 224, W - 8, 42), Color(0.08, 0.06, 0.05, 0.88), Color(0.85, 0.65, 0.25), 6, false)
	for i in lines.size():
		var latest := i == lines.size() - 1
		text(Vector2(10, 228 + i * 12), lines[i][0], Color(1.0, 0.9, 0.55) if latest else Color(0.7, 0.68, 0.62))
	if mode == "watch":
		button(fast_rect(), "x3" if fast else ">>", Color(1.0, 0.78, 0.3) if fast else Color(0.8, 0.75, 0.65))


## The scores, top left: the joust's two (and the pass), or everyone's
## points at the ring / the quintain (whose run it is lit).
func _draw_scores() -> void:
	var ks := ks_of(cur)
	var r := run_now()
	if r.is_empty():
		r = res.runs[-1]
	if res.event == "joust":
		box(Rect2(4, 18, 220, 40), Color(0.08, 0.06, 0.05, 0.8), Color(0.85, 0.65, 0.25), 5, false)
		var pts: Array = r.pts if hit_done or mode == "result" else (res.runs[ri - 1].pts if ri > 0 else [0, 0])
		text(Vector2(10, 21), "PASS %d" % r.pass, Color(0.85, 0.8, 0.7))
		for s in 2:
			draw_arms(Vector2(14, 37 + s * 11), 4.0, 9.0, ks[s].arms)
			text(Vector2(22, 33 + s * 11), ks[s].name, Color(0.95, 0.95, 0.9))
			text(Vector2(212 - w(str(pts[s])), 33 + s * 11), str(pts[s]), Color(1.0, 0.88, 0.45))
		_draw_bet_line(Vector2(240, 21))
		return
	var shown: Array = r.get("pts_now", []) if hit_done or mode == "result" else (res.runs[ri - 1].get("pts_now", []) if ri > 0 else [])
	var h := 10.0 * ks.size() + 14
	box(Rect2(4, 18, 220, h), Color(0.08, 0.06, 0.05, 0.8), Color(0.85, 0.65, 0.25), 5, false)
	var rd: int = r.get("round", 0)
	var head := ("ROUND %d" % (rd + 1)) if rd < 3 else "RIDE-OFF"
	if res.event == "ring" and rd < 3:
		head += "  -  RING WORTH %d" % Events.RING_PTS[rd]
	text(Vector2(10, 20), head, Color(0.85, 0.8, 0.7))
	for i in ks.size():
		var lit: bool = i == r.get("rider", -1)
		draw_arms(Vector2(14, 34 + i * 10), 3.5, 8.0, ks[i].arms)
		text(Vector2(22, 30 + i * 10), ks[i].name, Color(1.0, 0.9, 0.5) if lit else Color(0.85, 0.85, 0.8))
		var p := str(shown[i]) if i < shown.size() else "0"
		text(Vector2(212 - w(p), 30 + i * 10), p, Color(1.0, 0.88, 0.45))
	_draw_bet_line(Vector2(240, 21))


func _draw_bet_line(at: Vector2) -> void:
	if bet.is_empty():
		return
	var k: Dictionary = roster[card[cur].knights[bet.slot]]
	var s := "%s ON %s AT x%.1f" % [money(bet.stake), k.name, bet.odds]
	box(Rect2(at.x - 4, at.y - 2, w(s) + 8, 12), Color(0.08, 0.06, 0.05, 0.8), Color(1.0, 0.8, 0.3), 5, false)
	text(at, s, Color(1.0, 0.88, 0.45))


func _draw_result() -> void:
	box(Rect2(110, 60, 260, 84), Color(0.08, 0.06, 0.05, 0.92), Color(0.95, 0.75, 0.3), 8, true, 2)
	var k: Dictionary = roster[card[cur].knights[res.winner]]
	draw_arms(Vector2(240, 82), 9.0, 20.0, k.arms)
	mid(240, 96, k.name + " WINS!", Color(1.0, 0.85, 0.4), 2)
	var line := "YOU DIDN'T BET"
	var col := Color(0.9, 0.9, 0.9)
	if not bet.is_empty():
		if payout > 0:
			line = "YOU WIN %s!" % money(payout)
			col = Color(0.55, 0.95, 0.5)
		else:
			line = "YOU LOSE %s" % money(bet.stake)
			col = Color(1.0, 0.5, 0.45)
	mid(240, 114, line, col, 2)
	if end_wait <= 0.0:
		mid(240, 132, "TAP", Color(0.7, 0.7, 0.72))


# ── Saving ───────────────────────────────────────────────────────────────────

func save_path() -> String:
	return TEST_SAVE if test_mode else SAVE


func _save() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"roster": roster, "coins": coins, "day": day, "card": card, "me": [me.x, me.y]}))


func _load() -> bool:
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(save_path()):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
	if typeof(d) != TYPE_DICTIONARY or not d.has("roster"):
		return false
	roster = d.roster
	for k in roster:
		for ev in Knights.EVENTS:
			k.rec[ev].w = int(k.rec[ev].w)
			k.rec[ev].n = int(k.rec[ev].n)
	coins = int(d.coins)
	day = int(d.day)
	card = d.card
	for c in card:
		c.knights = c.knights.map(func(x): return int(x))
		c.winner = int(c.winner)
	var at: Array = d.get("me", [])
	me = Vector2(float(at[0]), float(at[1])) if at.size() == 2 else PLACES.tent.at
	return true


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("play", "testing", test_mode)
	cf.save(SETTINGS)


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		test_mode = bool(cf.get_value("play", "testing", false))


# ── Updates (phones) ─────────────────────────────────────────────────────────

func _check_update() -> void:
	if http == null:
		http = HTTPRequest.new()
		add_child(http)
		http.request_completed.connect(_on_release)
	update_state = "checking"
	if http.request(Update.API, ["User-Agent: TourneyGames", "Accept: application/vnd.github+json"]) != OK:
		update_state = "failed"


func _on_release(result_code: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var rel := {}
	if result_code == HTTPRequest.RESULT_SUCCESS and code == 200:
		rel = Update.read_release(body.get_string_from_utf8())
	if rel.is_empty():
		update_state = "failed"
		return
	update_tag = rel.tag
	update_url = rel.url
	update_page = rel.page
	update_state = "new" if Update.newer(update_tag, Update.current()) else "latest"
	if update_state == "latest" and update_asked:
		update_note = 2.0
	update_asked = false


func _download_update() -> void:
	if download == null:
		download = HTTPRequest.new()
		download.use_threads = true
		download.download_file = Update.APK
		add_child(download)
		download.request_completed.connect(_on_downloaded)
	update_state = "downloading"
	if download.request(update_url, ["User-Agent: TourneyGames"]) != OK:
		update_state = "download_failed"


func _on_downloaded(result_code: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result_code != HTTPRequest.RESULT_SUCCESS or code != 200 or not FileAccess.file_exists(Update.APK):
		update_state = "download_failed"
		return
	update_state = "ready"
	Update.install()


func update_label() -> String:
	match update_state:
		"checking":
			return "CHECKING..."
		"latest":
			return "UP TO DATE" if update_note > 0.0 else "UPDATE"
		"new":
			return "UPDATE TO " + update_tag.to_upper()
		"downloading":
			var size := download.get_body_size()
			if size > 0:
				return "DOWNLOADING %d" % (100 * download.get_downloaded_bytes() / size)
			return "DOWNLOADING..."
		"ready":
			return "INSTALL " + update_tag
		"download_failed":
			return "FAILED. RETRY"
	return "UPDATE"


func update_tap() -> void:
	match update_state:
		"new", "download_failed":
			if OS.get_name() == "Android":
				_download_update()
			else:
				OS.shell_open(update_page)
		"ready":
			Update.install()
		"checking", "downloading":
			pass
		_:
			update_asked = true
			_check_update()
