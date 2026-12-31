import 'dart:math' as math;

import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'heights.dart';
import 'movement.dart';
import 'railways.dart';
import 'road_control.dart';

/// How fast an army travels by train, guns or not, in km per story day.
/// (placeholder: 3 times an infantry march)
const trainKmPerDay = 75.0;

/// How long an army takes to board a train along the track. (placeholder)
const boardingTime = Duration(hours: 6);

/// How long it takes in one of its owner's cities with a working railway
/// station. (placeholder)
const stationBoardingTime = Duration(hours: 2);

/// Pieces of road shorter than this are rounding leftovers: not told apart
/// from their neighbour (a train doesn't stop at them).
const _tinyKm = 1e-5;

/// One step of an army's way: on foot, boarding, or by train.
class MarchStep {
  final double days; // how long it takes
  final double kmPerDay; // 0 while boarding

  /// [Army.train] when it starts: null on foot, the days of boarding left,
  /// or 0 on the train.
  final double? train;

  /// The gauge of its train; null on foot.
  final RailGauge? gauge;

  const MarchStep({
    required this.days,
    required this.kmPerDay,
    this.train,
    this.gauge,
  });
}

/// A piece of road, all the same for the army going along it.
class _Piece {
  final double km;
  final double footPace; // the share of its speed it marches at there
  final RailGauge? rail; // the track it can ride there; null: none
  final double boardingDays; // to board where it starts

  const _Piece(this.km, this.footPace, this.boardingDays, {required this.rail});

  double daysOnFoot(double speed) => km / (speed * footPace);

  /// Infinite without track.
  double get daysByTrain => rail == null ? double.infinity : km / trainKmPerDay;
}

/// How [army] goes along the rest of its route, for each of its roads: the
/// fastest way with the roads and the track as they are in [state], walking
/// or by train (see railways.dart). Trains run on the working track its
/// owner holds. It can board anywhere along it ([boardingTime], less in a
/// city with a station), stays on through cities, and gets off in no time.
/// Where the track changes gauge, it has to board another train. A broken
/// army flees on foot. Empty if it isn't moving.
List<List<MarchStep>> marchSteps(Army army, GameState state, GameMap map) {
  if (!army.moving) return const [];
  final speed = armySpeed(army);
  final roadIds = [army.roadId!, ...army.path];
  final pieces = <List<_Piece>>[];
  var at = army.provinceId;
  for (final (i, id) in roadIds.indexed) {
    final road = map.road(id);
    if (!road.touches(at)) {
      throw StateError('Army ${army.id}: road $id does not start at $at');
    }
    pieces.add(
      _piecesOf(
        state,
        road,
        army,
        from: at,
        progress: i == 0 ? army.progress : 0,
        until: i == roadIds.length - 1 ? stopProgress(army, map) : 1,
      ),
    );
    at = road.otherEnd(at);
  }

  // From the end back: the days left from the start of each piece, on foot
  // and on a train of that piece's gauge.
  final all = [for (final road in pieces) ...road];
  final onFoot = List.filled(all.length + 1, 0.0);
  final byTrain = List.filled(all.length + 1, 0.0);
  // Riding along piece [i], then going on: on the same train if the next
  // piece is of the same gauge.
  double rideFrom(int i) {
    final sameTrain = i + 1 == all.length || all[i + 1].rail == all[i].rail;
    return all[i].daysByTrain + (sameTrain ? byTrain[i + 1] : onFoot[i + 1]);
  }

  for (var i = all.length - 1; i >= 0; i--) {
    final p = all[i];
    final walk = p.daysOnFoot(speed) + onFoot[i + 1];
    final ride = rideFrom(i);
    onFoot[i] = math.min(walk, p.boardingDays + ride);
    byTrain[i] = math.min(ride, onFoot[i]);
  }

  // Then forward, taking the faster way at each piece.
  var train = army.train;
  RailGauge? gauge = army.trainGauge;
  var i = 0;
  final steps = <List<MarchStep>>[];
  for (final road in pieces) {
    final onRoad = <MarchStep>[];
    for (final p in road) {
      final walk = p.daysOnFoot(speed) + onFoot[i + 1];
      final ride = rideFrom(i);
      final boarding = train != null && gauge == p.rail
          ? train
          : p.boardingDays;
      i++;
      // (On its train already, no boarding: never slower than walking.)
      if (p.rail != null && boarding + ride < walk) {
        gauge = p.rail;
        if (boarding > 0) {
          onRoad.add(
            MarchStep(
              days: boarding,
              kmPerDay: 0,
              train: boarding,
              gauge: gauge,
            ),
          );
        }
        onRoad.add(
          MarchStep(
            days: p.daysByTrain,
            kmPerDay: trainKmPerDay,
            train: 0,
            gauge: gauge,
          ),
        );
        train = 0;
      } else {
        onRoad.add(
          MarchStep(days: p.daysOnFoot(speed), kmPerDay: speed * p.footPace),
        );
        train = null;
      }
    }
    steps.add(onRoad);
  }
  return steps;
}

