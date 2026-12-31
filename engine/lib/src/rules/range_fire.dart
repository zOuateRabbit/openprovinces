import 'dart:math';

import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'buildings.dart';
import 'guns.dart';
import 'heights.dart';
import 'luck.dart';
import 'movement.dart';
import 'orders.dart';
import 'position.dart';
import 'trenches.dart';

/// How far guns reach, in km in a straight line: their damage falls evenly
/// from full at 0 km to none here. Like heavy guns of 1914–1918 (field
/// guns reached 6–11 km). This at a target as high as them: see
/// [gunRangeAt]. (placeholder; later, technology may raise it)
const gunRangeKm = 12.0;

/// What each 100 m above their target adds to the guns' range, and each
/// 100 m below it takes off, in km. (placeholder)
const rangePer100m = 1.0;

/// The most that heights add to the guns' range, or take off it, in km.
/// (placeholder)
const maxRangeChange = 3.0;

/// How far guns reach a target [above] metres under them (below 0: over
/// them), in km.
double gunRangeAt(double above) =>
    gunRangeKm +
    (above / 100 * rangePer100m).clamp(-maxRangeChange, maxRangeChange);

/// The share of its worth ([gunWorth] men) a gun kills per story day at
/// 0 km: all of it, a bit more than a battle's pace ([damagePerDay]).
/// (placeholder)
const rangeDamagePerDay = 1.0;

/// Range fire is planned hour by hour, like a battle.
const fireStep = Duration(hours: 1);

/// The share of full damage at [km]: 1 at 0 km, falling evenly to 0 at the
/// guns' [range] and beyond.
double rangeFactor(double km, {double range = gunRangeKm}) =>
    km >= range ? 0 : 1 - km / range;

/// Something guns can fire at: an enemy army ([armyId]), or the garrison of
/// an enemy (or neutral) city ([armyId] null, in [provinceId]'s city), with
/// its [men], its distance in [km], how far the guns reach at its height
/// ([range]: see [gunRangeAt]), and its [cover] (see [coverOf]).
typedef FireTarget = ({
  String? armyId,
  String provinceId,
  String ownerId,
  int men,
  double km,
  double range,
  double cover,
});

/// What range fire at troops in [provinceId]'s city is divided by: the
/// city's defence bonus in battle ([cityDefenceBonus]: the city, its
/// terrain, its fortress), for the garrison and for every army standing
/// there, whoever owns it. An army on a road has its trenches' cover
/// ([trenchCover]: none while marching).
double coverOf(GameState state, GameMap map, String provinceId) =>
    cityDefenceBonus(state, map, provinceId);

/// [state] with army [armyId]'s fire mode set to [mode]. Only its owner,
/// [playerId], may. A new mode stops its barrage at once (its losses are
/// taken off up to now already): the next advance fires again, from then,
/// if the new mode allows it. It also cancels a bombard order.
GameState setFireMode(
  GameState state,
  String playerId,
  String armyId,
  FireMode mode,
) {
  final army = state.armies.firstWhere(
    (a) => a.id == armyId,
    orElse: () => throw ArgumentError('No army $armyId'),
  );
  if (army.ownerId != playerId) {
    throw StateError('Army $armyId does not belong to $playerId');
  }
  if (army.fireMode == mode) return state;
  return state
      .copyWith(
        armies: [
          for (final a in state.armies)
            a.id == armyId ? a.copyWith(fireMode: mode).withBombard(null) : a,
        ],
        barrages: [
          for (final b in state.barrages)
            if (b.armyId != armyId) b,
        ],
      )
      .withEvents([
        if (barrageOf(state, armyId) case final b?)
          _shellingEnded(state, b, state.gameTime),
      ]);
}

/// Whether [army]'s guns may fire now: it has guns, isn't marching nor
/// fighting a battle (its guns fight there), and doesn't hold its fire.
bool canFire(GameState state, Army army) =>
    army.guns > 0 &&
    !army.moving &&
    army.fireMode != FireMode.hold &&
    battleOf(state, army) == null;

/// The men a day [guns] guns at [morale] kill at [km], on average (luck
/// aside): [gunWorth] each at 0 km, falling evenly to none at their [range];
/// divided by the target's [cover].
double rangeDamageAt(
  int guns,
  double morale,
  double km, {
  double cover = 1,
  double range = gunRangeKm,
}) =>
    guns *
    gunWorth *
    morale /
    100 *
    rangeFactor(km, range: range) *
    rangeDamagePerDay /
    cover;

