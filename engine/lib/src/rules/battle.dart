import 'dart:math';

import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'buildings.dart';
import 'capture.dart';
import 'guns.dart';
import 'high_ground.dart';
import 'luck.dart';
import 'movement.dart';
import 'pathfinding.dart';
import 'trenches.dart';

const battleStep = Duration(hours: 1);

/// The share of its strength a side kills per story day: 10k against 10k
/// lasts about a day. (placeholder)
const damagePerDay = 0.75;
const cityBonus = 1.25; // for the city's owner, on top of the terrain
const terrainBonus = {
  Terrain.plains: 1.0,
  Terrain.forest: 1.1,
  Terrain.hills: 1.2,
  Terrain.urban: 1.3,
  Terrain.mountains: 1.4,
};
const moraleLossFactor = 1.5; // losing x % of its men costs 1.5 × x morale
const breakMorale = 25.0; // below this an army breaks and leaves

/// Whether [army] is broken: in flight, it only fights when it is cornered
/// (see [Battle.corneredIds]).
bool isBroken(Army army) => army.morale < breakMorale;

const pullOutMorale = 10.0; // the cost of leaving a battle by order
const roadBonus = 1.1; // on a road, for the owner of the nearer province

/// One body of troops in a battle: the city's garrison (army null) or an
/// army, with its [trench] bonus (an army dug in on a road: see
/// trenchCover; else 1).
typedef _Troop = ({
  String ownerId,
  Army? army,
  int men,
  int guns,
  double morale,
  double trench,
});

/// A battle plan's key for the city's garrison (armies use their id).
const _garrisonKey = 'garrison';

String _keyOf(_Troop t) => t.army?.id ?? _garrisonKey;

/// The side a city's garrison fights for in battles: neutral cities
/// defend too, as this side (shown "Neutral", grey).
const neutralSide = 'neutral';

/// The side [province]'s garrison fights for: its owner, or [neutralSide].
String garrisonSide(ProvinceState province) => province.ownerId ?? neutralSide;

/// Whether [provinceId]'s city holds troops hostile to [playerId]: a
/// garrison of another player or a neutral one, or another player's army
/// standing there.
bool hasEnemiesIn(GameState state, String provinceId, String playerId) {
  final province = state.provinces[provinceId]!;
  if (garrisonSide(province) != playerId && troopCount(province.garrison) > 0) {
    return true;
  }
  return state.armies.any(
    (a) =>
        a.ownerId != playerId &&
        a.roadId == null && // standing in the city, not passing on a road
        a.provinceId == provinceId,
  );
}

/// The sides with troops in [provinceId]'s city: the garrison's (its owner,
/// or [neutralSide]; if it has men) and the owners of the armies standing
/// there.
Set<String> sidesIn(GameState state, String provinceId) {
  final province = state.provinces[provinceId]!;
  return {
    if (troopCount(province.garrison) > 0) garrisonSide(province),
    for (final a in state.armies)
      if (a.roadId == null && a.provinceId == provinceId) a.ownerId,
  };
}

/// [state] with a battle in every city that holds two or more sides and has
/// none yet. Its first hour is planned at once.
GameState startBattles(GameState state) {
  final fighting = {
    for (final b in state.battles)
      if (b.roadId == null) b.provinceId,
  };
  final now = state.gameTime;
  final places = [
    for (final provinceId in state.provinces.keys)
      if (!fighting.contains(provinceId) &&
          sidesIn(state, provinceId).length >= 2)
        provinceId,
  ];
  if (places.isEmpty) return state;
  final started = [
    for (final (i, provinceId) in places.indexed)
      Battle(
        provinceId: provinceId,
        number: state.nextBattleNumber + i,
        startedAt: now,
        nextStepAt: now,
        dayEndsAt: nextMidnight(now),
      ),
  ];
  return state
      .copyWith(
        battles: [...state.battles, ...started],
        nextBattleNumber: state.nextBattleNumber + started.length,
      )
      .withEvents([
        for (final b in started)
          BattleStarted(
            now,
            b.provinceId,
            sidesIn(state, b.provinceId).toList(),
            battleNumber: b.number,
          ),
      ]);
}

