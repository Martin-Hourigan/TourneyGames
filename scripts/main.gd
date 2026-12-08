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

static var test_mode := false
var show_more := false  # (the title: the older modes shown)  # testing mode: a fortune, every contest open, its own save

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
var arena  # the contest being watched (its puppets, under the screen's own drawing)
var layer: CanvasLayer
var win := -1  # who won it (a place among its knights)
var fast := false
var lines: Array = []
var end_wait := 0.0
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
	end_wait = maxf(0.0, end_wait - dt)
	if mode == "ground":
		_walk(dt)
		_folk(dt)
	if mode == "watch":
		step_watch()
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
		get_viewport().set_input_as_handled()  # (first: a tap can change the scene, and then there's no viewport)
		tap(e.position)


func tap(p: Vector2) -> void:
	match mode:
		"title":
			var t := title_buttons()
			if t.play.has_point(p):  # the main mode: the tourney of the dead
				get_tree().change_scene_to_file("res://scenes/dread.tscn")
			elif t.more.has_point(p):
				show_more = not show_more
			elif show_more and t.medieval.has_point(p):  # (the first one: the medieval tourney)
				start_game()
			elif t.testing.has_point(p):
				test_mode = not test_mode
				_save_settings()
			elif show_more and t.lab.has_point(p):  # the horses on their own
				get_tree().change_scene_to_file("res://scenes/horse_lab.tscn")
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
				_set_speed()
		"result":
			if end_wait <= 0.0:
				_end_arena()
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


# ── Watching a contest (the puppets in the arena) ───────────────────────────

const Arena = preload("res://scripts/arena.gd")
const Art = preload("res://scripts/art.gd")
const TICKS := 240


func _start_watch() -> void:
	_end_arena()
	layer = CanvasLayer.new()
	layer.layer = -1  # (under the scores and the commentator)
	add_child(layer)
	arena = Arena.new()
	layer.add_child(arena)
	arena.setup(card[cur].event, ks_of(cur), rng.randi())
	fast = false
	win = -1
	lines = [[Knights.EVENT_NAMES[card[cur].event] + "!", 0.0]]
	mode = "watch"
	_set_speed()


## x3: time runs three times as fast (the physics steps kept as fine).
func _set_speed() -> void:
	var k := 3 if fast and mode == "watch" else 1
	Engine.time_scale = k
	Engine.physics_ticks_per_second = TICKS * k


func _end_arena() -> void:
	if layer != null:
		layer.queue_free()
	layer = null
	arena = null
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = TICKS


func step_watch() -> void:
	if arena == null:
		return
	for s in arena.said:
		lines.append([s, 0.0])
	arena.said.clear()
	while lines.size() > 3:
		lines.pop_front()
	if arena.finished and mode == "watch":
		_finish()


func _finish() -> void:
	var c: Dictionary = card[cur]
	win = arena.winner
	var w_id: int = c.knights[win]
	Knights.record(roster, c.knights, c.event, w_id)
	c.done = true
	c.winner = w_id
	payout = 0
	if not bet.is_empty() and bet.slot == win:
		payout = roundi(bet.stake * bet.odds)
		coins += payout
	mode = "result"
	end_wait = 1.0
	fast = false
	_set_speed()
	_save()


