# OpenProvinces: game design

What has been decided so far, and what is still open. Update this file
whenever a decision is made. Numbers marked *(placeholder)* are examples, to
be balanced by playtesting.

## 1. Principles

- **No pay-to-win.** Every gameplay advantage is free. Money pays for
  cosmetics, donations, or creating matches with special settings (faster,
  private): it changes the format of a match, never the power of an army.
- **It doesn't eat your nights.** A match can have a night pause, set by its
  creator: the game clock stops, nothing moves, nobody is attacked.
- **Online and offline.** The same game online against players, or locally
  against bots, with its own speed and a pause button.
- **Open source.**

## 2. Time and speed

- Each match has its own **game clock**, separate from real time, and that
  clock **is the story calendar**: the date the player reads ("14 June
  1914"). There is no other "game time". All rules are in story units:
  km per day, troops per day, one battle round per day.
- **Speed** is story time per real time: **1× = real time** (a story day in
  a real day), 10× = 10 story days per real day. The default is **24×, a
  story day per real hour**: a 3-week match covers about 1.4 years of
  story. Online the match creator picks the speed, from 1× (for years-long
  games) up to 1440× (1 story day per real minute, one battle round per
  server run). Locally the player picks 1×, 24×, 240× or 1440× on the new
  game screen, each shown with its pace ("1 story day every hour"), and can
  change it or pause at any time. A **developer speed** (24000×: a story day
  in 3.6 real seconds) exists for testing, hidden later. (Until 2026-12-31,
  1× meant today's 24×: older saves are converted when read.)
- **Online**, a server job runs every real minute and advances each running
  match by the real time since its last run × its speed: a late or missed
  run catches up. **Locally**, a timer
  in the app does the same.
- Within one advance, the engine processes **events in time order**: an
  arrival at 03:12, a battle round at 06:00, another arrival at 14:45. So a
  high speed means more events per run, never more runs, and the result
  doesn't depend on the speed.
- Later: **seasons** from the calendar: winter slows movement, mud in
  spring, harvests raise production.
- **Night pause**: one fixed schedule per match (e.g. 23:00–07:00
  Europe/Paris), chosen at creation. During it the game clock doesn't advance.

## 3. Map

- A map is a set of **provinces** connected by **roads**. The game logic
  only works on this graph, never on the province shapes drawn on screen.
- Each province has **one city**, with **x;y coordinates** on the map: where
  its troops appear and where armies stand.
- Each **road** has its own **id**, the two provinces it connects, a list of
  **points** from one city to the other (so it can curve), and a **quality**
  (speed factor: 1.0 = normal road). Its **length** is computed from its
  points. An army's x;y on a road is computed from its progress along those
  points.
- MVP and test map: one road per pair of neighbouring provinces, made of
  straight segments, quality 1.0.
- **Scale**: coordinates are in km, and cities are about as far apart as
  real towns of 1914–1918: **15–25 km** (the test map: 15 to 21 km; it was
  50–70 km, ×0.3 since). Infantry crosses such a road in under a day, and
  heavy guns (12 km) standing on it reach the cities at both ends.
- Later: **curved roads** described as **Bézier curves** in the map file (the
  format of SVG, Inkscape and Flutter's `Path`). The loader "flattens" each
  curve into many short straight segments once, so length, army positions
  and battle radius keep working on points; only map loading changes.
- Later: **several roads** between the same two provinces, with different
  qualities. Maybe later: **off-road** movement, slow (not designed; it
  would break "logic only on the graph").
- Each province has a **terrain** (plains, hills, mountains, …) that gives
  defenders a bonus, and some are **capitals**, each the starting point of a
  nation.
- **Heights** (built, `rules/heights.dart`): each city has a **height** in
  metres (`height` in the map file), and a road's point may have one too (a
  third number, `[22.5, 7.5, 500]`: a ridge or a dip). A point without one
  lies on an even climb between its neighbours that have one. A map without
  any heights is flat, and shows none. The test map goes from Southfen
  (40 m) to Midvale (400 m), with a 500 m ridge between Northwood and
  Eastholm. The engine's own test map stays flat on purpose, so its other
  tests don't depend on slopes.
- Each province has a **base recruitment** (men per day), which
  differs from one province to another.
- The map is static: it is the same for every match played on it, and kept
  separate from the match's state.
- A map is **data** (a file), not code: adding a map never needs a code
  change. This is what makes a map editor possible.
- **First map**: small and made-up, sized for the MVP (see "Players and
  matches").
- **Later: a map editor**, to draw maps and play on them. The editor and
  playing your maps locally are free (the code is open anyway); what runs on
  the official server is paid: online matches on custom maps, publishing to
  an in-game map gallery.

- **The ground** (built, `app/lib/map/land.dart`): the game's map is drawn on
  the same **contour lines** as the welcome page's (`contours.dart`), one
  every 25 m, a stronger one every 100 m, with a grid of 10 km. Maps only
  give heights in cities and along roads for now: the land between is
  worked out to pass smoothly through them, and turns into made-up hills
  further off. Only a picture, no rule uses it; the new map format will
  bring real heights everywhere.

## 4. Armies and movement

- **Two kinds of troops**:
  - **Garrisons** belong to a city: each province holds a count of troops
    per unit type. Recruits go there. A garrison defends its city and
    never moves. On the map it is a small number at the city, not a
    counter.
  - **Armies** are the centrepiece: few, **named** ("1st Army", renamable),
    listed by name in the panel. The player **raises** one in an own city by
    taking troops from its garrison. Only armies move and attack.
- **Army ↔ garrison**, explicit orders in an own city: **reinforce** (take
  N troops from the garrison) and **leave a garrison** (drop N troops into
  it). Armies **never merge automatically**: two armies in one city stay
  separate.
- **Merge** (built), an order: two or more of a player's armies become one,
  when they stand in the same city (anyone's) or are stopped on the same
  road within **1 km** *(placeholder)*; not during a battle. The **biggest**
  takes in the others: it keeps its name, place and orders. Men, guns and
  the targets they refill to add up; morale and trenches are averaged by
  men. In the panel: a tick per army in a group's list and a Merge button
  (none ticked: all), with the result or why they can't; a single army
  lists those it can merge with. Far apart: **Gather** (below).
- **Split** (built): an army standing still, out of any battle, in a city
  or on a road, gives some of its men and guns to a **new army** in the
  same place, with the next free name and the same morale, trenches and
  fire mode. The targets they refill to are shared out. The new army is
  then selected.
- **Troop target** (built): each army has a number of men it **refills
  to** from its owner's garrisons: when it stands in one of its owner's
  cities (not in a battle there), and when it passes through one on its
  way. It takes at once all it needs, or all the garrison has; two armies
  in one city share it, the first in the list served first. A new army's
  target is its size when raised (also the starting armies and rebels'
  fleeing men). Moving men by hand moves the target: leaving men in a
  garrison lowers it to what is left (or the army would take them back),
  reinforcing past it raises it. The army's panel has a **Refill from
  garrisons** switch (off: no target; on: the men it has now) and **−/+**
  by 1,000; the details say "Refills to 10k" while it is short.
- **Start**: each capital has a garrison of 10,000 infantry and a "1st
  Army" of 10,000 infantry *(placeholders)*. Two new-game options, both 0
  by default: **guns** in each 1st Army, and a **garrison in every other
  city** (owned or neutral). For now the app starts its test game with 50
  guns (about 5 per 1,000 men, as in WWI divisions) and 1,000 men per
  city, to try them.
- Later: **generals**. An army can have a general who buffs it (strength,
  morale, maybe speed). A general captured or killed costs morale (the
  army's or the nation's).
- An army's position is the **province it is in or last left**, plus, when
  it is on a road, **which road** and a **progress** from 0 (that province's
  city) to 1 (the city at the other end). In a city, there is no road.
- It is **in a city**, **moving**, or **stopped** anywhere on the road; a new
  order sends a stopped army on (or back) from that point.
- **Turning back**: an army on a road (moving or stopped) can be sent either
  way. The engine computes the fastest path from both ends of its road,
  adds the part of the road it must cover to reach that end, and takes the
  faster of the two.
- An order can send an army to a **city** or to **any spot on a road**
  (built in the engine). For a road spot it takes the fastest way, entering
  that road by whichever end is quicker (or straight along it if it is
  already on it), and stops there. An army halted on its way by a city
  battle keeps the rest of its route and its stop.
- In the app: **Move to** (built): with one of our armies selected, the
  **Move to (M)** button (or the M key) turns on choosing where it goes:
  a crosshair cursor, and a banner at the bottom of the map ("Click
  where 1st Army should go · Esc to cancel"). While it is on, the city or
  road spot under the pointer **previews** the route the army would take
  there, with a note ("To Eastholm · 2d 4h"), as a drag does (the same
  in the Add stop mode). The next click on a city or a road spot sends
  it there; Esc, or Cancel move, ends it. Without
  it, a click on a city just selects the city: a stray click never sends
  an army away. Its route is drawn to the stop and the panel says "To
  the Midvale–Eastholm road". **Drag and drop** (built): a drag
  that starts on one of the player's armies
  (dot or label) drags it, showing its route and arrival time; it drops
  on a city, or snaps to the nearest road spot within a few pixels; a drop
  elsewhere cancels. A drag anywhere else pans the map.
- **Groups** (built): dragging one of the player's group boxes, or Move
  to and a click on a city or a road spot while it is selected, sends every army in
  it there, each by its own fastest route (each army leaving a battle pays
  the pull-out cost). The note shows the slowest army's time ("3 armies ·
  To Eastholm · 2d 4h").
- **Circling** (built): **Shift+drag** draws a loop on the map (or the
  Select several button at its bottom right, then a plain drag, also for
  phones later); the player's armies whose box or spot is in it are
  selected as a group, wherever they are. On our own armies, Shift+drag
  still drags them, to add a stop. An empty loop changes nothing.
- **Gather** (built; button or G, then a click): the selected armies march
  to one city or road spot, each by its own fastest route, and merge there:
  the first one waits, the others join it as they come. An army given
  another order (even Stop), or broken, drops out. An enemy city is
  allowed, with a warning: each attacks as it arrives, and they merge after
  the battle. Move to still keeps them separate.
- **After an order** (Move to, a drop, or a stop added), the army (or
  the group) **stays selected**, so its new route shows; Move to ends
  with the order (click it again to redirect), Add stop goes on.
- **Multi-province orders**: when the player picks a far destination, the
  engine computes the **fastest path** on the graph (travel time = road
  length / quality, Dijkstra's algorithm) and stores the **roads** still to
  take as a list. When the army reaches the end of its road, it takes the
  next road in the list, with progress back to 0.
- **Stops** (waypoints, built): the player can force a route through
  chosen places. An army keeps a list of **stops still to come** after the
  end of its current route; each is a city or any spot on a road. On
  reaching the end of its route, it sets off to the next stop by the
  fastest way (turning back on a road if that is faster), without waiting.
  Its leg to the next stop starts in the next slice of `advance`, so the
  cities entered in one slice all lie on one leg (at most an hour lost per
  stop at top speed). A new order or Stop drops the stops; so does a
  retreat. An army halted by a city battle keeps them and goes on after.
  - In the app: **Shift+click** (or Shift+drop) on a city or a road spot
    adds a stop at the end of the selected army's (or group's) route; an
    army with no route is just sent there. The army's panel has an **Add
    stop** button: while on ("Done adding stops" ends it), plain clicks
    add stops; it ends when the army is no longer selected. The route line
    runs through every stop, with a dot on each one before the last; the
    panel says "To Eastholm via 1 stop", timed to the last stop.
- An army moves at the **speed of its slowest unit type**. Each unit type has
  a speed in km/day (MVP: infantry 25 km/day *(placeholder)*; later in the
  era file).
- **Big armies are slower** (not built yet): speed × a size factor, full speed up to
  20,000 men, then linearly slower down to half speed from 120,000 men
  *(placeholders)*. Later: stop players from dodging it by splitting an army
  in two, e.g. by counting all the armies of one player on the same road.
- Each engine advance adds
  `elapsed time × army speed (km/day) × road quality / road length (km)` to the
  progress. The countdown ("arrives in 2 h 15") is computed from the
  progress left; nothing else is stored.
- **Uphill is slower** (built): each 1 % of slope takes 12.5 % off the
  marching speed, down to **half at 4 %** and beyond *(placeholders)*.
  Downhill changes nothing, and **trains don't slow down**. Routes and
  arrival times count it, so the fastest way there may differ from the
  fastest way back. In the app: each city's height is next to its name, and
  a road's details give the climb and the infantry's time each way.
  Heights count in battles too (see §5, High ground), and in the guns'
  range (see §5b).
- MVP: **infantry only**.

**Road control** (`rules/road_control.dart`; built): roads aren't owned
whole, like in Supremacy 1914, but by **stretches** that move as provinces
and armies do.

- **At the start**: a road between two cities of one owner is all theirs;
  between two owners, half each. Neutral counts as an owner. Matches and
  saves from before this start the same way.
- **Cities** (built): each city's owner spreads from it along its roads at
  **5 km per story day** *(placeholder)*, over what others hold, up to the
  other city if it is theirs too, else to the middle. So a captured
  province's roads change hands little by little, not at once.
- **Speed** (built): an army marches at **80%** *(placeholder)* on a
  stretch that isn't its owner's, an enemy's or neutral, at full speed on
  its own. Arrival times, fastest routes (the bots' and retreats too) and
  road meetings are worked out from the roads as they are at that moment,
  so a countdown may shift a little when the line moves.
- **Armies** (built): the road an army marches along becomes its owner's
  right behind it, so those that follow march at full speed. Where it
  stands, the enemy's cities can't spread past it (standing in an enemy
  city, it holds all that city's roads from there); once it leaves, the
  line drifts back to the middle at the cities' pace. During a road battle
  the line stays at the battle's spot. A **broken** army neither takes the
  road nor holds it. An army cut off keeps no road behind it: the enemy's
  city there spreads up to it.
- **Shown** (built): each stretch of the road in its owner's colour, a bit
  softened, grey if neutral; hovering a road says who holds how many km.

### Railways (built)

- A **railway station** (a building: 10k money, 10k materials, 1 day) lays
  track by itself along all its city's roads, 5 km a day on each, as far
  as its owner holds the road without a break. It stops at the next city,
  which needs its own station to go on; two stations build toward each
  other. (placeholders)
- **Paid km by km** from the national stock: 700 money and 1k materials
  each (a 15 km road: about 10k and 15k). The work always leaves 5k money
  and 5k materials in the stock, for upkeep and shells; below, it waits.
  Each station can be **paused** in the city panel: no work, no cost.
- **Captured track is damaged** where the road changes hands, until a
  station repairs it, even if the first owner takes it back. Stations
  repair before they lay, on their own, at a quarter of the price and four
  times the speed *(placeholder)*. An advance outruns its trains.
- A station does nothing while damaged, unpaid, or with an enemy army in
  its city. A **captured** one starts paused: its new owner repairs the
  building, then switches it on.
- **Shown**: sleepers across the road where trains can run, red crosses
  where the track is damaged; hovering the road gives the km of each. The
  resource tooltips have a "Railways" line.
- **Riding** is automatic: on working track its owner holds, an army takes
  the train if it arrives sooner that way, at 75 km a day (3× infantry),
  guns as fast as men, no limit on men. Boarding takes 6 hours anywhere
  along the track, 2 in its owner's city with a working station, so short
  trips are made on foot. (placeholders) Routes and arrival times count it.
- It stays on board through cities and its own stops, and gets off in no
  time: where the track ends, to turn back, on Stop, or to fight (then it
  has to board again). A forced march adds nothing on a train and costs no
  morale there. A broken army flees on foot.
- Bots ride trains, and build stations (see §9, Bots).
- **Production** (built, `rules/rail_links.dart`): a city **linked** by rail
  to its nation's capital makes **+25 %** food, materials and money (not
  recruits), and the capital **+5 %** for each linked city, up to +25 %
  *(placeholders)*. Linked: a chain of roads with working track all along,
  wholly held by the nation, through cities it owns. One cut ends it for
  every city behind; without the capital, no links.
  - If the goods must change gauge on the way (no route of one gauge),
    **half** of both bonuses *(placeholder)*.
  - The city panel says whether the city is linked, and what it gives.
- **Gauges** (built): each nation's track is standard or wide. Stations lay
  their owner's gauge, and each piece of track keeps its own when it
  changes hands.
  - A station **keeps** track of the other gauge, only repaired (the
    default, also after a capture), or **converts** it to its owner's,
    damaged or not, at half the price and twice the speed of new track
    *(placeholder)*. It repairs first, then converts, then lays.
  - Armies ride kept track, but where two gauges meet they change trains:
    they board again (6 hours, 2 at a station). Routes count it.
  - Bots keep the track they capture.
  - The choice is under the station's switch, with the km and the price,
    also while the station is off. Track of the other gauge than the
    player's has purple sleepers; hovering a road gives its gauge.
  - Chosen on the **new game screen** (built, for games on this device):
    "Same for everyone" (the default: all standard) or "Each nation its
    own", with your gauge; the bot has the other one. The screen also asks
    your nation (the bot plays the other) and how to win (see Victory).

## 5. Recruitment

"Recruitment" is men joining the army. "Production" is kept for the
economy (see Open questions).

- Troops are counted in **men** (e.g. a garrison of 10,000 infantry), shown
  short ("10k", "9.6k", "850"). Combat removes men, which lowers morale
  until an army breaks and retreats.
- Each owned province **with a working recruitment office** (see
  Buildings), not paused by its owner, recruits infantry every day:
  `province base × (own capital ? 3 : 1) × morale / 100 × (occupied ? 0.25
  : 1) × (barracks ? 1.5 : 1)` *(placeholders)*. "Own capital" is the
  capital its owner picked: a captured enemy capital recruits its base
  only. "Occupied" means an enemy
  army stands in the city: it still recruits, with a strong malus.
- The **base recruitment differs per province**, set in the map, in men per
  day (e.g. 300 to 500 *(placeholders)*): rich and poor provinces are worth
  fighting over differently.
- **Continuous**: fractions add up and each man joins as soon as he is
  whole, not once a day.
- Recruits join the **province's garrison**. Neutral provinces don't
  recruit.

## 5b. Economy (decided, not built yet)

- Three **raw resources**: **money**, **food** and **materials**.
- **Every province produces a bit of each**, per story day, in different
  amounts. Continuous, like recruitment.
- **One national stock** per resource and player: what every province
  produces goes into it, and it is spent anywhere at once (no transport).
- **Men stay free**: recruitment doesn't cost resources. Resources buy the
  rest: **buildings first** (in the MVP), later other unit types and
  technology.
- **Upkeep from the start**: each man in an army eats **1 food per story
  day** (garrisons are fed by their city), so amounts read directly: a 10k
  army eats 10k food a day. With an empty food stock, armies lose morale
  every day (−10 a day *(placeholder)*).
- **Buildings and guns have an upkeep** too, taken a little at every
  step after production and food *(placeholders)*:
  - Every building costs **1 %** of its build cost **a day**, for every
    level it has: a recruitment office 50 money + 50 materials, a level 1
    factory 200 + 200, a level 3 one 1.4k + 1.4k. Damaged ones cost
    nothing.
  - Paid **all or nothing**: when the stock can't pay its buildings, **none
    of the nation's buildings work** (no bonus, no recruiting, no guns
    made) and it pays nothing, until it can again (`ProvinceState.unpaid`).
  - Every gun costs **20 money a day**, in an army or kept in a city, from
    what's left after the buildings; if the money runs short, nothing more
    happens for now.
  - **Shells**: every gun firing uses **100 materials a day**, paid hour
    by hour when the hour is planned: in a battle every gun of a side
    (armies and the city's own), in a barrage the firing army's. Short of
    materials, the side pays what it has and its guns count (battle) or
    kill (barrage) at that share; with none, it fights with men only.
    Paid in planning order; neutral guns fire free. 50 guns firing all day
    cost 5k materials.
  - The **resource bar**'s change per day counts every cost: food, the
    buildings (not while unpaid: they take nothing then), the guns and
    the shells fired now. Hovering a resource shows its parts
    ("Production +9k/day", "Buildings -650/day", "Guns -1k/day",
    "Shells -5k/day"). Red warnings follow while they last: "Buildings
    stopped: upkeep unpaid", "Short of shells: guns fire at 40 %" (the
    lowest share paid this hour).
  - **Before firing**: the move preview's guns line and the Bombard
    dialog forecast the shells, counting the planned guns as firing (even
    those that only return fire) on top of those firing now. Nothing is
    said while the materials don't fall; else "shells for ~3 days, then
    60 %" (60 %: the share the income pays once the stock is empty), or
    "no shells: 60 %" when it already is, and the damage per day shown is
    then lowered to that share.
  - Events (with a toast for their nation): "Westmark's buildings
    stopped: upkeep unpaid", "Westmark's buildings work again"
    (clicking one selects the capital). In the city panel and on the
    map, a stopped building is **amber**: "Factory, level 2 of 3:
    stopped, upkeep unpaid"; it can still be raised a level.
- A province's daily amounts come from its **terrain's mix × its base**
  (the same base as recruitment), with the **same modifiers as
  recruitment**: × morale / 100, × 0.25 while an enemy army stands in the
  city, × 3 for its owner's own capital *(placeholders)*.
- Terrain mixes, per man of base, per day *(placeholders)*: plains food 12
  · materials 4 · money 6; hills 6 · 10 · 6; mountains 3 · 14 · 4; forest
  6 · 12 · 4; urban 3 · 4 · 14. A plains capital with a base of 500 makes
  18k food, 6k materials and 9k money a day.
- A nation's stock starts with **3 days of its production**
  *(placeholder)*.
- Hunger is gradual: armies lose 10 morale a day × the share of the food
  they need that the stock can't cover (half missing: −5 a day). Every
  army of that nation, wherever it is; resting in a city (+10) at best
  makes up for it.
- Built: stocks and production (`GameState.stocks`, `rules/economy.dart`),
  food upkeep (`rules/upkeep.dart`), and a **resource bar** under the map:
  each stock and its change per day ("Food 59.4k +9.8k/day", food net of
  what the armies eat), in red when falling.

### Buildings

- Paid from the national stock (money and materials) when its
  construction **starts**, built in a city that belongs to the player.
- **Levels** (built): the barracks, fortress, farm, market, mine, sawmill
  and factory go up to **level 3** *(placeholder)*; the recruitment office
  has one (it is an on/off switch). Each level **costs and takes ×2** the one before
  *(placeholder)*: a farm is 10k / 5k and 1 day, then 20k / 10k and 2
  days, then 40k / 20k and 4 days. Each level **adds half the bonus** of
  the one before *(placeholder)*: a farm gives +50 % food, then +75 %,
  then +87.5 %; a fortress ×1.2, ×1.3, ×1.35. Each order is one level;
  the next ones can be queued ahead. The events say "Westmark built
  the farm's level 2 in Northwood".
- **Building takes story time**, and a city builds **one thing at a time**;
  the panel shows the countdown and a progress bar.
- **Queue**: ordering while the city is busy (or the stock is short) puts
  the order in the city's queue, any length; the next starts, and is
  paid, when the one before is done and the stock can pay it ("waiting
  for money" until then). Ordering a building again queues its next level
  (after its repair, if damaged). A waiting order can be cancelled
  (nothing was paid): the higher levels of the same building go with it.
  A capture loses the queue.
- **Faster construction**: "Speed up" halves the time left, "Finish now"
  ends it at once (with its event). Price, in money only: 2 × the
  building's money cost × the share of its whole time cut *(placeholder)*;
  so Speed up costs half of Finish now at that moment. Bots don't use it.
- The first buildings (cost in money / materials, time) *(placeholders)*:
  - **Recruitment office** (5k / 5k, 1 day): a city **recruits only with
    one**, and its owner can **pause** its recruitment there (recruits eat
    once they join an army). Capitals start with one.
  - **Barracks** (15k / 10k, 2 days): +50 % recruits in that city.
  - **Fortress** (5k / 20k, 2 days): the city bonus in battles ×1.2
    (×1.25 → ×1.5). Bots count it too.
  - **Farm** (10k / 5k, 1 day): +50 % food from that province.
  - **Market** (5k / 10k, 1 day): +50 % money from that province.
  - **Mine** and **sawmill** (10k / 5k, 1 day each): more materials from
    that province, by terrain, mine / sawmill: mountains +75 / +20 %,
    hills +60 / +30 %, forest +20 / +75 %, plains +20 / +30 %, urban +10 /
    +10 %. A city can have both, their bonuses add up. A bot short of
    materials (under 20k) builds the better one where it adds the most.
    Railways raise production too (see §4, Railways).
  - **Factory** (20k / 20k, 2 days): makes **guns** (see Guns below);
    level 1 makes a gun every 12 h, each level twice as fast (6 h, then
    3 h).
- When a city is **captured** (or rebels), its buildings are **damaged**,
  every level: they give nothing until the new owner **pays a repair**
  (half the cost and half the time of all its levels together, in the
  city's one construction slot; it brings all its levels back). A
  construction in progress is lost, with what was paid, and the queue
  too.
- Event when one is done: "Westmark built a fortress in Northwood",
  "Westmark repaired the barracks in Northwood".
- Built so far (engine): the rules (`rules/buildings.dart`: `orderBuild`,
  `buildProblem`, constructions finished in `advance`, damage on capture),
  every building's effect, and `setRecruitmentPaused`. A captured city
  doesn't recruit until its office is repaired.
- **City panel** (one of your cities selected): a Recruitment switch (with
  an office), then the five buildings as round icons: **green** built,
  **orange** being built (a ring shows its progress) or queued (outlined),
  **grey** damaged, **red** not built. Hover: its name; click: its
  details below: its level ("Farm, level 1 of 3: working") and what it
  gives ("Gives +50 % food"), the next level's gain, cost and time with
  Build / Build level 2 / Repair (or "Queue: build" when busy; disabled
  with the reason as tooltip), or the progress bar
  with Speed up / Finish now, or Cancel for a queued one. A
  **double-click** on an icon orders it at once: build or repair it, or
  queue it when the city is busy (nothing if it can't be ordered). Then
  the QUEUE.
  A small number on the icon shows its level. The details show
  "Buildings: Recruitment office, Farm 2, Fortress (damaged)" and
  "Building: Farm 3, ready in 1d 4h" (names carry the level from 2 on).
- **Map**: by each city, its built (green), damaged (grey) and building
  (orange, with a progress ring) icons, each with its level as a small
  number; queued and missing ones only in the panel.
- Bots build too (see §9, Bots), only what starts at once: they queue
  nothing. Their capital's fortress goes up the levels; other buildings
  stay at level 1 for now.
- *Later*: **ports** (with sea movement), and factories making other
  unit types (tanks...).

### Guns (artillery, steps 1 and 2 of 3)

- A **factory** lets its city make guns (later other things too). Each
  city has a **gun target** (`targetGuns`, 0 at first), set by its
  owner: a working factory makes guns **while the city has fewer**, one
  at a time, each paid from the stock when it starts, 2k money + 3k
  materials *(placeholders)*, and done after **12 h** at level 1, **6 h**
  at level 2, **3 h** at level 3 *(placeholders, to tune)*: 2, 4 or 8
  guns a day. The next
  starts when the one before is done (none lost between advances); with
  a short stock the factory waits. A gun being made goes on if the
  target is lowered. (Replaces the batch orders and their queue.)
- Guns are **kept in the city** (`ProvinceState.guns`), apart from the
  garrison's men. Event when the city reaches its target, not per gun:
  "Northwood has its 10 guns" (a toast for its owner).
- When a city changes hands (**captured**, or **rebels**), its new owner
  takes **50 %** *(placeholder, to tune)* of its guns, rounded down; the
  rest are lost, and so are the gun being made and the target (back to
  0). The factory is damaged like any building.
- The city panel's **GUNS** part: the guns in the city, "Keep in the
  city: − n +" (set at once), what a gun costs and takes, the gun being
  made (progress bar) or "Waiting for money". The details read "Guns: 4
  of 10" and "Making a gun, ready in 2h". Bots build one in their
  capital and set gun targets (see Bots).
- **Armies have a gun target** too (`Army.targetGuns`): standing in or
  passing through one of their owner's cities (no battle there), they
  take its guns up to it (what the city has, if fewer) and leave any
  above it there, with their troop refill; several armies in a city are
  served in list order. The factory then refills the city to its own
  target (no reserve: armies may take every gun). It starts at the guns
  the army has (a new or fled army: 0), and taking or leaving guns by
  hand moves it to the new number; null: the army neither takes nor
  leaves guns. The army panel, under the troop target: a switch
  "Resupply guns in its cities" (on: at the guns it has), "Keep 4 guns −
  +", and "Short of 2: it takes them in its own cities" or "1 above: it
  leaves them in its next own city". The details show "2 → 4" by the
  gun icon while its guns differ.
- **Guns in armies** (step 2, built): an army standing in one of its
  owner's cities **takes** guns from it, or **leaves** them there (side
  panel pickers); a disbanded army leaves its guns in the city. They are
  counted apart from men (`Army.guns`; units stay men), need no upkeep,
  and an army always has men (guns need crews).
- An army with guns marches at **15 km a day** *(placeholder)* (infantry
  25), forced marches ×1.5 on top.
- In battle a gun is worth **100 men** *(placeholder)*: a troop's
  strength is `(men + guns × 100) × morale / 100 × bonuses × luck`. A
  city's own guns fight **with its garrison** (at the city's morale; not
  without men). Guns are **lost in step with men**: losing 10 % of its
  men loses 10 % of its guns, the fractions adding up (`gunWear`) until
  they make a whole gun; a destroyed or surrendered army loses them all.
  Losses are still counted in men.
- Shown: the army box's **symbol** says it has guns (see §8c, Army
  counters), the details "4 guns", the hover
  card "1st Army: 10k, 4 guns", the battle lines "Westmark: 10k + 4
  guns". (The battle report's cards and chart stay in men.)
- Step 3: **fire at range**, in three pieces, all built: 3a the rules,
  3b the map, 3c the numbers (damage on the map, "Under fire" in the
  details, shelling events).
  - An army's guns fire at **enemies within range**: other players'
    armies, and the garrisons of other players' and neutral cities.
    Distance in a straight line; the range is **12 km** *(placeholder)*,
    like heavy guns of 1914–1918 (field guns reached 6–11 km); later,
    technology may raise it.
  - **Heights** (built): the range is **1 km longer per 100 m** the guns
    stand above their target, up to **15 km**, and as much shorter below
    it, down to **9 km** *(placeholders)*. The damage falls evenly to none
    at that range, so high guns also hit a bit harder at any distance.
    Both sides may differ: one can shell the other out of its reach.
  - The damage **falls evenly with distance**: full at 0 km, half at 6,
    none at 12. Full damage: a gun kills its worth (100 men) per story
    day, a bit more than a battle's pace; × the army's morale / 100 × luck
    *(placeholders)*. So 5 guns 6 km away kill some 250 men a day.
    Planned hour by hour like a battle (a **barrage**: the hour's men
    worked out when it begins, taken off gradually), so the same men
    fall whatever the frame sizes. The fraction of a man left over each
    hour carries into the next, so weak fire (1 gun at 11 km: some 8 men
    a day) still kills in time.
  - **Cover**: fire at troops **in a city** (its garrison, and every army
    standing there, whoever owns it) is divided by the city's defence
    bonus in battle: city ×1.25 × terrain × fortress. A plains city
    −20 %, a hills one −33 %, a plains city with a level 1 fortress
    −33 %, a mountain city with a level 3 fortress −58 %. The move
    preview, the "Firing at" / "Under fire" lines and the Bombard popup
    count it ("~4k/day, cover −20 %"). Later: howitzers get a bonus
    against cover.
  - **Trenches**: an army standing still **on a road** (in a battle there
    too) **digs in** (`Army.dugIn`, 0 to 1), fully in **2 days**
    *(placeholder)*: its cover grows evenly up to **×1.5** (−33 %, like
    a hills city). Marching, or entering a city, starts it again from 0;
    no trenches in cities (they have their own cover). In a **battle**
    its strength is × the same factor, as a city's defender's is. The
    details read "Dug in: 50 %, cover −20 %", then "Entrenched, cover
    −33 %"; on the map a brown zigzag under the army, darker as it
    deepens.
  - It fires only **standing**: not while marching, nor in a battle
    (there its guns fight with its men). It fires at the **nearest**
    target its mode allows (ties: the larger); it keeps that target for
    the hour, unless the target is gone, out of range or no longer
    allowed.
  - **Fire modes**, per army: **Fire at will** (any enemy within range),
    **Return fire** (the default: only at armies whose guns fire at it),
    **Hold fire** (never). Set in the army's panel, for an army or a
    group with guns: "Guns fire (range 12 km)", a 3-way switch of icons,
    each named by its tooltip (none lit for a group whose armies differ);
    no key for now. A new mode stops
    the barrage at once, and the next advance fires again if it allows.
  - **Bombard**, an order for an army or a group with guns: the
    **Bombard** button, under the march orders, then a click on the
    target on the map (an enemy army, or a city with a hostile garrison;
    Esc cancels). A popup asks **from how far**: a slider from 0 to
    11.5 km on the flat (up to 14.5 km if a road runs high enough above
    the target, less if all of them are below it) by half km, showing the target, how far it is now, and
    "6.0 km · 50 % damage · ~250 men a day (5 guns)". It starts at
    **6 km**, then at the last distance chosen (kept between runs).
    Each army then goes to the **soonest spot that far** from the target
    (where a road crosses that circle; it stays if already that close),
    counting only spots its guns reach the target from; if there are none
    that far, it goes closer, half a km at a time, and the popup says so,
    and fires at **that target, locked**: before any other, whatever its
    mode (Hold fire becomes Return fire). It does not chase a target that
    moves away; it drops the order once the target is gone. Any move
    order or a new fire mode cancels it. The panel says "Bombarding
    Midvale".
  - **On the map** (3b): the selected army with guns shows its **range
    disc**, in its owner's colour, strong at the centre and fading to
    nothing at the edge as the damage does, with a thin ring at half
    damage; hovered armies' discs are lighter. The disc is the range on
    the flat (12 km); **in amber**, what the selected army's guns
    really reach, higher or lower: the stretches of road (`reachOn`),
    stronger the more harm, and a ring around each enemy in range. While choosing where an
    army with guns goes (a drag, Move to), its disc and reach show **where it
    would stop**, or under the pointer while there is nowhere to go there
    (its height then from the drawn land, below), and the note by the pointer adds what its guns would hit from
    there: the nearest enemy within range and the men a day, e.g.
    "Guns: Midvale 1k at 8.0 km, ~170/day" (or "nothing in range"),
    with " if fired on" for return fire, or "Guns: holding fire". Every
    barrage shows as an
    **arc** from the guns to the target, bowed upward, in the firer's
    colour, its dashes running toward the target, thicker and stronger
    the nearer; and a **puff** at the target. They move only while the
    game runs. Our boxes not on the default mode carry a mark on their
    top right corner: a **red crosshair** (at will) or a **grey sign**
    (hold fire); not shown on other players' boxes.
  - **In the details** (3c; hover card and side panel): a firing army
    says "Firing at: Midvale, 6.0 km, 380 killed (~250/day)"; a shelled
    army or city one line per army firing at it, "Under fire: Westmark's
    1st Army, 6.0 km, −380 so far (~250/day)". The rate is from the
    firer's guns and morale now; the count is since it began firing at
    that target.
  - **Damage on the map** (3c): the men killed rise from the target as a
    red number with a white halo ("−120"), summed per target and shown
    at most once a real second (so at every game speed), rising and
    fading over 1.5 s; numbers in the air finish even when paused.
    Battles show theirs the same way (see 7): at the battle (the city,
    or the swords on a road), one number per side, spread left and
    right, white with a halo in the side's colour.
  - **Shelling events** (3c): a shelling (one army firing at one target
    since one time; its hours go on) leaves two events, "Westmark's 1st
    Army shells Midvale" when it starts, and when it ends (target gone,
    out of range or no longer allowed, a new target, the army moving,
    gone or holding fire) "… stopped shelling Midvale: 1.2k men in 5h".
    Every shelling, even a short one. In the events list under Battles,
    about both sides, in the colour of who shells; a toast only when
    someone starts shelling us. They keep the armies' names (a shelled
    army is often gone by the end).
  - A target loses men, its guns in step with them, and (an army) morale
    as in a battle; an army shelled to its last man is destroyed.
    Shelling never takes a city: that needs an army in it.
  - Open: whether city guns fire at range, defence bonuses against range
    fire (forts, terrain), whether shelling can break an army, the
    bots' fire modes.

## 6. Capture, morale and rebellion

- An army entering a province takes it if it is **undefended**: no enemy
  army standing in the city and no garrison (neutral provinces start with
  none, unless the match gives every city a garrison, see §4). Provinces
  passed through on the way are taken too. A defended province needs
  combat first.
- Its recruitment in progress is lost (reset to 0).
- A newly taken province starts at **low morale** (20 *(placeholder)*).
- Every owned province's morale **drifts toward a target**, 5 points per
  story day *(placeholder)*, without passing it. Neutral provinces don't
  drift: they stay at **50** *(placeholder)*, a militia's morale.
  - A **home** province (its owner held it when the match began) aims at
    100.
  - A **captured** one aims at 40 + 60 × the share of its neighbours (the
    provinces across its roads) its owner holds *(placeholders)*: 40 alone
    in enemy land, 100 surrounded by its owner's provinces.
  - Either aims 20 lower *(placeholder)* while an enemy army stands in it,
    in a neighbouring city or on one of its roads.
- At each story midnight, a captured province below 30 morale
  *(placeholder)* may **rebel**: a chance of (30 − morale) % *(placeholder)*,
  rolled with the match's seeded luck. A rebel province loses its recruits
  and goes **back to its previous owner** (neutral if it had none), at
  morale 50 *(placeholder)*. Half its garrison *(placeholder)* **flees** as
  a new army of its owner, beaten (morale 10 *(placeholder)*), to the
  owner's nearest city; the rest is lost (all of it if the owner has no
  city to flee to). Event: "Southfen rebelled against Westmark, back to
  Eastholm; 1.2k men fled to Westmark". (Later: rebel armies,
  independence.)
  - *Later*: who a rebel city goes to should depend on several criteria:
    back to its previous owner, or staying a **rebel city** that belongs to
    no one, with a fixed rebel garrison (it doesn't recruit) that must be
    attacked to be taken back.
  - No rebellion while one of the owner's armies stands in the city, while a
    battle is fought in it, or in a home province.
- The province panel shows "Owner: Westmark (conquered)", "Morale: 20,
  rising to 70" and, when there is one, "Rebellion risk: 10 % a day".

## 7. Combat

**In a city** (built first):

- A battle starts in a city that holds **two or more sides**: the city's
  garrison fights for its owner, and every army standing there for its
  player. A **neutral** city's garrison defends too, as its own side,
  "Neutral" (grey); beaten, the city is taken as usual, holding, it stays
  neutral. Bots weigh it like any defended city. Everything standing in
  the city at each step takes part: reinforcements join, armies that
  leave drop out.
- **On the map**, each side's dead rise from the battle as a number,
  once a real second at most ("−120", white on the side's colour, the
  sides spread left and right; see Damage on the map in 5b).
- An army **entering** a defended city (enemy garrison or enemy army)
  **stops there**, even if it was only passing through. It **keeps its
  route** and carries on by itself once the battle is won.
- Fighting is **continuous**, planned in fixed **steps of 1 story hour**
  (the first planned at once): at the start of each hour the engine works
  out what every troop will lose over it, then takes those men off
  **gradually**, so numbers drop smoothly on the map like a march. After
  x % of the hour a troop has lost round(x % of its planned loss): the
  same men at the same story time whatever the frame sizes, so every
  device and the server get the same result. The planned loss is not
  capped at the men there now (men recruited during the hour fall too); no
  troop ever loses more men than it has.
- The hour is **planned again at once** when the troops change: an army
  arrives, is destroyed, breaks or is pulled out.
- At each step, every side deals damage from its **strength**:
  `men × morale / 100 × defender bonuses × luck`. An army uses its own
  morale, a garrison its province's morale (a freshly taken city defends
  badly). Defender bonuses, for the city's owner (or its neutral
  garrison) only: city ×1.25, terrain plains ×1, forest ×1.1, hills ×1.2,
  urban ×1.3, mountains ×1.4. Luck ×0.8 to ×1.2, drawn for each side at
  every step. *(all placeholders)*
