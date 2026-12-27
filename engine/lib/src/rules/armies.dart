import '../model/game_state.dart';
import '../model/match_state.dart';

/// [state] with a new army of [men] raised from the garrison of
/// [provinceId], one of [playerId]'s provinces. It stands in that city and
/// is named after the player's armies: "1st Army", "2nd Army"...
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
  );
  return state.copyWith(
    provinces: {...state.provinces, provinceId: _withGarrison(province, -men)},
    armies: [...state.armies, army],
    nextArmyNumber: state.nextArmyNumber + 1,
  );
}

/// [state] with [men] taken from the garrison into army [armyId], which
/// stands in one of [playerId]'s cities.
GameState reinforce(GameState state, String playerId, String armyId, int men) {
  final (army, province) = _armyInOwnCity(state, playerId, armyId);
  _checkMen(men, province.garrison['infantry'] ?? 0, 'the garrison');
  return _replace(
    state,
    army,
    _withUnits(army, men),
    _withGarrison(province, -men),
  );
}

/// [state] with [men] of army [armyId] left in the garrison of the own city
/// it stands in. Leaving all its men disbands the army.
GameState leaveGarrison(
  GameState state,
  String playerId,
  String armyId,
  int men,
) {
  final (army, province) = _armyInOwnCity(state, playerId, armyId);
  _checkMen(men, army.units['infantry'] ?? 0, 'the army');
  final left = men == troopCount(army.units) ? null : _withUnits(army, -men);
  return _replace(state, army, left, _withGarrison(province, men));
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