/// The story midnight after [time] (UTC).
DateTime nextMidnight(DateTime time) =>
    DateTime.utc(time.year, time.month, time.day + 1);

/// [state] with every battle fought up to the current story time: losses
/// taken off gradually as the hours go by, a new plan every hour (or as
/// soon as the troops change), a recap at every story midnight.
GameState fightBattles(GameState state, GameMap map) {
  var next = state;
  final now = state.gameTime;
  for (final id in [for (final b in state.battles) b.id]) {
    while (true) {
      final battle = _battleById(next, id);
      if (battle == null) break; // over
      // The next moment that matters: the end of this hour, a midnight, or
      // now, whichever comes first.
      var t = battle.nextStepAt.isBefore(now) ? battle.nextStepAt : now;
      if (battle.dayEndsAt.isBefore(t)) t = battle.dayEndsAt;
      next = _lossesUntil(next, battle, t);
      next = _afterLosses(next, map, id, t);
      final after = _battleById(next, id);
      if (after == null) break; // over
      if (!after.dayEndsAt.isAfter(t)) {
        next = _endDay(next, after);
      } else if (!after.nextStepAt.isAfter(t)) {
        next = _plan(next, map, after, t);
      } else {
        break; // nothing more due before now
      }
    }
  }
  return next;
}

/// [state] with [battle]'s day closed: its recap, and a new day begun.
GameState _endDay(GameState state, Battle battle) =>
    _withBattle(
      state,
      battle.copyWith(
        day: battle.day + 1,
        dayEndsAt: nextMidnight(battle.dayEndsAt),
        lossesToday: const {},
      ),
    ).withEvents([
      BattleDay(
        battle.dayEndsAt,
        battle.provinceId,
        battle.day,
        battle.lossesToday,
        roadId: battle.roadId,
        battleNumber: battle.number,
      ),
    ]);

/// [state] with the next hour of [battle] planned, from story time [t]:
/// what each troop will lose over the hour, taken off gradually by
/// [_lossesUntil].
GameState _plan(GameState state, GameMap map, Battle battle, DateTime t) {
  final id = battle.id;
  // The defender: the city's garrison side (neutral too); on a road, the
  // nearer province's owner.
  final owner = garrisonSide(state.provinces[battle.provinceId]!);
  final troops = _troopsIn(state, battle);
  final sides = {for (final t in troops) t.ownerId};
  final menOf = {
    for (final s in sides)
      s: troops.where((t) => t.ownerId == s).fold(0, (n, t) => n + t.men),
  };

  // 1. What each side kills over the hour, shared over its enemies by
  //    their size.
  final perStep =
      damagePerDay * battleStep.inMicroseconds / Duration.microsecondsPerDay;
  final hit = <String, int>{};
  var next = state; // with each side's shells for the hour paid
  final paidShells = <String, double>{};
  for (final side in sides) {
    final own = troops.where((t) => t.ownerId == side);
    // Guns fight like [gunWorth] men each, at the share of their shells
    // the side's stock pays for the hour; troops dug in fight × their
    // trench bonus, those above their enemies × their high ground's.
    final (paid, shells) = payShells(
      next,
      side,
      own.fold(0, (n, t) => n + t.guns),
      battleStep,
    );
    next = paid;
    paidShells[side] = shells;
    final strength = own.fold(
      0.0,
      (s, t) =>
          s +
          (t.men + t.guns * gunWorth * shells) *
              t.morale /
              100 *
              t.trench *
              _heightFactor(map, battle, owner, t, troops),
    );
    // The defender: the city's owner, or on a road the nearer province's.
    final bonus = side != owner
        ? 1.0
        : battle.roadId != null
        ? roadBonus
        : cityDefenceBonus(state, map, battle.provinceId);
    final roll = luck(
      state.randomSeed,
      '$id|${t.microsecondsSinceEpoch}|$side',
    );
    // At least 1 man: tiny forces still end their battle.
    final kills = max(1, (strength * bonus * roll * perStep).round());
    final enemies = [
      for (final s in sides)
        if (s != side) s,
    ];
    final shares = _share(kills, [for (final e in enemies) menOf[e]!]);
    for (final (i, e) in enemies.indexed) {
      hit[e] = (hit[e] ?? 0) + shares[i];
    }
  }

  // 2. Each side's losses, shared over its troops by their size. Not
  //    capped at the men they have now: men joining during the hour (a
  //    garrison recruiting) are cut down too. [_lossesUntil] never takes
  //    more than a troop has.
  final plan = <String, PlannedLoss>{};
  for (final side in sides) {
    final own = [
      for (final t in troops)
        if (t.ownerId == side) t,
    ];
    final shares = _share(hit[side] ?? 0, [for (final t in own) t.men]);
    for (final (i, t) in own.indexed) {
      plan[_keyOf(t)] = PlannedLoss(
        men: t.men,
        morale: t.morale,
        loss: shares[i],
      );
    }
  }
  return _withBattle(
    next,
    battle.copyWith(
      plan: plan,
      shells: paidShells,
      stepStartedAt: t,
      nextStepAt: t.add(battleStep),
      hours: _withRow(battle.hours, _rowAt(state, battle, t)),
    ),
  );
}