- **High ground** (built, `rules/high_ground.dart`): troops above an enemy
  fight up to **+25 %** better against it, in full from a **4 % slope**
  and in proportion below (+12.5 % at 2 %) *(placeholders)*. Each troop's
  bonus is averaged over its enemies by their men.
  - **On a road**: the average slope between where the two armies stand.
    One on each side of a ridge, at the same height: no bonus.
  - **In a city**: the average slope of the last 2 km *(placeholder)* of the
    road each attacker came along (an army keeps it as `cameBy`). A climb
    gives the bonus to the defenders, on top of the city, terrain and
    fortress; a descent gives it to that attacker. Attackers have none over
    each other.
  - Bots count it when they choose a city to attack. Battle details show it
    ("high ground +13 %").
- A side kills **75 % of its strength** in enemy men per story day, so
  1/24 of that per step *(placeholder)*: 10k against 10k lasts about a
  day (it was 25 %, 2 to 3 days, before the map was made smaller, see §3
  Scale). Losses are shared
  out over the enemy's troops in the city (armies and garrison) in
  proportion to their size. With three or more sides, each side fights all
  the others, its damage split over them by size (alliances later, with
  diplomacy).
- Losses lower **army morale**: losing x % of its men costs 1.5 × x points
  *(placeholder)*, falling along with its men. Below **25** an army
  **breaks**, at the moment it happens (mid-hour too): it leaves the battle
  and
  retreats to the nearest province of its own, or surrenders (is removed) if
  it has none. Garrisons never retreat: they fight to the last man.
