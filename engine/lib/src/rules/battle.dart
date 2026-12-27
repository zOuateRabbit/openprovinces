import 'dart:math';

import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'luck.dart';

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
  final started = [
    for (final provinceId in state.provinces.keys)
      if (!fighting.contains(provinceId) &&
          sidesIn(state, provinceId).length >= 2)
        Battle(
          provinceId: provinceId,
          startedAt: state.gameTime,
          nextStepAt: state.gameTime,
        ),
  ];
  if (started.isEmpty) return state;
  return state.copyWith(battles: [...state.battles, ...started]);
}

/// [state] with every battle's steps fought up to the current story time.
GameState fightBattles(GameState state, GameMap map) {
  var next = state;
  for (final provinceId in [for (final b in state.battles) b.provinceId]) {
    while (true) {
      final battle = _battleIn(next, provinceId);
      if (battle == null || battle.nextStepAt.isAfter(next.gameTime)) break;
      next = _step(next, map, battle);
    }
  }
  return next;
}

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

  // 3. The battle goes on next hour, or ends with one side left.
  //    (Capture and armies moving on: step 9.3a part 2c.)
  final going = sidesIn(next, id).length >= 2;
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

/// The battle in [provinceId]'s city, or null.
Battle? _battleIn(GameState state, String provinceId) {
  for (final b in state.battles) {
    if (b.provinceId == provinceId) return b;
  }
  return null;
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
          ),
    ],
  );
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