/// [battle]'s row at story time [t]: each side that has fought in it (one
/// with no troops left at 0 men), with its men, morale and losses so far.
BattleHour _rowAt(GameState state, Battle battle, DateTime t) {
  final now = {for (final s in battleSides(state, battle)) s.playerId: s};
  final players = {
    for (final row in battle.hours)
      for (final s in row.sides) s.playerId,
    ...now.keys,
    ...battle.lossesTotal.keys,
  };
  return BattleHour(t, [
    for (final p in players)
      BattleSideAt(
        playerId: p,
        men: now[p]?.men ?? 0,
        morale: now[p]?.morale ?? 0,
        lost: battle.lossesTotal[p] ?? 0,
      ),
  ]);
}

/// What a battle's report shows: the battle numbered [number], running
/// or finished; when it ended and who won (null for a running one); and
/// its rows, a running one's ending with a row for now. Null if there is
/// no such battle.
({Battle battle, DateTime? endedAt, String? winnerId, List<BattleHour> rows})?
battleReport(GameState state, int number) {
  for (final b in state.battles) {
    if (b.number != number) continue;
    final now = _rowAt(state, b, state.gameTime);
    return (
      battle: b,
      endedAt: null,
      winnerId: null,
      rows: _withRow(b.hours, now),
    );
  }
  for (final f in state.finishedBattles) {
    if (f.battle.number != number) continue;
    return (
      battle: f.battle,
      endedAt: f.endedAt,
      winnerId: f.winnerId,
      rows: f.battle.hours,
    );
  }
  return null;
}

/// [hours] with [row] added; a row for the same moment (a plan made again
/// at once, the troops having changed) is replaced.
List<BattleHour> _withRow(List<BattleHour> hours, BattleHour row) => [
  if (hours.isNotEmpty && hours.last.time == row.time)
    ...hours.take(hours.length - 1)
  else
    ...hours,
  row,
];