- A player can **pull an army out** of a battle with a move order, for a
  morale cost (−10 *(placeholder)*).
- The battle ends when one side is left. If it is an attacker, the city is
  now undefended and is captured as usual.
- A battle adds up the losses of each side: a **recap** at every **story
  midnight** (the first day may be short) and when it ends ("Day 2 at
  Midvale: you lost 2.4k, enemy lost 3.1k"), for the events list.
- **Events** (kept in the game state for the whole match): battle
  started, daily recap, battle ended (winner, total losses), city
  captured, army broke (and where it retreats), surrendered, destroyed.
  MVP: everyone sees every event; with fog of war, only their own.
- Luck uses the match's **random seed**, so the same state and orders always
  give the same result (replays, tests, bots).
- MVP timing: a battle starts at the end of the advance in which the armies
  met; its steps then run at their exact story times. Exact event order
  within one advance (needed on the server at high speed) comes later.

**On a road** (step 9.3c; meeting and fighting built, joining and map
display next):

- Every army has a **reach** along roads: 0.5 + log10(1 + men / 1000) km
  *(placeholder)*: 1k men 0.8 km, 10k 1.5 km, 100k 2.5 km. Two **enemy
  armies on the same road meet** when they are no further apart (in km
  along the road) than their reaches added up, moving or standing.
- The engine works out the **exact moment** they come within reach, not
  only whether they are at the end of the advance; an advance is worked
  out in **slices of at most 1 story hour** (built), so armies can't pass
  each other unseen. Both stop where they were at that moment, the battle
  starts then, **halfway between them**, and fights like a city battle.
  MVP: an army that enters a road during a slice is only checked from the
  next slice (up to 1 story hour late).
- Armies already within reach meet at once, unless moving apart (pulled
  out, turned back).
- **Cornered** (built): a broken army (morale under 25) looks for no fight,
  but can't pass through an enemy. One in its way stops it: an army, a road
  battle with an enemy ahead, or a defended city. So does one that catches
  it up from behind (within 0.1 km *(placeholder)*). It then **fights to
  the end**, at the morale it has: it can't break again, so it wins through
  and marches on, or is destroyed. An army that breaks in a road battle
  with an enemy on its way back is cornered too. Two broken enemies avoid
  each other.
- The **owner of the nearer province** (the road's end closer to the
  battle) gets a ×1.1 bonus *(placeholder)*; no city or terrain bonus on
  roads for now. Events name that province.
- A **broken** army **turns back the way it came**, toward the city it
  left. When the battle ends, the armies it stopped on their way **march
  on** along their route; armies that were standing stay.
- Any army on a road battle's road (friend or enemy, a third player too)
  **stops and joins** it at the exact moment the battle's spot comes
  within its own reach (built). If it was marching, it marches on after
  the battle; the hour is planned again from that moment, with it.
- **Shown** (built): red crossed swords on the road at the battle's spot
  (army boxes keep clear of them). Hovering them shows the battle in the
  panel ("Battle near Midvale", the road, its sides); clicking them
  selects it, or, with one of the player's armies or groups selected,
  sends them to the spot to join. Its armies read "Fighting on the road
  near Midvale" (", then to Eastholm" if it stopped them on their way).
  Road battle events carry their road and say "near Midvale".
- An army **rests**: standing in one of its owner's cities, not fighting,
  it regains 25 morale a day *(placeholder)*, up to 100.
- A **forced march** (built): an army marches **×1.5** *(placeholder)*
  faster (travel times, the route preview and road meetings all use that
  speed), and loses **15 morale per day of marching** *(placeholder)*;
  standing still costs nothing. It ends by itself at the **end of the
  route** (its last stop; not while a battle holds it up), on **Stop**,
  or when the army is **exhausted**: at morale **30** *(placeholder)* it
  marches on at a normal pace, with an event (a toast for its owner).
  Forcing alone never breaks an army, and one at 30 or below is too
  tired to start. It may be set before a route is given: it then lasts
  until the end of the next one. Ordered with the panel's **Forced march
  (F)** button (for a group: all its armies); the army's details read
  "Morale: 85, forced march", and its box on the map carries an orange
  **runner** mark on its top left corner. Bots don't use it yet.

**Later**:

- **Buildings** in cities, paid for with the economy, including
  **fortresses** that raise the city bonus (as in Supremacy 1914).
- Army morale also drops on long marches far from home.

## 8. Match settings

Chosen by the match creator:

- **Era**, later (see below)
- **Speed** (1× to 1440×; the default 24×, see §2)
- **Night pause** schedule, or none
- **Victory**: any combination of all capitals (the default), holding X % of
  provinces, holding X % of the points, or a maximum duration in **real
  time** (later; then the most points win); the first condition reached ends
  the match
  - Built in the engine (`rules/victory.dart`): a nation with **no city and
    no army left** is defeated, for good (a city that rebels against its
    conqueror goes neutral, not back to it). The **last nation standing**
    always wins, at once.
  - All capitals and the two shares win once **held for 1 story day**
    without a break *(placeholder)*: everyone gets an event when it
    starts, and when it is stopped.
  - Once won, the match is over: no time, no orders; one can still look
    around. Online, the server marks it finished.
  - **Shown** (built): who is about to win, with the real time left, on
    a card at the top of the map; at the end a window says who won, how,
    and what each nation has left. It opens by itself once, then from
    "Match over" in the bar. A finished match still opens from My games.
  - Chosen on the new game screen (built): all capitals (on at first),
    a share of the provinces (60, 80 or 100 %), and a share of the points
    (60, 70 or 80 %). Later: the duration.
- **Points** (built, `rules/points.dart`; all values *placeholders*): a city
  10, any nation's capital 10 more, each building level 2 (none while
  damaged), 1 per 2,000 men, 1 per 20 guns
  - What counts is the **share** of all the points on the map, the neutral
    cities' included, so no map needs a target of its own (Supremacy also
    shares out a fixed pool). On the test map a nation starts with 45 %.
  - The player's share is in the top bar of every match; a click opens
    every nation's points and what gives them.