/// Everything hostile within [army]'s range, nearest first (ties: the
/// larger, then by id): other players' armies, and the garrisons of other
/// players' and neutral cities. Whatever its fire mode allows.
List<FireTarget> targetsInRange(GameState state, GameMap map, Army army) =>
    targetsFrom(
      state,
      map,
      positionOf(army, map),
      army.ownerId,
      height: heightOf(army, map),
    );

/// What [ownerId]'s guns would have within range at [from], [height] metres
/// high (a spot an army could move to), as [targetsInRange] gives it.
List<FireTarget> targetsFrom(
  GameState state,
  GameMap map,
  Point from,
  String ownerId, {
  required double height,
}) {
  final targets = <FireTarget>[
    for (final MapEntry(key: id, value: p) in state.provinces.entries)
      if (garrisonSide(p) != ownerId && troopCount(p.garrison) > 0)
        (
          armyId: null,
          provinceId: id,
          ownerId: garrisonSide(p),
          men: troopCount(p.garrison),
          km: from.distanceTo(map.province(id).city),
          range: gunRangeAt(height - map.province(id).height),
          cover: coverOf(state, map, id),
        ),
    for (final a in state.armies)
      if (a.ownerId != ownerId)
        (
          armyId: a.id,
          provinceId: a.provinceId,
          ownerId: a.ownerId,
          men: troopCount(a.units),
          km: from.distanceTo(positionOf(a, map)),
          range: gunRangeAt(height - heightOf(a, map)),
          cover: a.roadId == null
              ? coverOf(state, map, a.provinceId)
              : trenchCover(a),
        ),
  ]..removeWhere((t) => t.km >= t.range);
  return targets..sort((a, b) {
    final byKm = a.km.compareTo(b.km);
    if (byKm != 0) return byKm;
    final byMen = b.men.compareTo(a.men);
    if (byMen != 0) return byMen;
    return (a.armyId ?? a.provinceId).compareTo(b.armyId ?? b.provinceId);
  });
}

/// The stretches of [road] that guns at [from], [height] metres high, reach:
/// where an enemy army on it would be within their range.
List<KmSpan> reachOn(Road road, Point from, double height) {
  bool reached(double km) {
    final at = pointOnRoad(road, road.provinceA, km);
    return from.distanceTo(at) < gunRangeAt(height - heightAt(road, km));
  }

  // Looked at every so often; where it changes, halved down to the spot.
  final parts = max(1, (road.length / 0.25).ceil());
  final spans = <KmSpan>[];
  double? start = reached(0) ? 0 : null;
  for (var i = 1; i <= parts; i++) {
    var before = road.length * (i - 1) / parts;
    var after = road.length * i / parts;
    final now = reached(after);
    if (now == (start != null)) continue;
    for (var n = 0; n < 12; n++) {
      final middle = (before + after) / 2;
      reached(middle) == now ? after = middle : before = middle;
    }
    if (start == null) {
      start = after;
    } else {
      spans.add(KmSpan(start, before));
      start = null;
    }
  }
  if (start != null) spans.add(KmSpan(start, road.length));
  return spans;
}

/// The barrage army [armyId] is firing, or null.
Barrage? barrageOf(GameState state, String armyId) {
  for (final b in state.barrages) {
    if (b.armyId == armyId) return b;
  }
  return null;
}

/// The barrages firing at army [armyId].
List<Barrage> barragesAt(GameState state, String armyId) => [
  for (final b in state.barrages)
    if (b.targetArmyId == armyId) b,
];

/// [state] with every army's guns fired up to the current story time: the
/// men planned for each hour taken off gradually, a new hour planned when
/// one ends (or at once when the target is gone, out of range or no longer
/// allowed, or the army can no longer fire), at the nearest target its
/// fire mode allows.
///
/// Armies firing at will go first, so return fire answers in the same
/// slice. A bombard order whose target is gone (the army destroyed, the
/// city's garrison empty or no longer hostile) is dropped.
GameState fireGuns(GameState state, GameMap map) {
  bool here(Barrage b) => state.armies.any((a) => a.id == b.armyId);
  var next = state
      .copyWith(
        armies: [
          for (final a in state.armies)
            a.bombard != null && !_bombardTargetLeft(state, a)
                ? a.withBombard(null)
                : a,
        ],
        barrages: [
          for (final b in state.barrages)
            if (here(b)) b,
        ],
      )
      .withEvents([
        // Armies gone since (in a battle, disbanded): their shelling ends.
        for (final b in state.barrages)
          if (!here(b)) _shellingEnded(state, b, state.gameTime),
      ]);
  final order = [
    for (final mode in FireMode.values)
      for (final a in state.armies)
        if (a.fireMode == mode) a.id,
  ];
  for (final id in order) {
    next = _fireArmy(next, map, id);
  }
  return next;
}

