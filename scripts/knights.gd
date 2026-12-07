extends RefCounted
## The knights (and dames) of the tournament: silly names, a coat of arms
## each, a temperament, hidden skills - one for each event, and a horse, a
## strength, a nerve - and their record in each event. Anyone can enter
## anything; they get a little better at what they do.

const EVENTS := ["joust", "ring", "quintain"]
const EVENT_NAMES := {"joust": "THE JOUST", "ring": "RUNNING AT THE RING", "quintain": "THE QUINTAIN"}
const EVENT_SHORT := {"joust": "JOUST", "ring": "RING", "quintain": "QUINTAIN"}
const ROSTER := 20
const START := 100  # pennies
const WAGE := 10  # every morning
const TEST_MONEY := 1000000
const MARGIN := 0.12  # the herald's cut

const SIRS := ["REGINALD", "PERCIVAL", "GODFREY", "BARNABY", "CUTHBERT", "HUMPHREY", "OSWALD", "ROLAND", "WILFRED",
	"EDMUND", "GERVASE", "HUGO", "BALDWIN", "TOBIAS", "ALDOUS"]
const DAMES := ["AGATHA", "MATILDA", "BEATRICE", "GWENDOLYN", "ISOLDE", "MARGERY", "WINIFRED", "ROSAMUND", "PETRONELLA"]
const SURNAMES := ["PUDDING", "TURNIP", "WOBBLEBOTTOM", "LONGSHANKS", "BUTTERWORTH", "MUDDLE", "FIDDLESTICKS", "GRUMBLE",
	"SNODGRASS", "BRAMBLE", "CRUMB", "HOGSBREATH", "PLUMTREE", "GOOSEWORTH", "DUNDERHEAD", "PIEFACE", "CABBAGE", "NETTLES"]
const EPITHETS := ["THE BOLD", "THE DAMP", "THE LOUD", "THE SLIGHTLY BRAVE", "THE UNSTEADY", "THE PECKISH", "OF MUDCHESTER",
	"OF GOOSE GREEN", "OF THE MARSHES", "THE LATE", "THE SNEEZY"]
## Temperaments: how they go about it (and their face shows it).
const TEMPERS := {
	"reckless": "RECKLESS",  # rides faster, hits harder, misses more
	"cautious": "CAUTIOUS",  # slower and steadier; hits softer
	"showoff": "A SHOW-OFF",  # waves to the crowd at the worst moments
	"nervous": "NERVOUS",  # wobbles under pressure, falls off on their own
	"steady": "STEADY",
}
## Heraldry: colours and metals (a colour on a metal, or a metal on a colour).
const COLOURS := ["b8282a", "2a4ea8", "2e7d3a", "6a2d82", "222226", "c05a1a"]
const METALS := ["e8c440", "f0eee6"]
const DIVISIONS := ["plain", "pale", "fess", "bend", "chevron", "quarterly", "cross", "saltire"]
const CHARGES := ["none", "none", "roundel", "star", "lozenge"]


static func make(rng: RandomNumberGenerator) -> Array:
	var names := []
	var out := []
	while out.size() < ROSTER:
		var k := make_knight(rng)
		if not k.name in names:
			names.append(k.name)
			out.append(k)
	for d in 12:  # a past: they've records already
		simulate_day(out, rng)
	return out