**Eras** (later): the same game in different periods, e.g. medieval
(infantry, archers, cavalry…), Napoleonic (line infantry, artillery…),
First World War. Only the **troops** change: the map, movement, recruitment,
morale and combat rules stay the same. An era is **data**, like a map: a file
listing its unit types and their stats, so adding an era needs no code
change. Each era also sets the **calendar's start date** (e.g. medieval
1200, First World War 1914).

An army holds a **count per unit type** (e.g. `{infantry: 80, archers: 40}`).
The MVP uses this shape with a single type, `infantry`, so eras need no
rewrite of armies, recruitment or combat. How unit types fight each other is
designed with the first era that has several.

## 8b. Players and matches

- **Size**: start small, e.g. 4–8 players on 40–60 provinces *(placeholder)*:
  easier to balance and to fill. Bigger maps later.
- **Start**: a match starts at a fixed time set by its creator.
- **Nations**: first come, first served: players pick a free nation on the
  map. Nations are alike in rules and start with the **same number of
  provinces**, but those provinces produce different amounts (as in
  Supremacy 1914). In the engine, a player's nation is the capital they
  picked.
- **Nation look**: each nation has a default name and flag (icons). Players
  can customise them (name, flag) and how their units are displayed, as
  **premium cosmetics**: they change the look, never the power.
