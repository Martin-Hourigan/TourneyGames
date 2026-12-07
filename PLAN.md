# TOURNEY GAMES - PLAN

The background research is in IDEA.md. Nothing is built yet.
Everything marked (?) is an assumption waiting on Martin's answer.

## The game in one line
A betting game in the style of the horse-racing game and SPIN CITY: a medieval tournament where knights and archers compete directly against each other. You read their form and their looks, bet with the herald's bookmaker, and watch each contest play out as a quick, funny simulation with a commentator.

## Platform
- A new Godot 4.5 project in Games/Tourney: phone, portrait, 216x384 scaled up, the same setup as Spintop.
- Its own GitHub repo, with releases and the in-game UPDATE button, like Spintop.

## You (?)
- A young commoner at the tournament with a few silver pennies, betting on the contests.
- Goal (?): enough to kit out a knight of your own (horse, armour, lance) and enter them. That's the "own a top" of this game.

## The tournament ground (?)
- **Tap-only places**, no walking:
  - the LISTS (jousting)
  - the BUTTS (archery)
  - the SPARRING RING (swords on foot)
  - the HERALD (bets and odds)
  - the ROLL OF ARMS (everyone's form)
  - the INN (sleep, which starts the next tournament day)
- **A day's card:** about 5 contests mixed across the events.

## The competitors (?)
- **About 20 generated characters**, each with:
  - a silly name ("Sir Reginald Pudding")
  - a generated coat of arms (shield colours, a stripe or chevron, a beast)
  - visible tells: armour quality, horse size, posture, expression
  - a temperament (reckless, cautious, showboat, nervous, steady)
  - hidden skills
  - form
- **Specialists (?):** knights joust and spar; archers shoot. That's fewer things to read per contest.

## The events, first slice (?)
1. **JOUST** (side-on). Two riders charge down the tilt, best of 3 passes.
   - Each pass is a miss, a glancing blow, a broken lance (a point) or an unhorsing (wins outright).
   - Outcomes come from aim, horse speed, nerve and armour, with temperament showing: the reckless go faster but miss more.
   - Funny bits: a lance shatters into splinters, a horse refuses, a knight falls off on their own.
2. **POPINJAY** (side-on). A wooden bird on a tall pole. Archers take turns shooting bits off; whoever knocks down the last bit wins.
   - Funny bits: stray arrows into the crowd's hats.
3. **SWORD SPARRING** (side-on). Two fighters in a ring; first to 3 touches.
   - Each exchange is attack, parry or dodge, decided by skill and temperament.
   - Funny bits: the referee gets clipped.

## Betting
- The herald's odds come from form, and the house keeps a cut.
- Stake buttons, as in SPIN CITY.

## Tone (?)
Funny, like SPIN CITY: daft names, a commentator, mishaps.

## Art (?)
- Drawn in code with flat shapes, as SPIN CITY is.
- Generated heraldry on shields and banners.
- Side-on for all three events.

## Build order (?), narrow and deep
1. JOUST only: the herald, the roll of arms, the joust, betting, days. Played and tuned.
2. Then POPINJAY.
3. Then SWORD SPARRING.
4. Then your own knight.


## Martin's answers (2026-12-08), now the plan
- **You:** start as a commoner (or some minor person), just betting.
  - Later: hire or buy a knight and manage them. Not in the first pass.
  - Testing: a testing mode with unlimited money where every feature can be tried.
- **Who competes:** knights can enter ANY event and get better at any of them.
  - Individual events, plus all-round events (a pentathlon-like contest across several events), so an all-rounder is worth something and so is a specialist.
  - No limit on how many events a knight does.
- **View:** side-on events for now; maybe top-down ones later.
- **Getting around:** WALK around the tournament grounds. Signing up for events and changing orders: not now.
- **Tone:** funny and ridiculous, like the horse game. If the systems get good, maybe a more serious management version later.
- **Riding or shooting yourself:** no for now. A possible future thing to look into.
- **Name:** TOURNEY GAMES.
- **Platform:** mobile, LANDSCAPE.
- **FIRST PASS (build, push, Martin tests):**
  - JOUSTING.
  - RUNNING AT THE RING ("attempting to get it in the ring").
  - The QUINTAIN ("hit the thing and not hit it too hard so they don't get whacked in the back of the head").
  - Archery and fencing: after that, built on the joust's model.

## v0.2 (built, not yet released): the contests are PUPPETS (Martin, 2026-12-08)
Martin on v0.1: "you do not understand the key part of what makes Horsey Game fun and funny. It is not a simulation of actual horse racing... They're really these funny, bouncy, physical objects that most of the time are not going very fast at all. They're pretty useless horses. We want a similar level of dodgy, puppet-like creations... We need to actually have them interact with each other."

Now (MY CALLS on the how; scripts/rig.gd, arena.gd, part.gd, painter.gd):
- **Horse:** a physics torso on a springy cushion. It hops forward, wobbles (worse balance, more wobble) and can fall over and get back up. Head and tail are floppy, the legs dangle and flail. It stops to look at butterflies and grass (slower horses more often). Speeds 40-110 px/s.
- **Knight:** a body on the saddle (a pin), kept upright by a push (nervous ones jitter), with a floppy helm and a dangling leg.
  - The lance is a real pole pinned at the hand, steered (badly) at the target.
  - A lance hit shoves the knight (harder from stronger knights; the helm harder still). Jolted more than their seat holds: UNHORSED.
- **Joust:** the horses pass through each other (either side of the tilt). Lances hit only the other knight (not horses, not lances).
  - Shield 1 point, helm 2. A lance shatters into pieces when it hits hard.
  - Unhorsed loses. 3 passes, then points; level means more passes, up to 5, then the herald's coin.
- **Ring:** a ring on a 3-link string. The tip must pass through it, and then it rides off on the lance. Clipped, it swings. 3 rounds, worth 1, 2, 3.
- **Quintain:** an arm spinning about the post top, shield below, sandbag up behind.
  - A hit is 1. A spin over 4 rad/s is a mighty blow, +1.
  - If the sandbag comes round into the knight: WHACK, nothing for that run, and maybe off they come.
- Contests nobody watches still use the quick rules in events.gd.
- Tuning script: tools/diag.gd. Tests: the `arena` section plays each contest with the puppets.
- Hard joint limits fought the balancing, so soft springs are used instead. The lance's centre of mass is at the grip.

### v0.2 revised (Martin, 2026-12-08): no distractible horses
"I don't want the horses to be distractible... all of their actions should be attempting to get them to go across the field. And then all the knight needs to do is balance on the horse and try and knock off the other guy or get the tip of the lance into the ring."
- Removed: dawdling (butterflies, grass, thinking), the show-off's wave. The quick rules lose refusing horses and waving too.
- **The horse's legs now do the going:** a gallop cycle (each leg swings back along the ground, then lifts and swings forward). Hooves touch the ground with grip, and the hooves that are down shove it along (1000 per hoof).
  - A weaker cushion holds it up partly, so it doesn't collapse.
  - Speed comes from the stride rate (11 + 9 x horse speed; reckless x1.15, cautious x0.88).
- **The knight:** balance (nervous ones wobble) and aim. Show-offs aim at the helm (more points, harder). Reckless aim wilder (x1.3), cautious steadier (x0.8).

## The HORSE LAB (Martin, 2026-12-08): horses that ACTUALLY walk
"It looks like these horses are being pulled along still. They need proper physics... gravity. They can fall over. Like QWOP, these horses need to really be able to walk/run/jump... make a standalone to test the horses, then we can add the knights sitting on them after."
Built (not released; the contests still use the old pulled horses until Martin OKs the lab):
- scripts/horse.gd: body, head on a neck, tail, 4 legs (thigh 16 + shin 18). No support force, no pulling force: gravity plus muscles only.
  - A muscle at each hip and knee turns the limb toward an angle AND the parent the other way (equal and opposite). Hooves have grip (friction 1.2).
  - Gait: each hoof follows a path (along the ground going back for `duty` of the stride, then a lifted arc forward). Inverse kinematics gives the hip and knee angles, and muscles (PD) chase them.
  - Keeping level: only through the legs on the ground (torque on the body, the reverse on those thighs).
  - Catching a tip: a swinging hoof lands further out by `catch` x tilt.
  - Speed comes only from stride, frequency and duty (a 10 px stride at 2 Hz is about 60-70 px/s, matching the maths).
- Physics at 240 ticks/s (stiff muscles shake at 120). The project is set to 240.
- scenes/horse_lab.tscn (title: HORSE LAB) has 4 lanes:
  - STEADY TROTTER (200k muscles, trot): ~55-70 px/s.
  - WEAK-KNEED (100k): ~20-26 px/s, buckles, kneels, nose-dives.
  - QUICK STEPPER (3 Hz, 9 px stride): ~40.
  - BOUNDER (front pair and back pair together, airborne): falls over.
  - Fallen or stuck: a fresh one.
- tools/horse_diag.gd: headless tuning. G='{json gait}' T=secs TICKS=n; prints distance, speed, min height, max tilt, fall time.
- Next (after Martin's look): knights on these horses (feet in the stirrups), replacing rig.gd's horse.