/// How long [steps] take together, in story days.
double daysOf(Iterable<MarchStep> steps) =>
    steps.fold(0.0, (days, s) => days + s.days);

/// The gauge of the train [army] arrives on at the end of its route; null:
/// it arrives on foot.
RailGauge? arrivalTrain(Army army, GameState state, GameMap map) =>
    marchSteps(army, state, map).expand((s) => s).lastOrNull?.gauge;

/// The fewest story days for [army] to go along [road] from [from]'s end,
/// at [progress] (0–1), to the other end: arriving there on foot (or
/// getting off), and still on a train, of [gauge] (infinity: it can't).
/// [train] and [trainGauge] are the [Army]'s when it starts.
({double onFoot, double byTrain, RailGauge? gauge}) daysAlong(
  GameState state,
  Road road,
  Army army, {
  required String from,
  double progress = 0,
  double? train,
  RailGauge? trainGauge,
}) {
  final speed = _speedOf(army);
  var onFoot = 0.0;
  var byTrain = train ?? double.infinity;
  var gauge = train == null ? null : trainGauge;
  for (final p in _piecesOf(
    state,
    road,
    army,
    from: from,
    progress: progress,
    until: 1,
  )) {
    // (Getting off takes no time, even while still boarding.)
    final off = math.min(onFoot, byTrain);
    final onIt = p.rail == gauge ? byTrain : double.infinity;
    byTrain = math.min(onIt, off + p.boardingDays) + p.daysByTrain;
    gauge = p.rail;
    onFoot = off + p.daysOnFoot(speed);
  }
  return (onFoot: math.min(onFoot, byTrain), byTrain: byTrain, gauge: gauge);
}

/// [army]'s speed on foot; infantry's if it has no troops at all.
double _speedOf(Army army) {
  final speed = armySpeed(army);
  return speed.isFinite ? speed : unitSpeedsKmPerDay['infantry']!;
}

/// [road] as [army] finds it from [from]'s end, between [progress] and
/// [until] (0–1), cut where its holder, its track or its slope changes.
List<_Piece> _piecesOf(
  GameState state,
  Road road,
  Army army, {
  required String from,
  required double progress,
  required double until,
}) {
  final start = kmFromA(road, from, progress);
  final end = kmFromA(road, from, until);
  final low = math.min(start, end);
  final high = math.max(start, end);
  if (high <= low) return const [];
  final railway = state.railways[road.id] ?? Railway();
  final track = isBroken(army) ? const <KmSpan>[] : railway.working;

  // Where something changes, in order, without the tiny pieces.
  final changes = [
    for (final s in stretchesOf(state, road)) s.toKm,
    for (final s in road.slopes) s.toKm,
    for (final t in [...track, ...railway.wide]) ...[t.fromKm, t.toKm],
  ]..sort();
  final cuts = [low];
  for (final km in changes) {
    if (km > cuts.last + _tinyKm && km < high - _tinyKm) cuts.add(km);
  }
  cuts.add(high);

  final inCity = progress <= 0;
  final pieces = <_Piece>[];
  for (var i = 0; i < cuts.length - 1; i++) {
    final middle = (cuts[i] + cuts[i + 1]) / 2;
    final own = roadOwnerAt(state, road, middle) == army.ownerId;
    final rail =
        own && track.any((t) => t.fromKm <= middle && middle <= t.toKm);
    final first = start <= end ? i == 0 : i == cuts.length - 2;
    pieces.add(
      _Piece(
        cuts[i + 1] - cuts[i],
        marchPace(road, own: own) *
            climbPace(slopeAt(road, middle, towardB: start <= end)),
        _boardingDays(state, army, first && inCity ? from : null),
        rail: rail ? gaugeAt(railway, middle) : null,
      ),
    );
  }
  return start <= end ? pieces : pieces.reversed.toList();
}

/// How long [army] takes to board in [cityId]'s city (null: along the
/// track), in story days.
double _boardingDays(GameState state, Army army, String? cityId) {
  final city = cityId == null ? null : state.provinces[cityId];
  final station =
      city != null &&
      city.ownerId == army.ownerId &&
      city.works(Building.railwayStation);
  return (station ? stationBoardingTime : boardingTime).inMicroseconds /
      Duration.microsecondsPerDay;
}