- **Eliminated players** stay as **spectators**.
- **Joining**: players can join a match that has already started, taking a
  free nation or one run by a bot.
- **Inactive players**: a bot takes over their nation after a while without
  logging in (e.g. 2 days *(placeholder)*); the player gets control back when
  they return.
- **Fog of war**, in stages: the MVP shows everything; then each player sees
  their own provinces and their neighbours; scouting (spies, cavalry) later.
- **Diplomacy (MVP)**: minimal, war or peace between each pair of players.
  Alliances, shared vision and trade later.
- **Communication**: none in the game at first (Discord meanwhile).

## 8c. Screen and orders

**Two map views**, reading the same engine data, with a toggle:

- **Graph view** (built first): provinces as nodes at their cities, roads as
  lines between them (several roads between two provinces as several
  slightly curved or offset lines). Also the **lite mode** for low
  connectivity and small screens: it only needs provinces and roads, a few
  kilobytes.
- **Full view** (later): province shapes filled by owner, roads, labels and
  armies on top. Needs the province shapes file, which can be large.

MVP look: **flat coloured provinces**. Main screen (desktop; on a phone the
side panel becomes a bottom sheet):

```text
┌──────────────────────────────────────────────────────────────────────┐
│ OpenProvinces · Match "Test 1"   Day 3 14:20  ▶ 4×   ☾ pause 23–07   │  top bar
├────────────────────────────────────────────────┬─────────────────────┤
│                                                │  SELECTED           │
│      ┌──────┐                                  │  Army of Valmora    │
│      │  ●   ├────┐      ┌───────┐              │  ⚔ 120 infantry     │
│      │Valmora│   │      │   ●   │              │  Morale ████░ 78    │
│      └──┬───┘ ┌──┴───┐  │Ostrel │              │  In: Valmora (city) │
│         │     │  ●   ├──┤  ⚔40  │              │                     │
│    ★⚔120│     │Krast │  └───────┘              │  [Move]  [Split]    │
│      ┌──┴───┐ └──────┘    ⟶ ⚔60                │                     │
│      │  ●   │            arrives 2h15          ├─────────────────────┤
│      │Lunea │                                  │  EVENTS             │
│      └──────┘                                  │  14:02 Krast taken  │
│                     (zoom / pan)               │  13:40 Battle won   │
│                                                │  12:00 +12 infantry │
├────────────────────────────────────────────────┴─────────────────────┤
│ Provinces 6/40 · Infantry 280 · +14/h          [Diplomacy] [Menu]    │  bottom bar
└──────────────────────────────────────────────────────────────────────┘
```

