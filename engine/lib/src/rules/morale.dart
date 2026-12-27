import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';

/// Morale a home province aims at. (placeholder)
const homeMorale = 100.0;

/// Morale a captured province aims at with no neighbour of its owner's.
/// (placeholder)
const conqueredMorale = 40.0;

/// Morale a captured province gains, on top of [conqueredMorale], when all
/// its neighbours are its owner's. (placeholder)
const neighbourMorale = 60.0;

/// Morale lost from the target while an enemy army threatens the province.
/// (placeholder)
const threatMorale = 20.0;

/// How fast a province's morale moves toward its target, per story day.
/// (placeholder)
const moraleDriftPerDay = 5.0;

/// The morale [provinceId] is drifting toward; null if it is neutral (its
/// morale stays where it is).
///
/// A home province aims at [homeMorale]. A captured one aims at
/// [conqueredMorale], plus [neighbourMorale] times the share of its
/// neighbours its owner holds. Either loses [threatMorale] while an enemy
/// army stands in it, in a neighbouring city or on one of its roads.
double? targetMorale(GameState state, GameMap map, String provinceId) {
  final province = state.provinces[provinceId]!;
  final owner = province.ownerId;
  if (owner == null) return null;
  final roads = map.roadsOf(provinceId);
  final neighbours = [for (final r in roads) r.otherEnd(provinceId)];
  final base = province.isHome
      ? homeMorale
      : conqueredMorale +
            neighbourMorale * _ownedShare(state, neighbours, owner);
  final threatened = state.armies.any(
    (a) =>
        a.ownerId != owner &&
        (a.roadId == null
            ? a.provinceId == provinceId || neighbours.contains(a.provinceId)
            : roads.any((r) => r.id == a.roadId)),
  );
  return (base - (threatened ? threatMorale : 0)).clamp(0, 100);
}

/// The share of [neighbours] that [owner] holds; 1 for a province with none.
double _ownedShare(GameState state, List<String> neighbours, String owner) {
  if (neighbours.isEmpty) return 1;
  final owned = neighbours.where((n) => state.provinces[n]!.ownerId == owner);
  return owned.length / neighbours.length;
}

/// [state] after [elapsed] story time of morale drift: each owned
/// province's morale moves toward its [targetMorale] by [moraleDriftPerDay],
/// without passing it.
GameState driftMorale(GameState state, GameMap map, Duration elapsed) {
  final step =
      moraleDriftPerDay * elapsed.inMicroseconds / Duration.microsecondsPerDay;
  return state.copyWith(
    provinces: {
      for (final MapEntry(key: id, value: province) in state.provinces.entries)
        id: _drifted(province, targetMorale(state, map, id), step),
    },
  );
}

/// [province] with its morale moved by at most [step] toward [target].
ProvinceState _drifted(ProvinceState province, double? target, double step) {
  if (target == null || province.morale == target) return province;
  final morale = province.morale < target
      ? (province.morale + step).clamp(0.0, target)
      : (province.morale - step).clamp(target, 100.0);
  return province.copyWith(morale: morale);
}