static func make_knight(rng: RandomNumberGenerator) -> Dictionary:
	var dame := rng.randf() < 0.35
	var first: String = (DAMES if dame else SIRS)[rng.randi() % (DAMES if dame else SIRS).size()]
	var last: String = SURNAMES[rng.randi() % SURNAMES.size()] if rng.randf() < 0.7 else EPITHETS[rng.randi() % EPITHETS.size()]
	var metal_field := rng.randf() < 0.4
	var field: String = METALS[rng.randi() % 2] if metal_field else COLOURS[rng.randi() % COLOURS.size()]
	var second: String = COLOURS[rng.randi() % COLOURS.size()] if metal_field else METALS[rng.randi() % 2]
	var tempers := TEMPERS.keys()
	var rec := {}
	for ev in EVENTS:
		rec[ev] = {"w": 0, "n": 0, "form": []}
	return {
		"name": ("DAME " if dame else "SIR ") + first + " " + last,
		"dame": dame,
		"arms": {"field": field, "second": second, "division": DIVISIONS[rng.randi() % DIVISIONS.size()],
			"charge": CHARGES[rng.randi() % CHARGES.size()]},
		"horse": ["8a5a32", "3a2a22", "d8d2c4", "a07040", "5a5a60"][rng.randi() % 5],
		"temper": tempers[rng.randi() % tempers.size()],
		"skill": {"joust": rng.randf_range(0.3, 0.9), "ring": rng.randf_range(0.3, 0.9), "quintain": rng.randf_range(0.3, 0.9)},
		"speed": rng.randf_range(0.35, 0.9),  # the horse: how fast it goes...
		"balance": rng.randf_range(0.35, 0.95),  # ...and how well it stays upright
		"strength": rng.randf_range(0.35, 0.9),
		"nerve": rng.randf_range(0.3, 0.9),
		"mood": 0.0,
		"rec": rec,
	}


## How the herald rates them at an event: wins over entries (a little hopeful
## for the untried), the last five counting as much.
static func rating(k: Dictionary, ev: String) -> float:
	var r: Dictionary = k.rec[ev]
	var base: float = (r.w + 1.0) / (r.n + 2.0)
	var recent := base
	if not r.form.is_empty():
		recent = float(r.form.count("W")) / r.form.size()
	return base * 0.5 + recent * 0.5


## The odds: what each penny bet brings back.
static func odds(roster: Array, ids: Array, ev: String) -> Array:
	var w := []
	var total := 0.0
	for i in ids:
		var x: float = exp(rating(roster[i], ev) * 2.5)
		w.append(x)
		total += x
	var out := []
	for x in w:
		out.append(maxf(1.1, snappedf((1.0 - MARGIN) / (x / total), 0.1)))
	return out


## A result: the winner's record and the rest's; everyone a little better
## at it for having done it (the winner most).
static func record(roster: Array, ids: Array, ev: String, winner: int) -> void:
	for i in ids:
		var k: Dictionary = roster[i]
		var r: Dictionary = k.rec[ev]
		var won: bool = i == winner
		r.n += 1
		if won:
			r.w += 1
		r.form.append("W" if won else "L")
		while r.form.size() > 5:
			r.form.pop_front()
		k.skill[ev] = minf(0.98, k.skill[ev] + (0.012 if won else 0.006) * (1.0 - k.skill[ev]))


static func pick(n: int, rng: RandomNumberGenerator) -> Array:
	var all := range(ROSTER)
	for k in range(all.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var tmp = all[k]
		all[k] = all[j]
		all[j] = tmp
	return all.slice(0, n)


## A day's card: five contests - jousts, the ring, the quintain.
static func card(rng: RandomNumberGenerator) -> Array:
	var out := []
	for ev in ["joust", "ring", "joust", "quintain", "joust"]:
		var n := 2 if ev == "joust" else rng.randi_range(3, 5)
		out.append({"event": ev, "knights": pick(n, rng), "done": false, "winner": -1})
	return out


## A day nobody watched (overnight): a card's worth, played out.
static func simulate_day(roster: Array, rng: RandomNumberGenerator) -> void:
	var Events = load("res://scripts/events.gd")
	for c in card(rng):
		var ks: Array = c.knights.map(func(i): return roster[i])
		var res: Dictionary = Events.play(c.event, ks, rng)
		record(roster, c.knights, c.event, c.knights[res.winner])


static func new_moods(roster: Array, rng: RandomNumberGenerator) -> void:
	for k in roster:
		k.mood = rng.randfn(0.0, 0.06)