- **Map**: provinces coloured by owner, a dot per city, army stacks with
  their size, moving armies on their road with a countdown.
- **Army counters**: a small box in the owner's colour with a **unit
  symbol** then the men, next to the city circle or on the road. The
  symbol says what the army (or group) is made of: infantry, or with guns
  (any of its armies); later motorized, tanks. One symbol per box,
  whatever the mix (built). **Styles**, a setting (the AppBar's "Unit
  symbols" menu, kept between runs): **Military symbols** (the default: a
  small frame with a cross, a dot for guns, in the map-symbol tradition)
  and **App icons** (a walking person, a crosshair for guns). A style is
  data plus a drawing function (`map/unit_symbols.dart`), so more can be
  added; all are free for now, and some could later be premium cosmetics
  (see "Nation look"; open: which, and how they are checked, e.g. by the
  server in online matches). Armies in one city are stacked upwards for
  now.
- **Army labels** (next, step 9.3d): a **dot** where the army is, and a
  short line to a **box** with its men; dot and box both clickable. Boxes
  never overlap: each tries ~8 **slots** around its dot (nearest first)
  and takes the first free one, placing the selected army, then the
  player's, then the biggest first; a box **keeps last frame's slot** while
  it stays free (no jumping); armies too close to all fit are **grouped**
  in one box ("3 armies · 25k") that lists them when clicked, and split
  again when zoomed in.
- **Battles**: red crossed swords on the city; its card and the side panel
  show how long it has lasted and, per side, men, morale and losses.
- **Hover** a city, road, army or group box: its details show in a small
  **floating card** next to the pointer (flipped to stay on the map; none
  for what is already selected). A hovered army's **route** is drawn like
  the selected one's, but lighter. **Click** it: it becomes the selection.
  (Phones: no hover, a tap selects.)
- **City icons**, in a row left of the circle: its buildings (see §5b,
  Buildings: green, grey, orange with a progress ring), and an orange
  warning on our cities that may rebel.
- **Side panel**, in three tabs: **Selected** (the selection and its
  orders), **Armies (n)** and **Events**. Selecting anything, on the map
  or from a list, shows the first tab.
- **Battle report** (built): a card over the whole map but for a margin
  of dimmed map around it, for room; a click on that margin, or Esc,
  closes it. At the top: the battle's title ("Battle of Midvale", "Battle
  on the Midvale–Eastholm road"), Fighting or Over, when it began, how
  long it lasted (or "so far"), who won. Then a **card per side** (a
  stripe of its colour; its men now in large, at first and lost; its
  morale as a bar; a cup for the winner) beside a chart of the **men
  each side has over time** (on narrow windows, the cards above it),
  drawn by our own painter. Hovering the chart shows the nearest row:
  "+5h", each side's men and the men lost since the row before. A
  running battle's report follows it live. It opens from any battle
  event in the Events list (marked with a chart icon), and from a
  **Battle report** button when the selection is in a battle (the
  battle, an army in it, or its city).
- **An army's details** (built; side panel and hover card): its name and
  its owner with a dot of the colour, then an icon and a figure for its
  men, its guns ("28 → 50" while it refills or resupplies) and its
  morale, each named by a tooltip. On its way: "To the Westmark–Midvale
  road", then the **real time left**, ticking each second, and the story
  date: "in 36:48 · 24 June 1914, 07:08" ("1:12:05" over an hour,
  "2 d 4 h" over a day). It follows the speed (a local game's, or the
  match's) and stands still while paused. The soldier and the field gun
  are drawn by us (`unit_icons.dart`), no outside art.
- **Exact troops**: an army's details give its exact men ("10,000",
  "9,000 → 9,612" while refilling); lists, groups, charts and the battle
  report round them ("10k").
- **Battle records** (engine, built): each battle has a **number**, unique
  in the match (the counter `nextBattleNumber`), carried by its events
  (start, days, end, armies broken, surrendered or destroyed). It keeps a
  **row** each time it plans an hour, and one when it ends: per side that
  has fought in it, men, morale and men lost so far (a side with no troops
  left at 0 men). An ended battle moves to `finishedBattles`, with when it
  ended and the winner. `battleReport(state, number)` finds either; a
  running one gets a row for now.
- **Events filter**: a filter button at the top of the Events tab (a
  badge counts the filters on, and a line says what shows: "All events",
  "Buildings · Westmark") opens a menu of checkboxes: by kind (Battles,
  Cities, Buildings, Armies), by player (in their colour), and Clear. It
  stays open while ticking; none ticked in a group means all of it. Only the list:
  toasts are not filtered. An army's end names only its owner, so it shows
  under that player only. Not kept between runs.
- **Event toasts**: the player's news (battles, captures, rebellions,
  buildings, armies broken; not battle days) as small cards at the top of
  the map, 5 s each, 3 at most; a click selects the city.
- **Camera**: glides (0.4 s) rather than jumps. A **double-click** zooms
  in ×2 there; the **whole-map** button (bottom right) or **Home** zooms
  out; clicking an army or event in a list glides there if it is off
  screen (from the whole map, zooming in ×3). The **mouse wheel** zooms
  around the pointer in short glides (0.15 s), quick turns adding up.
- **Keys**: Space pause/play, 1–4 speed, S stop the selected army, M
  Move to, F forced march (§7), Esc end Move to or Add stop (else clear the selection), Home
  whole map, P hide/show the panel, H the History (§12).
- **Hiding the panel**: a button at the top right of the map (or P)
  slides the side panel shut, giving the map the whole width; it keeps
  its tab and sliders for when it comes back. Kept between runs.
- **Start**: the game opens **paused**; Space (or the button) plays.
- The **Selected** tab shows only while something is selected; with
  nothing selected the panel has just Armies and Events.
- Army boxes keep **wholly on screen**: a spot cut by the map's edge is
  not free.
- **Theme**: an olive seed colour; light, dark or as the system, kept
  between runs (shared_preferences, settings.dart).
  The unit symbols style, and every other setting, is kept the same way;
  they are all on the settings page (§9).
- **Refresh**: the map moves every frame; the panel, stocks and clock
  refresh once a real second (at once on actions), the stocks counting
  smoothly between.
- **Top bar**: game clock, speed (locally with pause), night pause.
- **Bottom bar**: totals, diplomacy, menu.

Orders:

- **Move**: select an army, tap a destination: it leaves **at once**, no
  confirmation, along the shortest path, and is deselected. Selecting a
  moving army again and tapping elsewhere reroutes it from where it is.
- **Stop**: halts a moving army where it is on the road.
- **Split**: choose how many troops, then a destination.

## 9. Architecture

- **Repo layout**: `engine/` (pure Dart package `engine`, the rules),
  `app/` (Flutter, depends on `engine` by path), `server/` (pure Dart,
  depends on `engine`); a root
  `pubspec.yaml` makes them one pub workspace. Flutter pinned with FVM
  (`.fvmrc`).
- **Why Dart for the engine** (not Rust or C): one language shared directly
  with the UI, no bridge, web and server for free. The engine's workload is
  tiny (a few hundred armies once a minute); if a hot spot ever needs native
  speed (e.g. smart bots), it can move alone, and the engine's tests check
  any rewrite.
- **Model classes**: plain hand-written Dart classes for now, immutable
  (`final` fields). A code generator (`freezed` + `json_serializable`) may
  replace the boilerplate later, once it becomes painful.
- **The engine**: pure Dart, no database, no network, no clock.
  `advance(state, map, elapsed)` returns the new state after `elapsed` story
  time (orders are applied to the state before it, as they come in).
- **The caller decides how much story time passes**: the app's timer
  (every frame, real time × speed) or the server job (every minute). The
  night pause is handled there too: during it, no story time is passed.
- **Local backend**: the state lives in memory; the app saves it to a file
  (JSON): Save, and an autosave at every story midnight (§12, Storage). Bots
  run in the app.