/// Whether what [army] was ordered to bombard is still there to shell: the
/// enemy army, or a hostile garrison with men.
bool _bombardTargetLeft(GameState state, Army army) {
  final target = army.bombard!;
  final armyId = target.armyId;
  if (armyId != null) {
    return state.armies.any((a) => a.id == armyId && a.ownerId != army.ownerId);
  }
  final province = state.provinces[target.provinceId]!;
  return garrisonSide(province) != army.ownerId &&
      troopCount(province.garrison) > 0;
}

/// Where [target] is now: the army's position, or its garrison's city.
/// Null if the army is gone.
Point? bombardSpot(GameState state, GameMap map, BombardTarget target) {
  final armyId = target.armyId;
  if (armyId == null) return map.province(target.provinceId).city;
  final army = state.armies.where((a) => a.id == armyId).firstOrNull;
  return army == null ? null : positionOf(army, map);
}

/// How high [target] is now, in metres (0 if the army is gone).
double _bombardHeight(GameState state, GameMap map, BombardTarget target) {
  final armyId = target.armyId;
  if (armyId == null) return map.province(target.provinceId).height;
  final army = state.armies.where((a) => a.id == armyId).firstOrNull;
  return army == null ? 0 : heightOf(army, map);
}

/// How far inside their range guns are placed to bombard, in km: at its
/// very end, they do nothing.
const bombardMarginKm = 0.5;

/// The farthest anything can be bombarded from, in km: from far above it.
const mostBombardKm = gunRangeKm + maxRangeChange - bombardMarginKm;

/// Whether guns [height] metres high can usefully bombard a target
/// [targetHeight] high from [km] away.
bool _canBombardFrom(double height, double targetHeight, double km) =>
    km <= gunRangeAt(height - targetHeight) - bombardMarginKm + 1e-6;

/// The farthest [target] can be bombarded from, in km, by half km: from the
/// highest spots on the roads around it. 0 if it is gone, or nowhere.
double farthestBombard(GameState state, GameMap map, BombardTarget target) {
  final at = bombardSpot(state, map, target);
  if (at == null) return 0;
  final height = _bombardHeight(state, map, target);
  for (var km = mostBombardKm; km > 0; km -= 0.5) {
    if (map.roads.any((r) => _spotsAt(r, at, height, km).isNotEmpty)) {
      return km;
    }
  }
  return 0;
}

/// From where an army would bombard a target it is ordered to from [km]
/// away: see [bombardFrom].
typedef BombardSpotOf = ({double km, double range})? Function(
  Army army,
  double km,
);

/// From where [army] would bombard [target] if ordered to from [km] away
/// (see [orderBombard]): how far it would stand from where [target] is now,
/// and its guns' range there. Null if [target] is gone.
({double km, double range})? bombardFrom(
  GameState state,
  GameMap map,
  Army army,
  BombardTarget target,
  double km,
) {
  final at = bombardSpot(state, map, target);
  if (at == null) return null;
  final sent = orderBombard(state, map, army.ownerId, army.id, target, km);
  final end = plannedEndOf(
    sent.armies.firstWhere((a) => a.id == army.id),
    sent,
    map,
  );
  return (
    km: positionOf(end, map).distanceTo(at),
    range: gunRangeAt(heightOf(end, map) - _bombardHeight(state, map, target)),
  );
}

