import 'dart:math';

import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'movement.dart';

/// How far apart armies stopped on one road can be and still merge, in km.
/// (placeholder)
const mergeKm = 1.0;

/// Why [armies] can't merge into one, or null if they can: two or more of
/// one owner, none fighting, all standing in the same city or stopped on
/// the same road within [mergeKm].
String? whyNotMerge(GameState state, GameMap map, List<Army> armies) {
  if (armies.length < 2) return 'It takes two armies to merge';
  final first = armies.first;
  if (armies.any((a) => a.ownerId != first.ownerId)) {
    return 'They have different owners';
  }
  if (armies.any((a) => battleOf(state, a) != null)) {
    return 'Not during a battle';
  }
  if (armies.any((a) => a.moving)) return 'Not on the march: stop them first';
  if (armies.any((a) => a.roadId != first.roadId)) {
    return 'They are not in the same place';
  }
  final roadId = first.roadId;
  if (roadId == null) {
    return armies.any((a) => a.provinceId != first.provinceId)
        ? 'They are not in the same place'
        : null;
  }
  final road = map.road(roadId);
  final kms = [for (final a in armies) kmFromA(road, a.provinceId, a.progress)];
  return kms.reduce(max) - kms.reduce(min) > mergeKm
      ? 'They are too far apart on the road'
      : null;
}

/// The army [armies] (at least one) would become together. The biggest one
/// (the first of them, if equal) takes in the others: it keeps its name,
/// its place and its orders. Men and guns are added up, and the targets
/// they refill to; morale and trenches are averaged by men.
Army mergedArmy(List<Army> armies) {
  final into = armies.reduce(
    (a, b) => troopCount(b.units) > troopCount(a.units) ? b : a,
  );
  final men = armies.fold(0, (n, a) => n + troopCount(a.units));
  double byMen(double Function(Army) of) =>
      armies.fold(0.0, (s, a) => s + of(a) * troopCount(a.units)) / men;
  final units = <String, int>{};
  for (final a in armies) {
    for (final MapEntry(:key, :value) in a.units.entries) {
      units[key] = (units[key] ?? 0) + value;
    }
  }
  // Fractions of guns lost may add up to a whole one.
  final wear = armies.fold(0.0, (s, a) => s + a.gunWear);
  final guns = armies.fold(0, (n, a) => n + a.guns) - wear.floor();
  return into
      .copyWith(
        units: units,
        guns: guns,
        gunWear: wear - wear.floor(),
        morale: byMen((a) => a.morale),
        dugIn: byMen((a) => a.dugIn),
      )
      .withTarget(
        _targets(armies, (a) => a.targetMen, (a) => troopCount(a.units)),
      )
      .withGunTarget(_targets(armies, (a) => a.targetGuns, (a) => a.guns));
}

/// The targets of [armies] added up, one without a target counting for what
/// it [has]; null if none has one.
int? _targets(
  List<Army> armies,
  int? Function(Army) target,
  int Function(Army) has,
) => armies.every((a) => target(a) == null)
    ? null
    : armies.fold(0, (n, a) => n! + (target(a) ?? has(a)));

/// [state] with [playerId]'s armies [armyIds] merged into one (see
/// [mergedArmy]). Throws if they can't merge (see [whyNotMerge]). Enemy
/// guns ordered to bombard one of them now have the merged one as target.
GameState mergeArmies(
  GameState state,
  GameMap map,
  String playerId,
  List<String> armyIds,
) {
  final ids = armyIds.toSet();
  final armies = [
    for (final a in state.armies)
      if (ids.contains(a.id)) a,
  ];
  if (armies.length != ids.length) {
    throw ArgumentError('No such armies: ${armyIds.join(', ')}');
  }
  if (armies.any((a) => a.ownerId != playerId)) {
    throw StateError('Not all of these armies belong to $playerId');
  }
  final why = whyNotMerge(state, map, armies);
  if (why != null) throw StateError('Cannot merge: $why');
  final merged = mergedArmy(armies);
  return state.copyWith(
    armies: [
      for (final a in state.armies)
        if (a.id == merged.id)
          merged
        else if (!ids.contains(a.id))
          ids.contains(a.bombard?.armyId)
              ? a.withBombard(
                  BombardTarget(
                    armyId: merged.id,
                    provinceId: a.bombard!.provinceId,
                  ),
                )
              : a,
    ],
  );
}