/// [state] with [battle]'s planned losses taken off up to story time [t].
/// Each troop has then lost round(planned × the share of the hour gone by):
/// the result at a given time doesn't depend on how often this runs (frame
/// sizes). An army's morale follows from its losses since the hour began;
/// an army left with no men is gone.
GameState _lossesUntil(GameState state, Battle battle, DateTime t) {
  final started = battle.stepStartedAt;
  if (started == null || battle.plan.isEmpty) return state;
  final gone =
      (t.difference(started).inMicroseconds / battleStep.inMicroseconds).clamp(
        0.0,
        1.0,
      );
  final id = battle.provinceId;
  var next = state;
  final plan = {...battle.plan};
  final lost = <String, int>{};
  final events = <GameEvent>[];

  for (final MapEntry(key: key, value: p) in battle.plan.entries) {
    final target = (p.loss * gone).round();
    final due = target - p.applied;
    if (due <= 0) continue;
    plan[key] = p.withApplied(target);

    if (key == _garrisonKey) {
      final province = next.provinces[id]!;
      final owner = garrisonSide(province);
      final men = min(due, troopCount(province.garrison));
      if (men == 0) continue;
      lost[owner] = (lost[owner] ?? 0) + men;
      // Its guns fall in step with its men.
      final guns = gunsAfterLosses(
        province.guns,
        province.gunWear,
        troopCount(province.garrison),
        men,
      );
      next = next.copyWith(
        provinces: {
          ...next.provinces,
          id: province.copyWith(
            garrison: {
              ...province.garrison,
              'infantry': (province.garrison['infantry'] ?? 0) - men,
            },
            guns: guns.guns,
            gunWear: guns.wear,
          ),
        },
      );
      continue;
    }

    final army = next.armies
        .where((a) => a.id == key && _fights(a, battle))
        .firstOrNull;
    if (army == null) continue; // it left the battle
    final men = min(due, troopCount(army.units));
    lost[army.ownerId] = (lost[army.ownerId] ?? 0) + men;
    final left = troopCount(army.units) - men;
    final guns = gunsAfterLosses(
      army.guns,
      army.gunWear,
      troopCount(army.units),
      men,
    );
    if (left == 0) {
      events.add(
        ArmyDestroyed(
          t,
          id,
          army.ownerId,
          army.name,
          roadId: battle.roadId,
          battleNumber: battle.number,
        ),
      );
    }
    next = next.copyWith(
      armies: [
        for (final a in next.armies)
          if (a.id != army.id)
            a
          else if (left > 0)
            a.copyWith(
              units: {...a.units, 'infantry': (a.units['infantry'] ?? 0) - men},
              guns: guns.guns,
              gunWear: guns.wear,
              // Cornered, it has nothing left to lose.
              morale: battle.corneredIds.contains(a.id)
                  ? a.morale
                  : max(
                      0.0,
                      p.morale - moraleLossFactor * 100 * target / p.men,
                    ),
            ),
      ],
    );
  }

  return _withBattle(
    next,
    battle.copyWith(
      plan: plan,
      lossesToday: _sum(battle.lossesToday, lost),
      lossesTotal: _sum(battle.lossesTotal, lost),
    ),
  ).withEvents(events);
}

