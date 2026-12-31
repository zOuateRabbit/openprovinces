import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'armies.dart';
import 'battle.dart';
import 'guns.dart';
import 'luck.dart';
import 'movement.dart';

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

/// How fast an army regains morale while it rests, per story day.
/// (placeholder)
const restMoralePerDay = 25.0;

/// [state] after [elapsed] story time of rest: every army standing in one
/// of its owner's cities, not fighting, regains [restMoralePerDay], up to
/// 100.
GameState restArmies(GameState state, Duration elapsed) {
  final gain =
      restMoralePerDay * elapsed.inMicroseconds / Duration.microsecondsPerDay;
  bool resting(Army a) =>
      a.roadId == null &&
      a.morale < 100 &&
      state.provinces[a.provinceId]!.ownerId == a.ownerId &&
      battleOf(state, a) == null;
  return state.copyWith(
    armies: [
      for (final a in state.armies)
        resting(a)
            ? a.copyWith(morale: (a.morale + gain).clamp(0.0, 100.0))
            : a,
    ],
  );
}

/// Below this morale a captured province may rebel. (placeholder)
const rebelMorale = 30.0;

/// The morale a province has just after it rebels. (placeholder)
const rebelledMorale = 50.0;

/// The chance, from 0 to 1, that [provinceId] rebels at the next story
/// midnight: (rebelMorale − morale) % for a captured province below
/// [rebelMorale] with none of its owner's armies in the city; 0 otherwise
/// (home provinces never rebel, nor a city being fought over).
double rebelChance(GameState state, String provinceId) {
  final province = state.provinces[provinceId]!;
  final owner = province.ownerId;
  if (owner == null || province.isHome) return 0;
  if (province.morale >= rebelMorale) return 0;
  if (battleIn(state, provinceId) != null) return 0;
  final guarded = state.armies.any(
    (a) => a.ownerId == owner && a.roadId == null && a.provinceId == provinceId,
  );
  return guarded ? 0 : (rebelMorale - province.morale) / 100;
}

/// The share of a rebel city's garrison that flees as an army; the rest is
/// lost. (placeholder)
const fleeShare = 0.5;

/// The morale of the army that fled a rebel city: beaten, like an army
/// that broke in battle. (placeholder)
const fledMorale = 10.0;

/// [state] after the daily rebellion check at story midnight [at]: each
/// province rolls against its [rebelChance]. A rebel province goes back to
/// its previous owner (neutral if it had none, or if that nation is out of
/// the match), at [rebelledMorale], and
/// loses its recruits and garrison: [fleeShare] of the garrison flees as
/// an army to its owner's nearest city (lost too if there is none), the
/// rest is lost.
GameState rebel(GameState state, GameMap map, DateTime at) {
  final day = '${at.year}-${at.month}-${at.day}';
  final rebels = [
    for (final id in state.provinces.keys)
      if (roll(state.randomSeed, 'rebel:$id:$day') < rebelChance(state, id)) id,
  ];
  var next = state;
  for (final id in rebels) {
    next = _rebelIn(next, map, id, at);
  }
  return next;
}

/// [state] after [provinceId] rebelled at [at] (see [rebel]).
GameState _rebelIn(
  GameState state,
  GameMap map,
  String provinceId,
  DateTime at,
) {
  final province = state.provinces[provinceId]!;
  final owner = province.ownerId!;
  final previous = province.previousOwnerId;
  final isOut = state.players.any((p) => p.id == previous && p.eliminated);
  final backTo = isOut ? null : previous;
  var next = state.copyWith(
    provinces: {...state.provinces, provinceId: _rebelled(province, backTo)},
  );

  // The men who flee: an army leaving the city for the owner's nearest one.
  final men = ((province.garrison['infantry'] ?? 0) * fleeShare).floor();
  Army? fled = men == 0
      ? null
      : Army(
          id: 'army-${next.nextArmyNumber}',
          name: freeArmyName(next, owner),
          ownerId: owner,
          units: {'infantry': men}, // MVP: infantry only
          provinceId: provinceId,
          morale: fledMorale,
          targetMen: men,
          targetGuns: 0, // it flees without guns
        );
  final path = fled == null ? null : retreatPath(next, map, fled);
  fled = path == null ? null : fled!.startRoad(path.first, path.sublist(1));
  if (fled != null) {
    next = next.copyWith(
      armies: [...next.armies, fled],
      nextArmyNumber: next.nextArmyNumber + 1,
    );
  }
  return next.withEvents([
    ProvinceRebelled(
      at,
      provinceId,
      owner,
      backTo,
      fledMen: fled == null ? 0 : men,
      fledToId: fled == null ? null : destinationOf(fled, map),
    ),
  ]);
}

/// [province] after it rebelled: back to [ownerId] (null: neutral), its
/// buildings damaged.
ProvinceState _rebelled(ProvinceState province, String? ownerId) =>
    province.takenBy(
      ownerId: ownerId,
      previousOwnerId: province.ownerId,
      morale: rebelledMorale,
      guns: capturedGuns(province),
    );

/// [province] with its morale moved by at most [step] toward [target].
ProvinceState _drifted(ProvinceState province, double? target, double step) {
  if (target == null || province.morale == target) return province;
  final morale = province.morale < target
      ? (province.morale + step).clamp(0.0, target)
      : (province.morale - step).clamp(target, 100.0);
  return province.copyWith(morale: morale);
}
