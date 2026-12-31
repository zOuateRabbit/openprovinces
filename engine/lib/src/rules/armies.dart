import 'dart:math';

import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';

/// [state] with a new army of [men] raised from the garrison of
/// [provinceId], one of [playerId]'s provinces. It stands in that city and
/// is named after the player's armies: "1st Army", "2nd Army"... Its troop
/// target is its size: it refills to [men]; its gun target is 0, the guns
/// it has.
GameState raiseArmy(
  GameState state,
  String playerId,
  String provinceId,
  int men,
) {
  final province = _ownProvince(state, playerId, provinceId);
  _checkMen(men, province.garrison['infantry'] ?? 0, 'the garrison');
  final army = Army(
    id: 'army-${state.nextArmyNumber}',
    name: freeArmyName(state, playerId),
    ownerId: playerId,
    units: {'infantry': men}, // MVP: infantry only
    provinceId: provinceId,
    targetMen: men,
    targetGuns: 0,
  );
  return state.copyWith(
    provinces: {...state.provinces, provinceId: _withGarrison(province, -men)},
    armies: [...state.armies, army],
    nextArmyNumber: state.nextArmyNumber + 1,
  );
}

/// [state] with [men] taken from the garrison into army [armyId], which
/// stands in one of [playerId]'s cities. Its troop target rises to its new
/// size if that is more.
GameState reinforce(GameState state, String playerId, String armyId, int men) {
  final (army, province) = _armyInOwnCity(state, playerId, armyId);
  _checkMen(men, province.garrison['infantry'] ?? 0, 'the garrison');
  final bigger = _withUnits(army, men);
  final size = troopCount(bigger.units);
  final target = army.targetMen;
  return _replace(
    state,
    army,
    target != null && target < size ? bigger.withTarget(size) : bigger,
    _withGarrison(province, -men),
  );
}

/// [state] with [men] of army [armyId] left in the garrison of the own city
/// it stands in. Leaving all its men disbands the army: its guns stay in
/// the city too.
GameState leaveGarrison(
  GameState state,
  String playerId,
  String armyId,
  int men,
) {
  final (army, province) = _armyInOwnCity(state, playerId, armyId);
  _checkMen(men, army.units['infantry'] ?? 0, 'the army');
  final left = men == troopCount(army.units) ? null : _withUnits(army, -men);
  // Its troop target falls to what is left, or it would take them back.
  final target = army.targetMen;
  final size = left == null ? 0 : troopCount(left.units);
  final kept = left != null && target != null && target > size
      ? left.withTarget(size)
      : left;
  final city = _withGarrison(province, men);
  return _replace(
    state,
    army,
    kept,
    left == null ? city.copyWith(guns: city.guns + army.guns) : city,
  );
}

/// [state] with [men] and [guns] of [playerId]'s army [armyId] split off
/// into a new army, standing in the same place with the same morale,
/// trenches and fire mode, and the next free name. The targets it refills
/// to are shared out: men by men, guns by guns (by men if it has none).
/// Throws unless it stands still, out of any battle, and keeps some men.
GameState splitArmy(
  GameState state,
  String playerId,
  String armyId, {
  required int men,
  int guns = 0,
}) {
  final army = state.armies.firstWhere(
    (a) => a.id == armyId,
    orElse: () => throw ArgumentError('No army $armyId'),
  );
  if (army.ownerId != playerId) {
    throw StateError('Army $armyId does not belong to $playerId');
  }
  if (army.moving) throw StateError('Cannot split on the march');
  if (battleOf(state, army) != null) {
    throw StateError('Cannot split during a battle');
  }
  final had = troopCount(army.units);
  _checkMen(men, had - 1, 'the army (one man must stay)');
  if (guns < 0 || guns > army.guns) {
    throw StateError('Cannot move $guns guns: the army has ${army.guns}');
  }
  final allGuns = guns > 0 && guns == army.guns;
  // Its parts of the targets.
  final target = army.targetMen;
  final men2 = target == null ? null : max(1, (target * men / had).round());
  final gunTarget = army.targetGuns;
  final guns2 = gunTarget == null
      ? null
      : army.guns > 0
      ? (gunTarget * guns / army.guns).round()
      : (gunTarget * men / had).round();
  final split = Army(
    id: 'army-${state.nextArmyNumber}',
    name: freeArmyName(state, playerId),
    ownerId: playerId,
    units: {'infantry': men}, // MVP: infantry only
    morale: army.morale,
    provinceId: army.provinceId,
    roadId: army.roadId,
    progress: army.progress,
    targetMen: men2,
    guns: guns,
    gunWear: allGuns ? army.gunWear : 0, // else it stays with the others
    targetGuns: guns2,
    fireMode: army.fireMode,
    dugIn: army.dugIn,
    cameBy: army.cameBy,
  );
  final left = _withUnits(army, -men)
      .copyWith(guns: army.guns - guns, gunWear: allGuns ? 0 : army.gunWear)
      .withTarget(target == null ? null : max(1, target - men2!))
      .withGunTarget(gunTarget == null ? null : gunTarget - guns2!);
  return state.copyWith(
    armies: [for (final a in state.armies) a.id == armyId ? left : a, split],
    nextArmyNumber: state.nextArmyNumber + 1,
  );
}

/// [state] with army [armyId]'s troop target set to [men] (null: it no
/// longer refills). Only the army's owner, [playerId], may set it.
GameState setTroopTarget(
  GameState state,
  String playerId,
  String armyId,
  int? men,
) {
  final army = state.armies.firstWhere(
    (a) => a.id == armyId,
    orElse: () => throw ArgumentError('No army $armyId'),
  );
  if (army.ownerId != playerId) {
    throw StateError('Army $armyId does not belong to $playerId');
  }
  if (men != null && men <= 0) {
    throw ArgumentError('A troop target must be at least 1 man, not $men');
  }
  return state.copyWith(
    armies: [
      for (final a in state.armies) a.id == armyId ? a.withTarget(men) : a,
    ],
  );
}