/// [state] after the losses up to story time [t] in battle [battleId]:
/// broken armies leave (retreat, or surrender if they have nowhere to go),
/// the battle ends if one side is left, and a new plan is due at once if
/// the troops changed (an army gone, broken, arrived or pulled out).
GameState _afterLosses(
  GameState state,
  GameMap map,
  String battleId,
  DateTime t,
) {
  var fought = _battleById(state, battleId)!;
  final id = fought.provinceId; // where events say it happened
  var next = state;

  // 1. Armies whose morale broke leave the battle. From a city they
  //    retreat to the nearest province of their own, or surrender if they
  //    have none; on a road they turn back the way they came, or are
  //    cornered if an enemy fighting here stands on it. Cornered armies
  //    stay, to the end.
  final events = <GameEvent>[];
  final surrendered = <String, int>{};
  final broken = [
    for (final a in next.armies)
      if (_fights(a, fought) &&
          isBroken(a) &&
          !fought.corneredIds.contains(a.id))
        a,
  ];
  for (final a in broken) {
    if (_wayBackBlocked(next, map, fought, a)) {
      fought = fought.copyWith(corneredIds: [...fought.corneredIds, a.id]);
      next = _withBattle(next, fought);
      continue;
    }
    final Army? retreating;
    if (fought.roadId != null) {
      retreating = _turnBack(a, map);
    } else {
      final path = retreatPath(next, map, a);
      retreating = path == null
          ? null
          : a
                .startRoad(path.first, path.sublist(1))
                .copyWith(waypoints: const [])
                .withStop(null)
                .withGather(null);
    }
    next = next.copyWith(
      armies: [
        for (final b in next.armies)
          if (b.id != a.id) b else ?retreating, // none: surrendered, gone
      ],
    );
    final men = troopCount(a.units);
    if (retreating == null) {
      surrendered[a.ownerId] = (surrendered[a.ownerId] ?? 0) + men;
      events.add(
        ArmySurrendered(
          t,
          id,
          a.ownerId,
          a.name,
          men,
          battleNumber: fought.number,
        ),
      );
    } else {
      events.add(
        ArmyBroke(
          t,
          id,
          a.ownerId,
          a.name,
          destinationOf(retreating, map),
          roadId: fought.roadId,
          battleNumber: fought.number,
        ),
      );
    }
  }
  var battle = fought;
  if (surrendered.isNotEmpty) {
    // Surrendered men count as lost.
    battle = battle.copyWith(
      lossesToday: _sum(battle.lossesToday, surrendered),
      lossesTotal: _sum(battle.lossesTotal, surrendered),
    );
    next = _withBattle(next, battle);
  }
  next = next.withEvents(events);

  // 2. One side left (or none): the battle is over.
  final troops = _troopsIn(next, battle);
  final sides = {for (final troop in troops) troop.ownerId};
  if (sides.length < 2) {
    final winner = sides.singleOrNull;
    next = next.withEvents([
      BattleEnded(
        t,
        id,
        winner,
        battle.lossesTotal,
        roadId: battle.roadId,
        battleNumber: battle.number,
      ),
    ]);
    // Kept for its report, with a last row: how it ended.
    final ended = battle.copyWith(
      hours: _withRow(battle.hours, _rowAt(next, battle, t)),
    );
    next = battle.roadId == null
        ? _endBattle(next, map, id, t)
        : _endRoadBattle(next, battle);
    return next.copyWith(
      battles: [
        for (final b in next.battles)
          if (b.id != battleId) b,
      ],
      finishedBattles: [
        ...next.finishedBattles,
        FinishedBattle(ended, t, winner),
      ],
    );
  }

  // 3. Not the troops the plan was made for: plan again now.
  final keys = {for (final troop in troops) _keyOf(troop)};
  final planned = battle.plan.keys.toSet();
  final changed = keys.length != planned.length || !keys.containsAll(planned);
  if (battle.plan.isNotEmpty && changed) {
    next = _withBattle(next, battle.copyWith(nextStepAt: t));
  }
  return next;
}

/// [state] with [battle] in place of the battle with the same id.
GameState _withBattle(GameState state, Battle battle) => state.copyWith(
  battles: [for (final b in state.battles) b.id == battle.id ? battle : b],
);

/// [state] with the armies [armyIds], broken when they ran into the battle
/// each now fights in, cornered there (see [Battle.corneredIds]).
GameState cornerArmies(GameState state, Set<String> armyIds) {
  var next = state;
  for (final a in state.armies) {
    if (!armyIds.contains(a.id)) continue;
    final battle = battleOf(next, a);
    if (battle == null || battle.corneredIds.contains(a.id)) continue;
    next = _withBattle(
      next,
      battle.copyWith(corneredIds: [...battle.corneredIds, a.id]),
    );
  }
  return next;
}

/// Whether an enemy fighting in road [battle] stands on [army]'s way back
/// to the city it came from. Never in a city's battle.
bool _wayBackBlocked(GameState state, GameMap map, Battle battle, Army army) {
  final roadId = battle.roadId;
  if (roadId == null) return false;
  final road = map.road(roadId);
  final back = road.otherEnd(army.provinceId) == road.provinceB ? -1 : 1;
  final km = kmFromA(road, army.provinceId, army.progress);
  return state.armies.any(
    (e) =>
        e.ownerId != army.ownerId &&
        _fights(e, battle) &&
        (kmFromA(road, e.provinceId, e.progress) - km) * back > 0,
  );
}