- **Online backend**: the state lives in Supabase Postgres. A Dart server
  program loads each match every minute, runs the same engine, writes the
  changes back; Supabase Realtime pushes them to players. Orders go to
  Supabase and are checked by the server program.
  - **Steps**: 1. the tick, on files (built); 2. the Supabase tables
    and the tick on them (built, running on the VPS since 2026-12-29: a
    save imported there advances 24 story minutes a real minute);
    3. orders (built, running on the VPS); 4. the app online (below);
    5. accounts and matches (below; creating a match isn't built yet).
  - **The app online** (step 4, built, online since 2026-12-30), in pieces:
    - 4a. this plan.
    - 4b. a **backend interface** in the app (`game/backend.dart`):
      `GameController` runs its copy of the state either way, and its
      `GameBackend` says who runs the bots (`runsBots`), who has the
      clock (`controlsTime`: if not, the match's own speed, never
      paused), whether it saves (`canSave`), and gets our orders after
      they're applied (`gave`); it can replace the controller's state
      and send notes for the player. `LocalBackend` is the game as
      before.
    - 4c. the **database for players**
      (`supabase/migrations/…_players.sql`): the `authenticated` role
      reads its own `match_players` rows, the matches it plays in and its
      nation's orders, and inserts orders (only `match_id`, `player_id`,
      `body`) as its own nation in a running match. `server:player
      <match id> <player id> <email>` (password on stdin) makes the
      account through the auth admin API (or sets its password) and puts
      it in the match as that nation. The VPS's REST API serves the
      `openprovinces` schema.
    - 4d. the **online backend** (`supabase_flutter`, `app/lib/online/`):
      the home screen (below) signs in (email + password), lists my
      matches and opens one. The app reads the whole state (the MVP shows
      everything; a per-player view comes with fog of war), caught up to
      now (the real time since its tick × its speed, 5 minutes at most),
      and runs it locally without the bots (the server runs them), so
      armies move smoothly. Every 10 s it asks whether the server has
      ticked (no Realtime service); if so it shows the server's state,
      caught up, with our orders the server hasn't applied yet applied
      again on top. An order is applied locally at once and sent to
      `orders`; a refused one, or one not sent, shows as a note. Online
      there is no pause, speed picker, Save, Load or autosave. The
      Supabase's address and anon key are given at build time
      (`--dart-define`, or `--dart-define-from-file` with
      `app/online.json`, never in git); without the key the app is local
      only.
    - The app reaches the Supabase at the website's address (below), set
      in `app/online.json`; an SSH tunnel is no longer needed.
  - **The welcome page** (`app/lib/welcome/`, built): the app opens on it.
    The game's name over a **staff map** drawn by us (contour lines, and on
    them only what the game has: cities, roads, railways, armies marching,
    battles on the road; only a picture, no game runs behind),
    then **Continue** (the game played last on this device, if any), **New
    game**, **My games**, and How to play, Wiki, Forum (only in a build
    that plays online) and Settings. The mark by the name is a simple one
    until the game has a logo. In a browser, a loading screen in the same
    colours shows first (`web/index.html`, `web/loading.js`: the website
    allows no script in the page itself).
  - **The settings page** (`settings_screen.dart`, built), from the welcome
    page, My games and a game (a local one waits meanwhile): theme, moving
    welcome map, unit symbols, news on the map, side panel, the speed local
    games start at, the Bombard distance, the account, the licence, and
    Reset; over a local game, Save and Load too. In a game and on My
    games, the bar has just its gear: no separate buttons for any of these.
  - **The wiki** (`app/lib/wiki/`, built): articles on the rules inside the
    app, with a search; the first is How to play. Its figures are read from
    the engine's constants, so tuning the rules updates it; its words are
    ours to keep right when a rule changes.
  - **The forum** (`app/lib/forum/`, `supabase/migrations/…_forum.sql`;
    built): topics in four categories (Help,
    Ideas, Bugs, Talk) and their replies, plain text. **Everyone reads it**,
    visitors without an account too; writing needs an account. Players
    write under a **name** they choose once, unique; emails
    and account ids are never given out. One can take back one's own posts;
    at most 10 posts in 10 minutes. The app only calls database functions;
    the tables are closed to players. The server's role can pin, close,
    delete, and block a member, by hand in SQL for now.
    - Open: who moderates and with what tool, changing one's name, editing
      a post, notifications.
  - **My games** (`app/lib/home/`, built): all the player's games, from the
    welcome page. One card per game: a small map with the cities in their
    nations' colours, who I play, the story date, and a button to open it.
    - **Online**: my matches (only a running one opens), the matches to
      join, Refresh; signed out, only Sign in and Create an account. A
      match's card needs only the players and provinces of its state.
    - **On this device**: the local games, the last played first, New
      game (the test game for now) and Load a save. Each game has its
      own autosave (§12, Storage); Delete, in a card's menu, removes it
      once confirmed, not the saves made by hand. In a browser the games
      are kept in memory only (`LocalGames`: `SaveStore` or
      `MemoryGames`), and the page says so.
    - **Home** in the map's app bar (or a browser's back) leaves the
      game: a local one stops and is kept as it is, and opens paused; if
      it can't be saved, a dialog asks first. A new game left untouched
      isn't kept. A match online goes on, on the server.
    - Later: watch a finished match, create a match (step 5).
  - **Accounts and matches** (step 5, begun;
    `supabase/migrations/…_accounts.sql`):
    - **An account** (`online/account_screen.dart`): one page, on the
      website and in the app, to sign in or create an account: email,
      password (8 characters at least) and, for now, an **invite code**.
      Auth asks the database (`check_invite`, its "before user created"
      hook) before it creates any account, so the code can't be skipped;
      should the check fail, no account is created. A code works for any
      number of accounts until it is turned off; `server:invite` makes
      them.
    - Emails aren't confirmed, so a lost password can't be reset by the
      player: later, once the game can send emails.
    - **Joining**: a card for each free nation of the running matches
      I'm not in (`open_matches`): one nobody plays, not a bot's, not
      eliminated. Join (`join_match`) takes it, one nation per player and
      match, and opens the match. Players can't write to
      `match_players` themselves.
    - Later: create a match, leave one, take over a bot's nation.
  - **The website** (the app in a browser), in pieces:
    - W1 (built): the app runs in a browser. Without an account, the
      test game against the bot; there are no files there, so no Save,
      Load or autosave (`LocalBackend.canSave`), and Ctrl+S and Ctrl+O
      stay the browser's. About shows the licence and links the
      source code (the AGPL asks for it). The browser must compute the
      same game as the server: the engine's tests also run as JavaScript
      (`dart test -p node`).
    - W2 (built, online since 2026-12-30): the VPS's Caddy serves the
      page and, at the same address, only the Supabase's `/auth/v1` and
      `/rest/v1`, over HTTPS. The address is only set when the app is
      built; the game's own domain later. The page is built on the PC,
      only from the commit the server runs, and sent over SSH.
    - W3 (built): sign-in attempts are limited and repeated failures
      banned, the auth admin API is closed; sign-up needs an invite code
      (step 5).
    - W4: deployed; a first real sign-in, order and tick still to try.
  - **Orders** (step 3, built, runs on the VPS): an order is data, `sealed class
    Order` (`rules/order.dart`), one class per kind (19: march, march to
    a spot, add a stop, stop, bombard, fire mode, forced march, raise an
    army, reinforce, leave in the garrison, troop and gun targets, city
    gun target, take and leave guns, build, cancel, rush, pause
    recruitment). `apply(state, map, playerId)` calls the rule's own
    function, which throws saying why when it isn't allowed; `toJson` /
    `Order.fromJson` (`{"kind": "march", ...}`, a FormatException for a
    bad one). Who gives it isn't in the order: the app's player, or the
    orders table's row. The app gives every order through it, by one
    gateway (`GameController._give`; a move preview applies the orders
    to a copy without giving them), so online only that gateway changes.
    The `orders` table (`supabase/migrations/…_orders.sql`): match,
    player, `body` (the order's JSON), `received_at` (real time),
    status pending/applied/rejected, the story time it was applied at,
    and a rejected one's reason (the rule's message; the other orders go
    on). The tick (`tickWithOrders`) takes a match's pending orders
    arrived by now, oldest first, and stops time at each one's story
    moment (its arrival, from the last tick and the speed; one arrived
    before the last tick, or a match not ticked yet: at once), applies
    it, then goes on, the bots playing on the way; the outcomes are
    written in the match's transaction. `server:order <match id>
    <player id> '<order JSON>'` gives one before the app is online: the
    JSON is read first, the match must be running and the player in it,
    then it waits, pending, for the next tick.
  - **The tick** (step 1, built): `server/bin/tick.dart <matches folder>
    [--maps <folder>]` (maps by default the app's `assets/maps`) runs
    once and exits; cron or a timer runs it every minute. A match is a
    JSON file: `{map, updatedAt, game}`. Each is advanced by the real
    time since `updatedAt` × its speed (`settings.speed`), with
    `advanceWithBots`: every player marked `isBot` plays. A save copied
    from the app (no `updatedAt`) is only stamped at its first tick and
    starts from then. A clock gone back moves nothing. Each file is
    written whole (a new file renamed over it), and one that fails
    doesn't stop the others; the command prints each match's story time
    before and after, and exits with 1 if one failed.
  - **Where** (decided): a **second self-hosted Supabase on the OVH VPS**,
    fully isolated from OpenGoalZ's (its own database, logins and
    backups), deployed by the private infra repo like OpenGoalZ's. For
    now only what the server needs runs: database, auth, REST and the
    gateway (~0.6 GB); Studio and Realtime are off until needed (step 4
    polls instead). It's development and production at once while there are
    no players. Its public address is still open (nothing public before
    the app goes online). The server runs only on the VPS, on that
    stack's Docker network: Postgres isn't published, not even to the
    VPS itself.
  - **SQL** in `supabase/migrations/` (the Supabase CLI's layout),
    applied by a script from the infra repo, which also sets the server
    role's password from the infra's secrets. The first one: the
    `openprovinces` schema, the two tables below, and the
    `openprovinces_server` role, which reads and writes only that schema
    (direct Postgres, the `postgres` Dart package, so a tick can lock a
    match's row). Row-level security is on, open to the server only.
  - **The server on the database** (built, running on the VPS: the
    infra repo builds its image from a pinned commit, applies the
    migrations and runs one tick a minute with a systemd timer):
    `tick --db` ticks every `running` match of `openprovinces.matches`,
    each in its own transaction with its row locked (`for update skip
    locked`: a match another tick still holds is skipped and catches up
    next time), writing back the state and its copied columns.
    `import <file>` puts a match file or an app save in, running, and
    prints its id. The URL comes from `OPENPROVINCES_DATABASE_URL`
    (never in git). `server/Dockerfile` (built from the repo's root)
    makes a small image of both commands, compiled, with the maps; its
    default command is one tick.
  - **Tables** (built, in use): the same JSON as a local save, one row
    per match.
    - `matches`: `id`, `state` (`jsonb`, the whole `gameStateToJson`),
      `format_version` (its `saveFormatVersion`), `map_id`, `status`
      (waiting for players, running, finished), `story_time`,
      `updated_at`. All columns but `state` copy what's in the JSON, so
      matches can be listed and sorted without reading it.
    - `match_players`: `match_id`, the Supabase user id, the nation they
      play. Gives "my matches", and row-level security refuses anyone
      who isn't in a match.
    - `orders` (built, see Orders above): `match_id`, the player, the
      time, the order as JSON, its outcome. Orders are applied to the
      latest saved state, so a crash loses nothing. Also useful for
      replays, debugging and spotting cheats.
  - With fog of war, players **won't read `state`**: it holds everything
    the fog hides. The server will give each player only their own view.
    Open: how (a view per player written by the server, or the server
    answering requests). Until then (the MVP shows everything), a
    match's players read its `state` as is.
  - Watch the size: events and the daily history grow over a match
    (maybe a few MB), and Postgres rewrites the whole `jsonb` on every
    update. That's fine for one write per match per minute. A running
    match's JSON must still load after the game changes, so a newer
    server converts old `format_version`s.
  - Split parts of the JSON into their own tables (e.g. battles) only if
    statistics across matches are wanted one day.
- **The client**: Flutter, for Windows, Linux, the web and Android. It talks
  to one backend interface and doesn't know which backend it's using.
- Bots are code that reads the state and sends orders, so they can also fill
  empty seats online.
- **Bots (MVP)**: simple rules (e.g. defend the capital, attack the weakest
  neighbour, keep a reserve), one difficulty level. Personalities
  (aggressive, defensive…) later.
  - In the engine (`engine/lib/src/bots/`), pure Dart:
    `botOrders(state, map, playerId)` gives a bot's orders through the same
    order functions as a human. Bots think at every 6 story hours
    *(placeholder)*, from 00:00 on (`botsDue`, `runBots`): the caller runs
    them after `advance` (the app after each frame). A server's tick can
    cover many story hours, so `advanceWithBots` stops time at each bot
    time on the way (00:00, 06:00...), runs the bots there, then goes on;
    two ticks make the same match as one (tested).
    Deterministic: any random choice uses the match's seeded dice. In the
    local test game, Eastholm is a bot.
  - **Build**, first, in this order, each if it can pay **and still afford
    the upkeep** (and the city isn't busy): repairs of damaged recruitment
    offices; a farm where it adds the most food, if its food is falling; a
    recruitment office in each city without one; a fortress in its
    capital, then a **factory** there; then **railway stations**, one at a
    time, each where the most roads lead to its other cities without a
    station at either end or a whole railway (they are paused while one of
    its cities is threatened, or its money or materials are below 15k
    *(placeholder)*); the fortress's next levels, then
    the factory's level 2 *(placeholder)*; repairs of its other damaged
    buildings. Affording the upkeep: once paid, the stock still covers
    **2 days** *(placeholder)* of all the upkeep (buildings, this level's
    too, guns, shells fired now), and money and materials still grow each
    day.
  - **Raise**: a city with 2,000 men or more in its garrison *(placeholder)*,
    not under attack, puts all but 20 % *(placeholder)* of them into an army:
    the idle one standing there, or a new one.
  - **Arm**, then: each army's **gun target** is **5 per 1,000 men**
    *(placeholder; a 10k army, 50)*, which it takes in its own cities; the
    capital's gun target is what its armies lack, so its factory makes
    them. Guns fire **at will**, or only **return fire** while the
    materials can't pay a day of shells for all its armies' guns.
  - **Expand**: each idle army (in a city, not fighting, morale at least 50
    *(placeholder)*) marches to the nearest city it can take: not its
    owner's, not already another of its armies' target, and whose
    defenders it outnumbers 1.5 times *(placeholder)*. Defence = men ×
    morale of the garrison and armies in the city, times the city and
    terrain bonus if it has an owner. Every city its route passes through
    must pass the same test (or be its owner's): a defended city on the way
    would halt it. Otherwise it stays.
  - **Defend**, before expanding: a city is **threatened** when the enemy
    armies whose route enters it are stronger (men × morale) than its
    garrison alone (with the city and terrain bonus). The bot's armies
    standing in a threatened city stay there. If its garrison plus the
    armies there or marching to it still can't match the threat, the
    nearest idle army goes there: one per city per bot turn, the capital
    first, then the biggest threat.

## 10. GameState (first version)

```dart
class GameState {
  String mapId;
  MatchSettings settings;
  DateTime gameTime;        // the story calendar
  int randomSeed;
  List<Player> players;
  Map<String, ProvinceState> provinces;  // by province id
  List<Army> armies;
  List<Battle> battles;
}

