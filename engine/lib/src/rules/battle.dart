import 'dart:math';

import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'capture.dart';
import 'luck.dart';
import 'movement.dart';
import 'pathfinding.dart';

const battleStep = Duration(hours: 1);
const damagePerDay = 0.25; // share of its strength a side kills per story day
const cityBonus = 1.25; // for the city's owner, on top of the terrain
const terrainBonus = {
  Terrain.plains: 1.0,
  Terrain.forest: 1.1,
  Terrain.hills: 1.2,
  Terrain.urban: 1.3,
  Terrain.mountains: 1.4,
};
const moraleLossFactor = 1.5; // losing x % of its men costs 1.5 Ã— x morale
const breakMorale = 25.0; // below this an army breaks and leaves
const pullOutMorale = 10.0; // the cost of leaving a battle by order

/// One body of troops in a battle: the city's garrison (armyId null) or an
/// army.
typedef _Troop = ({String ownerId, String? armyId, int men, double morale});

/// Whether [provinceId]'s city holds troops hostile to [playerId]: a
/// garrison of another player, or another player's army standing there.
/// (An unowned garrison is not a side, see [sidesIn].)
bool hasEnemiesIn(GameState state, String provinceId, String playerId) {
  final province = state.provinces[provinceId]!;
  final owner = province.ownerId;
  if (owner != null && owner != playerId && troopCount(province.garrison) > 0) {
    return true;
  }
  return state.armies.any(
    (a) =>
        a.ownerId != playerId &&
        a.roadId == null && // standing in the city, not passing on a road
        a.provinceId == provinceId,
  );
}

/// The players with troops in [provinceId]'s city: the garrison's owner
/// (if it has men) and the owners of the armies standing there.
Set<String> sidesIn(GameState state, String provinceId) {
  final province = state.provinces[provinceId]!;
  return {
    if (province.ownerId != null && troopCount(province.garrison) > 0)
      province.ownerId!,
    for (final a in state.armies)
      if (a.roadId == null && a.provinceId == provinceId) a.ownerId,
  };
}

/// [state] with a battle in every city that holds two or more sides and has
/// none yet. Its first step is due at once.
GameState startBattles(GameState state) {
  final fighting = {for (final b in state.battles) b.provinceId};
  final now = state.gameTime;
  final started = [
    for (final provinceId in state.provinces.keys)
      if (!fighting.contains(provinceId) &&
          sidesIn(state, provinceId).length >= 2)
        Battle(
          provinceId: provinceId,
          startedAt: now,
          nextStepAt: now,
          dayEndsAt: _nextMidnight(now),
        ),
  ];
  if (started.isEmpty) return state;
  return state.copyWith(battles: [...state.battles, ...started]).withEvents([
    for (final b in started)
      BattleStarted(now, b.provinceId, sidesIn(state, b.provinceId).toList()),
  ]);
}

/// The story midnight after [time] (UTC).
DateTime _nextMidnight(DateTime time) =>
    DateTime.utc(time.year, time.month, time.day + 1);

/// [state] with every battle's steps fought up to the current story time,
/// and a recap at every story midnight passed.
GameState fightBattles(GameState state, GameMap map) {
  var next = state;
  for (final provinceId in [for (final b in state.battles) b.provinceId]) {
    while (true) {
      final battle = battleIn(next, provinceId);
      if (battle == null || battle.nextStepAt.isAfter(next.gameTime)) break;
      // Midnight before this step: the day's recap first.
      next = !battle.dayEndsAt.isAfter(battle.nextStepAt)
          ? _endDay(next, battle)
          : _step(next, map, battle);
    }
  }
  return next;
}

/// [state] with [battle]'s day closed: its recap, and a new day begun.
GameState _endDay(GameState state, Battle battle) => state
    .copyWith(
      battles: [
        for (final b in state.battles)
          if (b.provinceId != battle.provinceId)
            b
          else
            b.copyWith(
              day: b.day + 1,
              dayEndsAt: _nextMidnight(b.dayEndsAt),
              lossesToday: const {},
            ),
      ],
    )
    .withEvents([
      BattleDay(
        battle.dayEndsAt,
        battle.provinceId,
        battle.day,
        battle.lossesToday,
      ),
    ]);