/// [army] turned back on its road, toward the city it came from: out of
/// its battle, its route dropped.
Army _turnBack(Army army, GameMap map) => army
    .copyWith(
      provinceId: map.road(army.roadId!).otherEnd(army.provinceId),
      progress: 1 - army.progress,
      path: const [],
      moving: true,
      waypoints: const [],
    )
    .withStop(null)
    .withGather(null);

/// [state] after road [battle] ended: the armies it stopped on their way,
/// still standing there, march on.
GameState _endRoadBattle(GameState state, Battle battle) => state.copyWith(
  armies: [
    for (final a in state.armies)
      if (battle.haltedIds.contains(a.id) && _fights(a, battle))
        a.copyWith(moving: true)
      else
        a,
  ],
);

/// [state] after the battle in [provinceId]'s city ended (at story time
/// [at]): the side left takes the city if it isn't theirs yet, and its
/// armies that were only passing through go on along their route.
GameState _endBattle(
  GameState state,
  GameMap map,
  String provinceId,
  DateTime at,
) {
  final standing = [
    for (final a in state.armies)
      if (a.roadId == null && a.provinceId == provinceId) a,
  ];
  if (standing.isEmpty) return state; // the garrison held, or nobody is left
  final next = captureIfFree(state, standing.first, provinceId, at: at);
  return next.copyWith(
    armies: [
      for (final a in next.armies)
        if (a.roadId != null || a.provinceId != provinceId)
          a
        else if (a.path.isNotEmpty)
          a.startRoad(a.path.first, a.path.sublist(1))
        else
          onToNextStop(a, next, map),
    ],
  );
}

/// The battle in [provinceId]'s city, or null. (Not one on a road near it.)
Battle? battleIn(GameState state, String provinceId) {
  for (final b in state.battles) {
    if (b.roadId == null && b.provinceId == provinceId) return b;
  }
  return null;
}

/// The battle [army] is fighting in, in a city or on a road, or null.
Battle? battleOf(GameState state, Army army) {
  for (final b in state.battles) {
    if (_fights(army, b)) return b;
  }
  return null;
}

/// The battle with id [id], or null.
Battle? _battleById(GameState state, String id) {
  for (final b in state.battles) {
    if (b.id == id) return b;
  }
  return null;
}

/// Whether [army] fights in [battle]: it stands in the battle's city, or,
/// on a road, it is one of the battle's armies still standing there.
bool _fights(Army army, Battle battle) => battle.roadId == null
    ? army.roadId == null && army.provinceId == battle.provinceId
    : army.roadId == battle.roadId &&
          !army.moving &&
          battle.armyIds.contains(army.id);

/// One side of a battle, as shown to players.
typedef BattleSide = ({
  String playerId,
  int men,
  int guns,
  double morale,
  int lost,
});

/// The sides fighting in [battle]: men and guns now, morale (averaged over its
/// troops by their size; a garrison counts with its province's morale) and
/// men lost since the battle began. The garrison's owner comes first.
List<BattleSide> battleSides(GameState state, Battle battle) {
  final troops = _troopsIn(state, battle);
  final players = {for (final t in troops) t.ownerId};
  return [
    for (final p in players) _side(p, troops, battle.lossesTotal[p] ?? 0),
  ];
}

/// [playerId]'s side among [troops], with [lost] men lost so far.
BattleSide _side(String playerId, List<_Troop> troops, int lost) {
  final own = troops.where((t) => t.ownerId == playerId);
  final men = own.fold(0, (n, t) => n + t.men);
  final guns = own.fold(0, (n, t) => n + t.guns);
  final morale = own.fold(0.0, (m, t) => m + t.morale * t.men) / men;
  return (playerId: playerId, men: men, guns: guns, morale: morale, lost: lost);
}