class MatchSettings {
  double speed;
  NightPause? nightPause;
  VictoryRules victory;
}

class VictoryRules {
  bool allCapitals;
  int? provincePercent;
  int? pointsPercent;
  Duration? timeLimit;      // real time
}

class Player {
  String id, name;
  bool isBot;
  String nation;
  bool eliminated;
}

class ProvinceState {
  String? ownerId;          // null = neutral
  String? previousOwnerId;  // where a rebellion sends it back
  String? homeOwnerId;      // its owner when the match began; null = neutral
  double morale;            // 0–100
  double recruitment;       // recruits gathered, not yet a whole man
}

class Army {
  String id, ownerId;
  Map<String, int> units;   // count per unit type; MVP: {'infantry': n}
  double morale;            // 0–100
  String provinceId;        // the city it is in, or the one it last left
  String? roadId;           // null = in the city of provinceId
  double progress;          // 0 = at provinceId's city, 1 = the road's other end
  List<String> path;        // roads still to take after roadId, in order
  bool moving;              // false = in a city, or stopped on the road
}

class Battle {
  // Where: a city (roadId null) or a point on a road, like an army
  String provinceId;
  String? roadId;
  double progress;
  List<String> armyIds;
  DateTime nextRoundAt;
}
```

## 11. Open questions

- Combat, recruitment and morale formulas: real numbers, by playtesting
- Economy: decided in §5b, with its buildings; their costs, times and
  effects are placeholders to tune
- Points: what each thing gives, by playtesting
- How Postgres stores a match: one row per province and army (fog of war by
  Row Level Security) or one JSON document per match (same as the save file)
- Map look: drawn province shapes, or real-world borders (Natural Earth,
  OpenStreetMap)
- License: the code is AGPL-3.0 (decided, see LICENSE); still open: a
  separate license for art assets
- Where the online version runs, and how it's paid for
- Starting provinces per nation: a section in the map file (until then the
  game setup passes them in)
- Road battles: the radius value, and which province a point on a road
  belongs to (e.g. the nearer one) for the owner bonus

## 12. Ideas for later

Not decided: ideas to discuss before building them.

- **Technology tree**: research that improves units step by step: range,
  attack, defence, speed... Paid with resources and time. Open: what is
  researched, its cost, and whether it is national or per city.
- **Artillery with a continuous range**: unlike Supremacy 1914, where a
  target is either in range or not, a cannon's range is a continuous
  value: the **closer** the target, the **stronger** the damage. But
  closing in also puts the artillery at risk from the enemy, so players
  must find the right distance. The range can grow with **technology** and
  depend on **terrain** (e.g. longer from hills, shorter in forests).
  Open: how artillery is protected. In progress, in three steps: 1.
  factories make guns and 2. guns in armies and battles (both built);
  3. firing at range, its rules built (see §5b Guns; the damage falls
  in a straight line with distance).
- **Population**: each city has a population, split between **workers**
  (who produce resources) and **soldiers** (recruits for the army).
  Players choose the split: more workers mean a richer economy, more
  soldiers a bigger army. Moving people from one to the other has a cost:
  soldiers sent back to work lose their **experience**, and workers turned
  into soldiers cost **money** (training, equipment). Open: how this fits
  with the recruitment office and base recruitment (§5), and whether
  population grows.
- ~~**Forced marches**~~: built, see §7. Still open: bots using it.
- ~~**Faster construction**~~: built, see §5b (Speed up / Finish now).
- ~~**More constructions**~~: built as building levels, see §5b
  (Buildings). Still open: bots upgrading their economy.
- **Attrition**: armies lose **morale**, and possibly **troops**, when
  marching through hostile or difficult terrain, or when supply lines are
  stretched. Open: the rate of attrition, the effect of terrain and
  weather, and how supply is managed.
- ~~**Troop target**~~: built, see §4 (Army ↔ garrison). Still open:
  allied cities (with alliances), and whether new men lower the army's
  morale or experience.
- ~~**Battle report**~~: built, see §8c. Still open: showing luck.
- **Game history** (logs), in three parts, each for its own question:
  1. ~~**Events, as the index**~~: built, battle events carry the
     battle's number (§8c).
  2. ~~**Battle records**~~: built (§8c).
  3. ~~**Daily snapshots**~~: built. At the start and at each story
     midnight, a row per player (`PlayerDay` in `GameState.history`): men
     in armies, men in garrisons, provinces owned, and the stock of each
     resource. The **History** sheet (app bar button, or H) shows them
     like a battle report, filling the map: chips pick the measure (men
     in armies, in garrisons, all men, provinces, money, food,
     materials), a line per player over the days, hovering shows a day,
     and a legend gives each player's last value. For now everyone's
     numbers show (later maybe only your own, or what you have spied).
  Debug logs stay out of the game state (a log file).
  **Storage** (decided): the history lives **in the game state**, and
  **saving** the game writes the whole state as **JSON**: one file per
  match, enough while the game runs on one machine. A **SQL database**
  (e.g. Postgres) comes only later, with a multiplayer **server**, to
  keep matches and query them (tables planned in §9, Online backend);
  where it is hosted is still open. Open:
  whether old rows are thinned out in long matches.
  **Saving** (built): `gameStateToJson` /
  `gameStateFromJson` (`model/save.dart`), hand-written, the whole state
  with a format number (`saveFormatVersion`, 1; a newer one is refused).
  Times in ISO 8601 UTC, durations in microseconds, enums by name;
  doubles read back exactly, so a loaded match goes on just as the saved
  one would (tested). The app (`game/save_files.dart`): files in a
  **saves folder** (Documents/OpenProvinces/saves), named by story time
  and when saved ("1914-06-03 08h - saved 2026-12-29 10-42.json"); each
  holds the story time and when it was saved (for the list), which game
  it is (an id kept all along; in older files, their name), who plays
  at this screen, the map's asset (the map's id isn't its file name),
  and the engine's state. A **Save** button (Ctrl+S, a note says the
  file) and one **autosave** per game ("autosave", then its id; the
  "autosave.json" from before is a game too), overwritten at every story
  midnight and when the game is left. **Load** (home screen, or settings,
  Ctrl+O) lists the saves, newest first: story time, "Saved 29/12/2026
  10:42" or "Autosave ..."; the one picked opens paused, in place of the
  game shown (kept first). A save is a moment of its game: going on from
  it overwrites that game's autosave.
- **Gun types** (later, once defences matter): today every gun is a
  field gun (12 km range). WWI artillery came in families, each with its
  own job:
  - **Field gun** (French 75, 18-pounder): what we have. Fast and cheap,
    deadly against men in the open, weak against forts.
  - **Heavy howitzer** (105–155 mm): a high arc and heavy shells, so it
    hits behind walls. Longer range (~15 km?), a bonus against a city's
    defence (fortress), but slower, dearer to build and more shells per
    day.
  - Maybe a **siege mortar** (Skoda 305 mm, "Big Bertha" 420 mm), the
    fort-breaker of 1914: a huge bonus against fortresses, very slow and
    very expensive.
  - Maybe a **trench mortar** (Stokes): under 1 km, so no range fire at
    this map's scale; a battle-only weapon.
  First step: field gun + heavy howitzer. **Before** it: defences must
  matter against range fire, or a howitzer is just a better gun: cities
  give cover, and so do trenches in the field (§5b). Cost: `guns`
  becomes a count per type everywhere (armies, cities, factory, battles,
  barrages, upkeep, panels, previews), about 4–5 pieces. Open: does the
  factory choose what it makes, does each type have its own target?
- ~~Factories shouldn't produce a gun at fixed time, but give the right to build some, so then you need to produce your own guns. Also an army should also have it's targeted number of guns, so when passing through a city with guns, it should resupply. And then also cities could have its own targeted number of guns~~: built, see §5b Guns.
- ~~guns should have a daily cost of resources and also more when they are firing ? Building too~~: built, see Upkeep (Economy).

Should the roads be selectable ?
