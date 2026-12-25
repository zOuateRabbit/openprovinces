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

- Each match has its own **game clock**, separate from real time.
- **Speed** sets how much game time passes per real minute: 1× = 1 game-minute
  per real minute. Online the match creator picks it, up to 60×; locally the
  player picks any speed and can pause.
- **Online**, a server job runs every real minute and advances each running
  match by `speed × 1 minute` of game time. **Locally**, a timer in the app
  does the same.
- Within one advance, the engine processes **events in time order**: an
  arrival at :12, a battle round at :30, another arrival at :45. So a high
  speed means more events per run, never more runs, and the result doesn't
  depend on the speed.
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
- MVP and test map: one road per pair of neighbouring provinces, straight
  (just the two cities), quality 1.0.
- Later: **several roads** between the same two provinces, with different
  qualities. Maybe later: **off-road** movement, slow (not designed; it
  would break "logic only on the graph").
- Each province has a **terrain** (plains, hills, mountains, …) that gives
  defenders a bonus, and some are **capitals**, each the starting point of a
  nation.
- Each province has a **base production** (troops per game-hour), which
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

## 4. Armies and movement

- An army's position is the **province it is in or last left**, plus, when
  it is on a road, **which road** and a **progress** from 0 (that province's
  city) to 1 (the city at the other end). In a city, there is no road.
- It is **in a city**, **moving**, or **stopped** anywhere on the road; a new
  order sends a stopped army on (or back) from that point.
- **Multi-province orders**: when the player picks a far destination, the
  engine computes the **fastest path** on the graph (travel time = road
  length / quality, Dijkstra's algorithm) and stores the **roads** still to
  take as a list. When the army reaches the end of its road, it takes the
  next road in the list, with progress back to 0.
- Later: **waypoints**, so the player can force a longer route through
  chosen provinces.
- Each engine advance adds
  `elapsed game time × army speed × road quality / road length` to the
  progress. The countdown ("arrives in 2 h 15") is computed from the
  progress left; nothing else is stored.
- MVP: **infantry only**.

## 5. Production

- Each owned province produces infantry every game-hour:
  `province base × (capital ? 3 : 1) × morale / 100` *(placeholder)*.
- The **base production differs per province**, set in the map: rich and
  poor provinces are worth fighting over differently.
- Fractions add up until they make whole units: at 30 % morale, about one
  unit every 3 hours.
- New troops appear **in the province's city** and **join the army standing
  there** (one stack per city), or form a new army if there is none.

## 6. Capture, morale and rebellion

- An army in a province with **no enemy army** takes it.
- A newly taken province starts at **low morale** (e.g. 20 *(placeholder)*)
  that rises slowly towards a target: higher next to its owner's territory,
  lower with enemy armies nearby.
- Each game-hour, a province below a threshold (e.g. 30 *(placeholder)*) may
  **rebel**, with a chance that grows as morale falls. A rebel province goes
  **back to its previous owner**. (Later: rebel armies, independence.)

## 7. Combat

- A battle starts **when an army arrives** in a province held by an enemy
  army, or when **enemy armies meet on a road**: at each advance, every army
  on a road gets **x;y coordinates**, computed from its progress along the
  road's points. Two armies at war whose coordinates are within a
  **radius** (an engine parameter) stop and fight there, moving or stopped.
  The engine works out *when* they came within the radius, not only whether
  they are at the end of the advance: at high speed, two armies could
  otherwise pass each other between two advances. On a road, the side that
  owns the province where the battle happens gets a small bonus (terrain
  bonuses on roads later). Each battle has
  its own clock: one **round every game-hour** after that.
- In each round both sides deal damage from their **strength**:
  `infantry × morale factor × terrain bonus × city bonus`, with some luck
  (±20 % *(placeholder)*). Terrain and city bonuses help the defender only:
  an army defending its own city fights better.
- Later: **buildings** in cities, paid for with **resources**, including
  **fortresses** that raise the city bonus (as in Supremacy 1914).
- Losses lower both troops and **army morale**. Army morale also drops on
  long marches far from home and rises while resting in friendly provinces.
- An army whose morale **breaks** retreats to a neighbouring friendly
  province instead of fighting to the last man.
- Luck uses the match's **random seed**, so the same state and orders always
  give the same result (replays, tests, bots).

## 8. Match settings

Chosen by the match creator:

- **Speed** (online: 1× to 60×)
- **Night pause** schedule, or none
- **Victory**: any combination of all capitals, holding X % of provinces, or
  a time limit; the first condition reached ends the match
- **Score** formula for the time limit (provinces, army size, …)

## 8b. Players and matches

- **Size**: start small, e.g. 4–8 players on 40–60 provinces *(placeholder)*:
  easier to balance and to fill. Bigger maps later.
- **Start**: a match starts at a fixed time set by its creator.
- **Nations**: first come, first served: players pick a free nation on the
  map. Nations are alike in rules and start with the **same number of
  provinces**, but those provinces produce different amounts (as in
  Supremacy 1914).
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
- **Side panel**: what is selected (army or province) and the events list.
- **Top bar**: game clock, speed (locally with pause), night pause.
- **Bottom bar**: totals, diplomacy, menu.

Orders:

- **Move**: select an army, tap a destination: it leaves **at once**, no
  confirmation, along the shortest path. Selecting a moving army and tapping
  elsewhere reroutes it from where it is.
- **Stop**: halts a moving army where it is on the road.
- **Split**: choose how many troops, then a destination.

## 9. Architecture

- **The engine**: pure Dart, no database, no network, no clock.
  `advance(state, gameTime, orders)` returns the new state.
- **Local backend**: the state lives in memory; the app saves it to a file
  (JSON) on pause, on quit and every few minutes. Bots run in the app.
- **Online backend**: the state lives in Supabase Postgres. A Dart server
  program loads each match every minute, runs the same engine, writes the
  changes back; Supabase Realtime pushes them to players. Orders go to
  Supabase and are checked by the server program.
- **The client**: Flutter, for Windows, Linux, the web and Android. It talks
  to one backend interface and doesn't know which backend it's using.
- Bots are code that reads the state and sends orders, so they can also fill
  empty seats online.
- **Bots (MVP)**: simple rules (e.g. defend the capital, attack the weakest
  neighbour, keep a reserve), one difficulty level. Personalities
  (aggressive, defensive…) later.

## 10. GameState (first version)

```dart
class GameState {
  String mapId;
  MatchSettings settings;
  DateTime gameTime;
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
  Duration? timeLimit;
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
  double morale;            // 0–100
  double production;        // troops built up, not yet a whole unit
}

class Army {
  String id, ownerId;
  int infantry;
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

- Combat, production and morale formulas: real numbers, by playtesting
- Score formula for time-limit victories
- How Postgres stores a match: one row per province and army (fog of war by
  Row Level Security) or one JSON document per match (same as the save file)
- Map look: drawn province shapes, or real-world borders (Natural Earth,
  OpenStreetMap)
- License: AGPL (forks stay open) or MIT, and a separate license for art
  assets
- Where the online version runs, and how it's paid for
- Buildings and resources: which ones, and are any in the MVP?
- Road battles: the radius value, and which province a point on a road
  belongs to (e.g. the nearer one) for the owner bonus