/// The high ground bonus of [troop] among [troops] in [battle]: against each
/// enemy it stands above (see [highGroundFactor]), averaged by their men.
/// On a road, by where the armies stand; in a city, the [defender]'s troops
/// stand at the city and each attacker on the road it came by, so attackers
/// have none over each other.
double _heightFactor(
  GameMap map,
  Battle battle,
  String defender,
  _Troop troop,
  List<_Troop> troops,
) {
  if (!map.hasHeights) return 1;
  double above(_Troop enemy) {
    if (battle.roadId != null) return slopeAbove(map, troop.army!, enemy.army!);
    double climb(_Troop t) =>
        approachSlope(map, battle.provinceId, t.army?.cameBy);
    if (troop.ownerId == defender) return climb(enemy);
    return enemy.ownerId == defender ? -climb(troop) : 0;
  }

  var men = 0;
  var sum = 0.0;
  for (final e in troops) {
    if (e.ownerId == troop.ownerId) continue;
    men += e.men;
    sum += e.men * highGroundFactor(above(e));
  }
  return men == 0 ? 1 : sum / men;
}

/// Each side's high ground bonus in [battle] now, by player: 1 for none;
/// averaged over its troops by their strength.
Map<String, double> highGround(GameState state, GameMap map, Battle battle) {
  final defender = garrisonSide(state.provinces[battle.provinceId]!);
  final troops = _troopsIn(state, battle);
  final strength = <String, double>{};
  final raised = <String, double>{};
  for (final t in troops) {
    final own = (t.men + t.guns * gunWorth) * t.morale * t.trench;
    final factor = _heightFactor(map, battle, defender, t, troops);
    strength[t.ownerId] = (strength[t.ownerId] ?? 0) + own;
    raised[t.ownerId] = (raised[t.ownerId] ?? 0) + own * factor;
  }
  return {
    for (final MapEntry(key: side, value: s) in strength.entries)
      side: s == 0 ? 1 : raised[side]! / s,
  };
}

/// The troops fighting in [battle]: in a city its garrison first (if it has
/// men; a neutral one as [neutralSide]), then the armies fighting, in list
/// order.
List<_Troop> _troopsIn(GameState state, Battle battle) {
  final province = state.provinces[battle.provinceId]!;
  final garrison = troopCount(province.garrison);
  return [
    if (battle.roadId == null && garrison > 0)
      (
        ownerId: garrisonSide(province),
        army: null,
        men: garrison,
        guns: province.guns,
        morale: province.morale,
        trench: 1.0,
      ),
    for (final a in state.armies)
      if (_fights(a, battle))
        (
          ownerId: a.ownerId,
          army: a,
          men: troopCount(a.units),
          guns: a.guns,
          morale: a.morale,
          trench: trenchCover(a),
        ),
  ];
}

/// The way from [army]'s city to the nearest other province of its owner,
/// by marching time, or null if it has none it can reach.
List<String>? retreatPath(GameState state, GameMap map, Army army) {
  Way? best;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    if (p.ownerId != army.ownerId || id == army.provinceId) continue;
    final way = findPath(state, map, army, army.provinceId, id);
    if (way == null) continue;
    if (best == null || way.days < best.days) best = way;
  }
  return best?.path;
}

/// [a] and [b] added up, player by player.
Map<String, int> _sum(Map<String, int> a, Map<String, int> b) => {
  ...a,
  for (final MapEntry(:key, :value) in b.entries) key: (a[key] ?? 0) + value,
};

/// [total] whole men split in proportion to [weights]: each gets the whole
/// part of its share, the men left over go to the largest remainders (ties
/// to the lower index, so the result never varies). The shares add up to
/// [total] exactly; none is above its weight if [total] is not above theirs.
List<int> _share(int total, List<int> weights) {
  final sum = weights.fold(0, (s, w) => s + w);
  if (sum == 0) return [for (final _ in weights) 0];
  final exact = [for (final w in weights) total * w / sum];
  final shares = [for (final e in exact) e.floor()];
  final left = total - shares.fold(0, (s, n) => s + n);
  final order = [for (var i = 0; i < weights.length; i++) i]
    ..sort((a, b) {
      final byRemainder = (exact[b] - shares[b]).compareTo(
        exact[a] - shares[a],
      );
      return byRemainder != 0 ? byRemainder : a.compareTo(b);
    });
  for (var k = 0; k < left; k++) {
    shares[order[k]]++;
  }
  return shares;
}
