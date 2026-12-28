import 'dart:math';

import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'guns.dart';
import 'luck.dart';
import 'position.dart';

/// How far guns reach, in km in a straight line: their damage falls evenly
/// from full at 0 km to none here. Like heavy guns of 1914–1918 (field
/// guns reached 6–11 km). (placeholder; later, technology may raise it)
const gunRangeKm = 12.0;

/// The share of its worth ([gunWorth] men) a gun kills per story day at
/// 0 km: all of it, a bit more than a battle's pace ([damagePerDay]).
/// (placeholder)
const rangeDamagePerDay = 1.0;

/// Range fire is planned hour by hour, like a battle.
const fireStep = Duration(hours: 1);

/// The share of full damage at [km]: 1 at 0 km, falling evenly to 0 at
/// [gunRangeKm] and beyond.
double rangeFactor(double km) => km >= gunRangeKm ? 0 : 1 - km / gunRangeKm;

/// Something guns can fire at: an enemy army ([armyId]), or the garrison of
/// an enemy (or neutral) city ([armyId] null, in [provinceId]'s city), with
/// its [men] and its distance in [km].
typedef FireTarget = ({
  String? armyId,
  String provinceId,
  String ownerId,
  int men,
  double km,
});

/// [state] with army [armyId]'s fire mode set to [mode]. Only its owner,
/// [playerId], may.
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
  return state.copyWith(
    armies: [
      for (final a in state.armies)
        a.id == armyId ? a.copyWith(fireMode: mode) : a,
    ],
  );
}

/// Whether [army]'s guns may fire now: it has guns, isn't marching nor
/// fighting a battle (its guns fight there), and doesn't hold its fire.
bool canFire(GameState state, Army army) =>
    army.guns > 0 &&
    !army.moving &&
    army.fireMode != FireMode.hold &&
    battleOf(state, army) == null;

/// Everything hostile within [army]'s range, nearest first (ties: the
/// larger, then by id): other players' armies, and the garrisons of other
/// players' and neutral cities. Whatever its fire mode allows.
List<FireTarget> targetsInRange(GameState state, GameMap map, Army army) {
  final from = positionOf(army, map);
  final targets = <FireTarget>[
    for (final MapEntry(key: id, value: p) in state.provinces.entries)
      if (garrisonSide(p) != army.ownerId && troopCount(p.garrison) > 0)
        (
          armyId: null,
          provinceId: id,
          ownerId: garrisonSide(p),
          men: troopCount(p.garrison),
          km: from.distanceTo(map.province(id).city),
        ),
    for (final a in state.armies)
      if (a.ownerId != army.ownerId)
        (
          armyId: a.id,
          provinceId: a.provinceId,
          ownerId: a.ownerId,
          men: troopCount(a.units),
          km: from.distanceTo(positionOf(a, map)),
        ),
  ]..removeWhere((t) => t.km >= gunRangeKm);
  return targets..sort((a, b) {
    final byKm = a.km.compareTo(b.km);
    if (byKm != 0) return byKm;
    final byMen = b.men.compareTo(a.men);
    if (byMen != 0) return byMen;
    return (a.armyId ?? a.provinceId).compareTo(b.armyId ?? b.provinceId);
  });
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
/// slice.
GameState fireGuns(GameState state, GameMap map) {
  var next = state.copyWith(
    barrages: [
      for (final b in state.barrages)
        if (state.armies.any((a) => a.id == b.armyId)) b,
    ],
  );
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

/// [state] with army [armyId]'s guns fired up to the current story time.
GameState _fireArmy(GameState state, GameMap map, String armyId) {
  final now = state.gameTime;
  var next = state;
  while (true) {
    final army = next.armies.where((a) => a.id == armyId).firstOrNull;
    final before = barrageOf(next, armyId);
    if (army == null) return _withBarrage(next, armyId, null);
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
    final planned = _plan(next, map, army, barrageOf(next, armyId), t);
    next = _withBarrage(next, armyId, planned);
    if (planned == null || t == now) return next;
  }
}

/// Whether [army] may go on firing [barrage]: it can still fire, and its
/// target is still there, hostile, within range and allowed by its mode.
bool _stillValid(GameState state, GameMap map, Army army, Barrage barrage) {
  if (!canFire(state, army)) return false;
  final target = targetsInRange(state, map, army)
      .where(
        (t) =>
            t.armyId == barrage.targetArmyId &&
            (t.armyId != null || t.provinceId == barrage.provinceId),
      )
      .firstOrNull;
  return target != null && _allowed(state, army, target);
}

/// Whether [army]'s fire mode lets it fire at [target].
bool _allowed(GameState state, Army army, FireTarget target) =>
    switch (army.fireMode) {
      FireMode.atWill => true,
      FireMode.returnFire =>
        target.armyId != null &&
            barrageOf(state, target.armyId!)?.targetArmyId == army.id,
      FireMode.hold => false,
    };

/// [army]'s next hour of fire from story time [t], at the nearest target
/// its mode allows (null: none, or it can't fire). Fired at the same target
/// as [previous], it carries on that barrage.
Barrage? _plan(
  GameState state,
  GameMap map,
  Army army,
  Barrage? previous,
  DateTime t,
) {
  if (!canFire(state, army)) return null;
  final target = targetsInRange(
    state,
    map,
    army,
  ).where((x) => _allowed(state, army, x)).firstOrNull;
  if (target == null) return null;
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
      rangeFactor(target.km) *
      perStep *
      roll;
  // Fired at the same target as before: its barrage goes on, with the
  // fraction of a man left over from its last hour.
  final same =
      previous != null &&
      previous.targetArmyId == target.armyId &&
      (target.armyId != null || previous.provinceId == target.provinceId);
  final total = exact + (same ? previous.carry : 0);
  final loss = total.floor();
  return Barrage(
    armyId: army.id,
    ownerId: army.ownerId,
    targetArmyId: target.armyId,
    provinceId: target.provinceId,
    targetOwnerId: target.ownerId,
    startedAt: same ? previous.startedAt : t,
    stepStartedAt: t,
    km: target.km,
    loss: loss,
    lost: same ? previous.lost : 0,
    carry: total - loss,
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
            ]);
      }
    }
  }
  return _withBarrage(
    next,
    barrage.armyId,
    barrage.withLosses(applied: applied, lost: barrage.lost + men),
  );
}

/// [state] with army [armyId]'s barrage replaced by [barrage] (null: it
/// stops firing).
GameState _withBarrage(GameState state, String armyId, Barrage? barrage) =>
    state.copyWith(
      barrages: [
        for (final b in state.barrages)
          if (b.armyId != armyId) b,
        ?barrage,
      ],
    );
