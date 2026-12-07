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