/// [state] with army [armyId]'s gun target set to [guns] (null: it neither
/// takes nor leaves guns). Only the army's owner, [playerId], may set it.
GameState setArmyGunTarget(
  GameState state,
  String playerId,
  String armyId,
  int? guns,
) {
  final army = state.armies.firstWhere(
    (a) => a.id == armyId,
    orElse: () => throw ArgumentError('No army $armyId'),
  );
  if (army.ownerId != playerId) {
    throw StateError('Army $armyId does not belong to $playerId');
  }
  if (guns != null && guns < 0) {
    throw ArgumentError('A gun target of $guns');
  }
  return state.copyWith(
    armies: [
      for (final a in state.armies) a.id == armyId ? a.withGunTarget(guns) : a,
    ],
  );
}

/// [state] with army [armyId] refilled in [provinceId]'s city, which it
/// stands in or passes through: if the city is its owner's and no battle
/// is fought there, it takes men from the garrison, up to its troop target
/// (all the garrison has, if that is less); and it takes the city's guns
/// up to its gun target, or leaves those above it there.
GameState refillArmy(GameState state, String armyId, String provinceId) {
  final army = state.armies.where((a) => a.id == armyId).firstOrNull;
  final province = state.provinces[provinceId];
  if (army == null || province == null) return state;
  if (province.ownerId != army.ownerId) return state;
  if (battleIn(state, provinceId) != null) return state;
  final target = army.targetMen;
  final men = target == null
      ? 0
      : max(
          0,
          min(
            target - troopCount(army.units),
            province.garrison['infantry'] ?? 0,
          ),
        );
  // Guns: up to its target from the city's (positive), or back (negative).
  final gunTarget = army.targetGuns;
  final guns = gunTarget == null
      ? 0
      : gunTarget > army.guns
      ? min(gunTarget - army.guns, province.guns)
      : gunTarget - army.guns;
  if (men == 0 && guns == 0) return state;
  return state.copyWith(
    armies: [
      for (final a in state.armies)
        a.id == armyId ? _withUnits(a, men).copyWith(guns: a.guns + guns) : a,
    ],
    provinces: {
      ...state.provinces,
      provinceId: _withGarrison(
        province,
        -men,
      ).copyWith(guns: province.guns - guns),
    },
  );
}

/// [state] with every army that stands in a city refilled there (see
/// [refillArmy]), in list order: two armies in one city share its
/// garrison and guns, the first served first.
GameState refillArmies(GameState state) {
  var next = state;
  for (final a in state.armies) {
    if (a.roadId == null) next = refillArmy(next, a.id, a.provinceId);
  }
  return next;
}

/// The province [provinceId], checked to belong to [playerId].
ProvinceState _ownProvince(
  GameState state,
  String playerId,
  String provinceId,
) {
  final province = state.provinces[provinceId];
  if (province == null) throw ArgumentError('No province $provinceId');
  if (province.ownerId != playerId) {
    throw StateError('Province $provinceId does not belong to $playerId');
  }
  return province;
}

/// Army [armyId] of [playerId], standing in one of [playerId]'s cities,
/// and that city's province state.
(Army, ProvinceState) _armyInOwnCity(
  GameState state,
  String playerId,
  String armyId,
) {
  final army = state.armies.firstWhere(
    (a) => a.id == armyId,
    orElse: () => throw ArgumentError('No army $armyId'),
  );
  if (army.ownerId != playerId) {
    throw StateError('Army $armyId does not belong to $playerId');
  }
  if (army.roadId != null) {
    throw StateError('Army $armyId is on a road, not in a city');
  }
  return (army, _ownProvince(state, playerId, army.provinceId));
}

/// Throws unless 0 < [men] <= [available].
void _checkMen(int men, int available, String from) {
  if (men <= 0 || men > available) {
    throw StateError('Cannot move $men men: $from has $available');
  }
}

/// [province] with [men] more infantry in its garrison (fewer if negative).
ProvinceState _withGarrison(ProvinceState province, int men) =>
    province.copyWith(
      garrison: {
        ...province.garrison,
        'infantry': (province.garrison['infantry'] ?? 0) + men,
      },
    );

/// [army] with [men] more infantry (fewer if negative).
Army _withUnits(Army army, int men) => army.copyWith(
  units: {...army.units, 'infantry': (army.units['infantry'] ?? 0) + men},
);

/// [state] with [army] replaced by [updated] (removed if null), and the
/// province it stands in replaced by [province].
GameState _replace(
  GameState state,
  Army army,
  Army? updated,
  ProvinceState province,
) => state.copyWith(
  armies: [
    // `?updated`: added only if not null (a disbanded army just disappears).
    for (final a in state.armies)
      if (a.id != army.id) a else ?updated,
  ],
  provinces: {...state.provinces, army.provinceId: province},
);

/// The first of "1st Army", "2nd Army"... that [playerId] doesn't use.
String freeArmyName(GameState state, String playerId) {
  final used = {
    for (final a in state.armies)
      if (a.ownerId == playerId) a.name,
  };
  for (var n = 1; ; n++) {
    final name = '${_ordinal(n)} Army';
    if (!used.contains(name)) return name;
  }
}

/// 1 -> "1st", 2 -> "2nd", 3 -> "3rd", 4 -> "4th", 11 -> "11th", 21 -> "21st".
String _ordinal(int n) {
  final lastTwo = n % 100;
  if (lastTwo >= 11 && lastTwo <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}