/// [state] with army [armyId] of [playerId], which has guns, ordered to
/// bombard [target] from [km] away: sent to the spot on a road that far
/// from it (in a straight line) that it reaches soonest, unless it is
/// already that close (then it stays). Its guns must reach from there: if
/// no spot that far is high enough, it goes closer, half a km at a time.
/// While [target] is within range,
/// its guns fire only at it, whatever its fire mode allows; one holding
/// its fire goes back to returning it. A new move order or fire mode
/// cancels it. No chase: an army target that moves away is fired at only
/// while in range.
GameState orderBombard(
  GameState state,
  GameMap map,
  String playerId,
  String armyId,
  BombardTarget target,
  double km,
) {
  final army = state.armies.firstWhere(
    (a) => a.id == armyId,
    orElse: () => throw ArgumentError('No army $armyId'),
  );
  if (army.ownerId != playerId) {
    throw StateError('Army $armyId does not belong to $playerId');
  }
  if (army.guns == 0) throw StateError('Army $armyId has no guns');
  final at = bombardSpot(state, map, target);
  if (at == null) throw ArgumentError('No target $target');

  var next = state;
  final now = positionOf(army, map).distanceTo(at);
  final height = _bombardHeight(state, map, target);
  final stays =
      now <= km + 1e-6 && _canBombardFrom(heightOf(army, map), height, now);
  if (!stays) {
    for (var from = min(km, now); from >= 0; from -= 0.5) {
      next = _toSoonestSpot(state, map, playerId, armyId, at, height, from);
      if (!identical(next, state)) break;
    }
  }
  return next.copyWith(
    armies: [
      for (final a in next.armies)
        if (a.id != armyId)
          a
        else
          a
              .copyWith(
                fireMode: a.fireMode == FireMode.hold
                    ? FireMode.returnFire
                    : null,
              )
              .withBombard(target),
    ],
  );
}

/// [state] with army [armyId] sent to the spot [km] from [at] (in a
/// straight line), on any road, that it reaches soonest and whose guns
/// reach a target there, [height] metres high; [state] unchanged if it can
/// reach none.
GameState _toSoonestSpot(
  GameState state,
  GameMap map,
  String playerId,
  String armyId,
  Point at,
  double height,
  double km,
) {
  GameState? best;
  var bestDays = double.infinity;
  for (final road in map.roads) {
    for (final spot in _spotsAt(road, at, height, km)) {
      final sent = orderMoveTo(state, map, playerId, armyId, road.id, spot);
      if (identical(sent, state)) continue; // no route
      final days = daysToArrive(
        sent.armies.firstWhere((a) => a.id == armyId),
        state,
        map,
      );
      if (days < bestDays) {
        best = sent;
        bestDays = days;
      }
    }
  }
  return best ?? state;
}

/// Where along [road] (in km from its provinceA end) it is exactly [km]
/// from [at] in a straight line: where each of its segments crosses the
/// circle of that radius around [at]. Only those high enough for guns there
/// to reach a target at [at], [height] metres high.
List<double> _spotsAt(Road road, Point at, double height, double km) {
  final spots = <double>[];
  var walked = 0.0;
  for (var i = 0; i + 1 < road.points.length; i++) {
    final a = road.points[i];
    final b = road.points[i + 1];
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    final length = sqrt(dx * dx + dy * dy);
    // |a + t(b − a) − at|² = km², for t from 0 to 1.
    final fx = a.x - at.x;
    final fy = a.y - at.y;
    final qa = dx * dx + dy * dy;
    final qb = 2 * (fx * dx + fy * dy);
    final qc = fx * fx + fy * fy - km * km;
    final disc = qb * qb - 4 * qa * qc;
    if (qa > 0 && disc >= 0) {
      for (final t in {
        (-qb - sqrt(disc)) / (2 * qa),
        (-qb + sqrt(disc)) / (2 * qa),
      }) {
        if (t >= 0 && t <= 1) spots.add(walked + t * length);
      }
    }
    walked += length;
  }
  return [
    for (final spot in spots)
      if (_canBombardFrom(heightAt(road, spot), height, km)) spot,
  ];
}