static func _ellipse(c: Vector2, rx: float, ry: float, n := 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## A coat of arms on a heater shield (centre c, half-width w, height h).
func draw_arms(c: Vector2, w: float, h: float, arms: Dictionary) -> void:
	Art.arms(self, c, w, h, arms)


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
	return {"play": Rect2(190, 136, 100, 24), "testing": Rect2(170, 166, 140, 18), "more": Rect2(170, 188, 140, 18), "update": Rect2(170, 210, 140, 18),
		"medieval": Rect2(96, 236, 140, 18), "lab": Rect2(244, 236, 140, 18)}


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
	if not mode in ["watch", "result"]:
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
	draw_rect(Rect2(0, 0, W, H), Color(0.12, 0.07, 0.18))
	draw_rect(Rect2(0, 150, W, 120), Color(0.16, 0.13, 0.12))
	for i in 9:
		var x := 30.0 + i * 54.0
		draw_rect(Rect2(x, 40, 2, 110), Color(0.4, 0.3, 0.2))
		var col := Color.from_hsv(fposmod(i * 0.17, 1.0), 0.6, 0.8)
		var wv := sin(Time.get_ticks_msec() / 300.0 + i) * 3.0
		draw_colored_polygon(PackedVector2Array([Vector2(x + 2, 42), Vector2(x + 26, 46 + wv), Vector2(x + 2, 54)]), col)
	mid(240, 70, "DREAD JOUST", Color(0.5, 1.0, 0.6), 4, true)
	mid(240, 104, "THE TOURNEY OF THE DEAD. BET YOUR SOULS.", Color(0.95, 0.92, 0.85), 1, true)
	var t := title_buttons()
	button(t.play, "PLAY", Color(1.0, 0.8, 0.3))
	button(t.testing, "TESTING MODE: " + ("ON" if test_mode else "OFF"), Color(0.85, 0.6, 0.3) if test_mode else Color(0.75, 0.72, 0.65))
	button(t.more, "MORE MODES" if not show_more else "HIDE MODES", Color(0.6, 0.55, 0.7))
	if show_more:
		button(t.medieval, "MEDIEVAL TOURNEY", Color(0.75, 0.6, 0.4))
		button(t.lab, "HORSE LAB", Color(0.75, 0.6, 0.4))
	button(t.update, update_label(), Color(0.6, 0.7, 0.85))
	text(Vector2(W - 6 - w("V" + Update.current()), H - 12), "V" + Update.current(), Color(0.85, 0.85, 0.9))
	if test_mode:
		mid(240, 258, "A FORTUNE TO BET, ITS OWN SAVE", Color(0.95, 0.9, 0.8), 1, true)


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


## Over the contest: the scores, the commentator, the speed.
func _draw_watch() -> void:
	if arena == null:
		return
	_draw_scores()
	box(Rect2(4, 228, W - 8, 38), Color(0.08, 0.06, 0.05, 0.85), Color(0.85, 0.65, 0.25), 6, false)
	for i in lines.size():
		var latest := i == lines.size() - 1
		text(Vector2(10, 230 + i * 11), lines[i][0], Color(1.0, 0.9, 0.55) if latest else Color(0.7, 0.68, 0.62))
	if mode == "watch":
		button(fast_rect(), "x3" if fast else ">>", Color(1.0, 0.78, 0.3) if fast else Color(0.8, 0.75, 0.65))


## The scores, top left: the joust's two (and the pass), or everyone's points
## at the ring / the quintain (whose run it is lit).
func _draw_scores() -> void:
	var ks := ks_of(cur)
	var h := 10.0 * ks.size() + 14
	box(Rect2(4, 18, 220, h), Color(0.08, 0.06, 0.05, 0.8), Color(0.85, 0.65, 0.25), 5, false)
	text(Vector2(10, 20), arena.label, Color(0.85, 0.8, 0.7))
	for i in ks.size():
		var lit: bool = arena.event != "joust" and i == arena.rider
		draw_arms(Vector2(14, 34 + i * 10), 3.5, 8.0, ks[i].arms)
		text(Vector2(22, 30 + i * 10), ks[i].name, Color(1.0, 0.9, 0.5) if lit else Color(0.9, 0.9, 0.85))
		var p := str(arena.scores[i])
		text(Vector2(212 - w(p), 30 + i * 10), p, Color(1.0, 0.88, 0.45))
	_draw_bet_line(Vector2(234, 21))


func _draw_bet_line(at: Vector2) -> void:
	if bet.is_empty():
		return
	var k: Dictionary = roster[card[cur].knights[bet.slot]]
	var s := "%s ON %s AT x%.1f" % [money(bet.stake), k.name, bet.odds]
	box(Rect2(at.x - 4, at.y - 2, w(s) + 8, 12), Color(0.08, 0.06, 0.05, 0.8), Color(1.0, 0.8, 0.3), 5, false)
	text(at, s, Color(1.0, 0.88, 0.45))


func _draw_result() -> void:
	box(Rect2(110, 60, 260, 84), Color(0.08, 0.06, 0.05, 0.92), Color(0.95, 0.75, 0.3), 8, true, 2)
	var k: Dictionary = roster[card[cur].knights[win]]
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