/// One hour of fighting in [battle]'s city.
GameState _step(GameState state, GameMap map, Battle battle) {
  final id = battle.provinceId;
  final owner = state.provinces[id]!.ownerId;
  final troops = _troopsIn(state, id);
  final sides = {for (final t in troops) t.ownerId};
  final menOf = {
    for (final s in sides)
      s: troops.where((t) => t.ownerId == s).fold(0, (n, t) => n + t.men),
  };

  // 1. What each side kills, shared over its enemies by their size.
  final perStep =
      damagePerDay * battleStep.inMicroseconds / Duration.microsecondsPerDay;
  final hit = <String, int>{};
  for (final side in sides) {
    final strength = troops
        .where((t) => t.ownerId == side)
        .fold(0.0, (s, t) => s + t.men * t.morale / 100);
    final bonus = side == owner
        ? cityBonus * terrainBonus[map.province(id).terrain]!
        : 1.0;
    final roll = luck(
      state.randomSeed,
      '$id|${battle.nextStepAt.microsecondsSinceEpoch}|$side',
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

  // 2. Each side's losses, shared over its troops by their size.
  var next = state;
  final lost = <String, int>{};
  for (final side in sides) {
    lost[side] = min(hit[side] ?? 0, menOf[side]!);
    final own = [
      for (final t in troops)
        if (t.ownerId == side) t,
    ];
    final shares = _share(lost[side]!, [for (final t in own) t.men]);
    for (final (i, t) in own.indexed) {
      next = _lose(next, id, t, shares[i]);
    }
  }
  final at = battle.nextStepAt; // when this step happens
  final events = <GameEvent>[
    for (final a in state.armies)
      if (troops.any((t) => t.armyId == a.id) &&
          !next.armies.any((b) => b.id == a.id))
        ArmyDestroyed(at, id, a.ownerId, a.name),
  ];

  // 3. Armies whose morale broke leave the battle: they retreat to the
  //    nearest province of their own, or surrender if they have none.
  final broken = [
    for (final a in next.armies)
      if (a.roadId == null && a.provinceId == id && a.morale < breakMorale) a,
  ];
  for (final a in broken) {
    final path = _retreatPath(next, map, a);
    // On a road: out of the battle.
    final retreating = path == null
        ? null
        : a.startRoad(path.first, path.sublist(1));
    next = next.copyWith(
      armies: [
        for (final b in next.armies)
          if (b.id != a.id) b else ?retreating, // none: surrendered, gone
      ],
    );
    if (retreating == null) {
      lost[a.ownerId] = lost[a.ownerId]! + troopCount(a.units);
      events.add(
        ArmySurrendered(at, id, a.ownerId, a.name, troopCount(a.units)),
      );
    } else {
      events.add(
        ArmyBroke(at, id, a.ownerId, a.name, destinationOf(retreating, map)),
      );
    }
  }
  next = next.withEvents(events);

  // 4. The battle goes on next hour, or ends with one side left.
  final going = sidesIn(next, id).length >= 2;
  if (!going) {
    next = next.withEvents([
      BattleEnded(
        at,
        id,
        sidesIn(next, id).singleOrNull,
        _sum(battle.lossesTotal, lost),
      ),
    ]);
    next = _endBattle(next, id, at);
  }
  return next.copyWith(
    battles: [
      for (final b in next.battles)
        if (b.provinceId != id)
          b
        else if (going)
          b.copyWith(
            nextStepAt: b.nextStepAt.add(battleStep),
            lossesToday: _sum(b.lossesToday, lost),
            lossesTotal: _sum(b.lossesTotal, lost),
          ),
    ],
  );
}

/// [state] after the battle in [provinceId]'s city ended (at story time
/// [at]): the side left takes the city if it isn't theirs yet, and its
/// armies that were only passing through go on along their route.
GameState _endBattle(GameState state, String provinceId, DateTime at) {
  final standing = [
    for (final a in state.armies)
      if (a.roadId == null && a.provinceId == provinceId) a,
  ];
  if (standing.isEmpty) return state; // the garrison held, or nobody is left
  final next = captureIfFree(state, standing.first, provinceId, at: at);
  return next.copyWith(
    armies: [
      for (final a in next.armies)
        if (a.roadId == null && a.provinceId == provinceId && a.path.isNotEmpty)
          a.startRoad(a.path.first, a.path.sublist(1))
        else
          a,
    ],
  );
}

/// The battle in [provinceId]'s city, or null.
Battle? battleIn(GameState state, String provinceId) {
  for (final b in state.battles) {
    if (b.provinceId == provinceId) return b;
  }
  return null;
}

/// One side of a battle, as shown to players.
typedef BattleSide = ({String playerId, int men, double morale, int lost});

/// The sides fighting in [battle]: men now, morale (averaged over its
/// troops by their size; a garrison counts with its province's morale) and
/// men lost since the battle began. The garrison's owner comes first.
List<BattleSide> battleSides(GameState state, Battle battle) {
  final troops = _troopsIn(state, battle.provinceId);
  final players = {for (final t in troops) t.ownerId};
  return [
    for (final p in players) _side(p, troops, battle.lossesTotal[p] ?? 0),
  ];
}

/// [playerId]'s side among [troops], with [lost] men lost so far.
BattleSide _side(String playerId, List<_Troop> troops, int lost) {
  final own = troops.where((t) => t.ownerId == playerId);
  final men = own.fold(0, (n, t) => n + t.men);
  final morale = own.fold(0.0, (m, t) => m + t.morale * t.men) / men;
  return (playerId: playerId, men: men, morale: morale, lost: lost);
}

/// The troops fighting in [provinceId]'s city: its garrison first (if it has
/// an owner and men), then the armies standing there, in list order.
List<_Troop> _troopsIn(GameState state, String provinceId) {
  final province = state.provinces[provinceId]!;
  final owner = province.ownerId;
  final garrison = troopCount(province.garrison);
  return [
    if (owner != null && garrison > 0)
      (ownerId: owner, armyId: null, men: garrison, morale: province.morale),
    for (final a in state.armies)
      if (a.roadId == null && a.provinceId == provinceId)
        (
          ownerId: a.ownerId,
          armyId: a.id,
          men: troopCount(a.units),
          morale: a.morale,
        ),
  ];
}

/// [state] with [men] of [troop] killed. An army left with no men is gone.
GameState _lose(GameState state, String provinceId, _Troop troop, int men) {
  if (men == 0) return state;
  final armyId = troop.armyId;
  if (armyId == null) {
    final province = state.provinces[provinceId]!;
    return state.copyWith(
      provinces: {
        ...state.provinces,
        provinceId: province.copyWith(
          garrison: {
            ...province.garrison,
            'infantry': (province.garrison['infantry'] ?? 0) - men,
          },
        ),
      },
    );
  }
  return state.copyWith(
    armies: [
      for (final a in state.armies)
        if (a.id != armyId)
          a
        else if (troopCount(a.units) > men)
          a.copyWith(
            units: {...a.units, 'infantry': (a.units['infantry'] ?? 0) - men},
            morale: max(
              0.0,
              a.morale - moraleLossFactor * 100 * men / troopCount(a.units),
            ),
          ),
    ],
  );
}

/// The way from [army]'s city to the nearest other province of its owner,
/// by marching time, or null if it has none it can reach.
List<String>? _retreatPath(GameState state, GameMap map, Army army) {
  List<String>? best;
  var bestCost = double.infinity;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    if (p.ownerId != army.ownerId || id == army.provinceId) continue;
    final path = findPath(map, army.provinceId, id);
    if (path == null) continue;
    final cost = pathCost(map, path);
    if (cost < bestCost) {
      best = path;
      bestCost = cost;
    }
  }
  return best;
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