/// [state] with army [armyId]'s guns fired up to the current story time.
GameState _fireArmy(GameState state, GameMap map, String armyId) {
  final now = state.gameTime;
  var next = state;
  while (true) {
    final army = next.armies.where((a) => a.id == armyId).firstOrNull;
    final before = barrageOf(next, armyId);
    if (army == null) return _withBarrage(next, armyId, null, now);
    if (before == null && !canFire(next, army)) return next;

    var t = now;
    if (before != null) {
      final until = before.stepEndsAt.isBefore(now) ? before.stepEndsAt : now;
      next = _lossesUntil(next, before, until);
      final fired = barrageOf(next, armyId)!;
      final valid = _stillValid(next, map, army, fired);
      if (valid && fired.stepEndsAt.isAfter(now)) return next; // hour running
      // The hour is over: the next one from its end. No longer valid: a new
      // target from now.
      if (valid) t = fired.stepEndsAt;
    }
    final Barrage? planned;
    (next, planned) = _plan(next, map, army, barrageOf(next, armyId), t);
    next = _withBarrage(next, armyId, planned, t);
    if (planned == null || t == now) return next;
  }
}

/// Whether [army] may go on firing [barrage]: it can still fire, its
/// target is still there, hostile, within range and allowed by its mode,
/// and it isn't kept from the target it was ordered to bombard, now in
/// range.
bool _stillValid(GameState state, GameMap map, Army army, Barrage barrage) {
  if (!canFire(state, army)) return false;
  final inRange = targetsInRange(state, map, army);
  final target = inRange
      .where(
        (t) =>
            t.armyId == barrage.targetArmyId &&
            (t.armyId != null || t.provinceId == barrage.provinceId),
      )
      .firstOrNull;
  if (target == null || !_allowed(state, army, target)) return false;
  return _isBombarded(army, target) ||
      !inRange.any((t) => _isBombarded(army, t));
}

/// Whether [target] is what [army] was ordered to bombard.
bool _isBombarded(Army army, FireTarget target) =>
    army.bombard ==
    BombardTarget(armyId: target.armyId, provinceId: target.provinceId);

/// Whether [army] may fire at [target]: what it was ordered to bombard, or
/// what its fire mode allows.
bool _allowed(GameState state, Army army, FireTarget target) =>
    _isBombarded(army, target) ||
    switch (army.fireMode) {
      FireMode.atWill => true,
      FireMode.returnFire =>
        target.armyId != null &&
            barrageOf(state, target.armyId!)?.targetArmyId == army.id,
      FireMode.hold => false,
    };

/// [army]'s next hour of fire from story time [t]: at what it was ordered
/// to bombard if that is within range, else at the nearest target its mode
/// allows (null: none, or it can't fire). Fired at the same target as
/// [previous], it carries on that barrage. Its owner pays the hour's
/// shells (in the state returned); short of them, it kills that share.
(GameState, Barrage?) _plan(
  GameState state,
  GameMap map,
  Army army,
  Barrage? previous,
  DateTime t,
) {
  if (!canFire(state, army)) return (state, null);
  final inRange = targetsInRange(state, map, army);
  final target =
      inRange.where((x) => _isBombarded(army, x)).firstOrNull ??
      inRange.where((x) => _allowed(state, army, x)).firstOrNull;
  if (target == null) return (state, null);
  final (paid, shells) = payShells(state, army.ownerId, army.guns, fireStep);
  final perStep =
      rangeDamagePerDay * fireStep.inMicroseconds / Duration.microsecondsPerDay;
  final roll = luck(
    state.randomSeed,
    'fire|${army.id}|${t.microsecondsSinceEpoch}',
  );
  final exact =
      army.guns *
      gunWorth *
      army.morale /
      100 *
      rangeFactor(target.km, range: target.range) *
      perStep *
      roll *
      shells /
      target.cover;
  // Fired at the same target as before: its barrage goes on, with the
  // fraction of a man left over from its last hour.
  final same =
      previous != null &&
      previous.targetArmyId == target.armyId &&
      (target.armyId != null || previous.provinceId == target.provinceId);
  final total = exact + (same ? previous.carry : 0);
  final loss = total.floor();
  return (
    paid,
    Barrage(
      armyId: army.id,
      ownerId: army.ownerId,
      armyName: army.name,
      targetArmyId: target.armyId,
      targetArmyName: same
          ? previous.targetArmyName
          : state.armies.where((a) => a.id == target.armyId).firstOrNull?.name,
      provinceId: target.provinceId,
      targetOwnerId: target.ownerId,
      startedAt: same ? previous.startedAt : t,
      stepStartedAt: t,
      km: target.km,
      range: target.range,
      cover: target.cover,
      loss: loss,
      lost: same ? previous.lost : 0,
      carry: total - loss,
      shells: shells,
    ),
  );
}

/// [state] with [barrage]'s planned men taken off its target up to story
/// time [t], as with a battle: round(planned × the share of the hour gone
/// by). An army loses morale as in a battle, and its guns in step with its
/// men; one left with no men is destroyed.
GameState _lossesUntil(GameState state, Barrage barrage, DateTime t) {
  final gone =
      (t.difference(barrage.stepStartedAt).inMicroseconds /
              fireStep.inMicroseconds)
          .clamp(0.0, 1.0);
  final applied = (barrage.loss * gone).round();
  final due = applied - barrage.applied;
  if (due <= 0) return state;

  var next = state;
  var men = 0;
  final targetId = barrage.targetArmyId;
  if (targetId == null) {
    final province = state.provinces[barrage.provinceId]!;
    final had = troopCount(province.garrison);
    men = min(due, had);
    if (men > 0) {
      final guns = gunsAfterLosses(province.guns, province.gunWear, had, men);
      next = next.copyWith(
        provinces: {
          ...next.provinces,
          barrage.provinceId: province.copyWith(
            garrison: {
              ...province.garrison,
              'infantry': (province.garrison['infantry'] ?? 0) - men,
            },
            guns: guns.guns,
            gunWear: guns.wear,
          ),
        },
      );
    }
  } else {
    final target = state.armies.where((a) => a.id == targetId).firstOrNull;
    if (target != null) {
      final had = troopCount(target.units);
      men = min(due, had);
      final left = had - men;
      final guns = gunsAfterLosses(target.guns, target.gunWear, had, men);
      next = next.copyWith(
        armies: [
          for (final a in next.armies)
            if (a.id != targetId)
              a
            else if (left > 0)
              a.copyWith(
                units: {
                  ...a.units,
                  'infantry': (a.units['infantry'] ?? 0) - men,
                },
                guns: guns.guns,
                gunWear: guns.wear,
                morale: max(0.0, a.morale - moraleLossFactor * 100 * men / had),
              ),
        ],
      );
      if (left == 0) {
        // Destroyed: its own guns stop too.
        next = next
            .copyWith(
              barrages: [
                for (final b in next.barrages)
                  if (b.armyId != targetId) b,
              ],
            )
            .withEvents([
              ArmyDestroyed(
                t,
                target.provinceId,
                target.ownerId,
                target.name,
                roadId: target.roadId,
              ),
              if (barrageOf(next, targetId) case final own?)
                _shellingEnded(next, own, t),
            ]);
      }
    }
  }
  return _withBarrage(
    next,
    barrage.armyId,
    barrage.withLosses(applied: applied, lost: barrage.lost + men),
    t,
  );
}

/// [state] with army [armyId]'s barrage replaced by [barrage] (null: it
/// stops firing) at story time [t]: another shelling ends there, and a
/// new one starts (see [Barrage.sameShelling]).
GameState _withBarrage(
  GameState state,
  String armyId,
  Barrage? barrage,
  DateTime t,
) {
  final before = barrageOf(state, armyId);
  final same =
      before != null && barrage != null && before.sameShelling(barrage);
  return state
      .copyWith(
        barrages: [
          for (final b in state.barrages)
            if (b.armyId != armyId) b,
          ?barrage,
        ],
      )
      .withEvents([
        if (before != null && !same) _shellingEnded(state, before, t),
        if (barrage != null && !same) _shellingStarted(state, barrage),
      ]);
}

/// The event of [b]'s shelling starting, at its [Barrage.startedAt].
ShellingStarted _shellingStarted(GameState state, Barrage b) => ShellingStarted(
  b.startedAt,
  b.provinceId,
  b.ownerId,
  b.armyName,
  b.targetOwnerId,
  b.targetArmyName,
  roadId: _targetRoad(state, b),
);

/// The event of [b]'s shelling ending at story time [t], with the men it
/// killed.
ShellingEnded _shellingEnded(GameState state, Barrage b, DateTime t) =>
    ShellingEnded(
      t,
      b.provinceId,
      b.ownerId,
      b.armyName,
      b.targetOwnerId,
      b.targetArmyName,
      b.lost,
      b.startedAt,
      roadId: _targetRoad(state, b),
    );

/// The road [b]'s target army is on (null: in a city, gone, or a
/// garrison).
String? _targetRoad(GameState state, Barrage b) =>
    state.armies.where((a) => a.id == b.targetArmyId).firstOrNull?.roadId;
