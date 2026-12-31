import 'dart:math' as math;

import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';
import 'road_control.dart';

/// How much track a railway station lays along each of its city's roads, in
/// km per story day. (placeholder)
const railwayKmPerDay = 5.0;

/// What laying one km of track costs, from the national stock: a 15 km
/// road, about 10k money and 15k materials. (placeholders)
const railwayCostPerKm = {Resource.money: 700.0, Resource.materials: 1000.0};

/// Repairing a damaged km costs this share of laying it, and of its time.
/// (placeholder)
const railwayRepairShare = 0.5;

/// The money and materials (each) that railway work leaves in the national
/// stock, for upkeep and shells: below, it waits. (placeholder)
const railwayReserve = 5000.0;

/// How often an event says that a road's railway is cut, at most.
const _cutEventEvery = Duration(days: 1);

/// Spans shorter than this are rounding leftovers: dropped.
const _tinyKm = 1e-6;

/// Whether trains can run all along [road].
bool railwayWhole(GameState state, Road road) {
  final railway = state.railways[road.id];
  return railway != null &&
      _without([KmSpan(0, road.length)], railway.working).isEmpty;
}

/// [state] with [provinceId]'s railway station paused (or put back to work)
/// by its owner [playerId]. Throws a StateError if the province isn't
/// theirs or has no station.
GameState setRailwaysPaused(
  GameState state,
  String playerId,
  String provinceId,
  bool paused,
) {
  final province = state.provinces[provinceId]!;
  if (province.ownerId != playerId) throw StateError('Not your province');
  if (!province.buildings.contains(Building.railwayStation)) {
    throw StateError('No railway station');
  }
  return state.copyWith(
    provinces: {
      ...state.provinces,
      provinceId: province.copyWith(railwaysPaused: paused),
    },
  );
}

/// What a railway station is doing: [paused] by its owner; [stopped]
/// (damaged, its upkeep unpaid, or an enemy army in its city); [waiting]
/// for money or materials; [working]; or [done], nothing left to do.
enum StationWork { paused, stopped, waiting, working, done }

/// What [provinceId]'s railway station is doing, and along how many of its
/// roads there is track to repair, and to lay; null if it has no station.
({StationWork work, int repairing, int laying})? stationWork(
  GameState state,
  GameMap map,
  String provinceId,
) {
  final province = state.provinces[provinceId]!;
  final owner = province.ownerId;
  if (owner == null) return null;
  if (!province.buildings.contains(Building.railwayStation)) return null;
  var repairing = 0;
  var laying = 0;
  for (final road in map.roadsOf(provinceId)) {
    final left = _workLeft(state, road, provinceId, owner);
    if (left.toRepair.isNotEmpty) {
      repairing++;
    } else if (left.toLay.isNotEmpty) {
      laying++;
    }
  }
  final short = railwayCostPerKm.keys.any(
    (r) => state.stockOf(owner, r) < railwayReserve + 1,
  );
  final StationWork work;
  if (province.railwaysPaused) {
    work = StationWork.paused;
  } else if (!_canWork(state, provinceId)) {
    work = StationWork.stopped;
  } else if (repairing + laying == 0) {
    work = StationWork.done;
  } else {
    work = short ? StationWork.waiting : StationWork.working;
  }
  return (work: work, repairing: repairing, laying: laying);
}

/// What work along one road costs per story day, laying or repairing
/// (twice the km, at half the price).
Map<Resource, double> get railwayCostPerRoadDay => {
  for (final MapEntry(key: r, value: price) in railwayCostPerKm.entries)
    r: price * railwayKmPerDay,
};

/// What [playerId]'s railway stations at work cost per story day.
Map<Resource, double> railwaysCostPerDay(
  GameState state,
  GameMap map,
  String playerId,
) {
  var roads = 0;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    if (p.ownerId != playerId) continue;
    final station = stationWork(state, map, id);
    if (station == null || station.work != StationWork.working) continue;
    roads += station.repairing + station.laying;
  }
  return {
    for (final MapEntry(key: r, value: cost) in railwayCostPerRoadDay.entries)
      r: cost * roads,
  };
}

/// Whether [provinceId]'s station is in a state to work.
bool _canWork(GameState state, String provinceId) {
  final province = state.provinces[provinceId]!;
  return province.works(Building.railwayStation) &&
      !hasEnemiesIn(state, provinceId, province.ownerId!);
}

/// [state] after [elapsed] story time of work by the railway stations. Each
/// one works along all its city's roads at once, away from the city, as far
/// as its owner holds the road without a break (so up to the next city, or
/// to the enemy): it repairs what is damaged, nearest first, then lays
/// track where there is none. Paid km by km; short of money or materials
/// (see [railwayReserve]), it waits. None works with an enemy army in its
/// city.
GameState workOnRailways(GameState state, GameMap map, Duration elapsed) {
  final days = elapsed.inMicroseconds / Duration.microsecondsPerDay;
  if (days == 0) return state;
  var next = state;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    final owner = p.ownerId;
    if (owner == null || p.railwaysPaused) continue;
    if (!_canWork(state, id)) continue;
    for (final road in map.roadsOf(id)) {
      next = _workOnRoad(next, road, id, owner, days);
    }
  }
  return next;
}

/// What [owner]'s station in [cityId] can reach along [road] (null:
/// nothing), and what is left to do there.
({KmSpan? reach, List<KmSpan> toRepair, List<KmSpan> toLay}) _workLeft(
  GameState state,
  Road road,
  String cityId,
  String owner,
) {
  final fromA = road.provinceA == cityId;
  final reach = _heldFrom(stretchesOf(state, road), owner, fromA: fromA);
  if (reach == null) return (reach: null, toRepair: const [], toLay: const []);
  final railway = state.railways[road.id] ?? Railway();
  return (
    reach: reach,
    toRepair: _shared(railway.damaged, [reach]),
    toLay: _without([reach], [...railway.working, ...railway.damaged]),
  );
}

/// [state] after [days] of work along [road] by [owner]'s station in
/// [cityId].
GameState _workOnRoad(
  GameState state,
  Road road,
  String cityId,
  String owner,
  double days,
) {
  final fromA = road.provinceA == cityId;
  final (:reach, :toRepair, :toLay) = _workLeft(state, road, cityId, owner);
  if (reach == null) return state;
  final before = state.railways[road.id] ?? Railway();

  // How many km can be paid, at this [share] of the price.
  double payable(Map<Resource, double> stock, double share) => [
    for (final MapEntry(key: r, value: price) in railwayCostPerKm.entries)
      math.max(0.0, (stock[r] ?? 0) - railwayReserve) / (price * share),
  ].reduce(math.min);
  Map<Resource, double> paid(Map<Resource, double> stock, double km) => {
    ...stock,
    for (final MapEntry(key: r, value: price) in railwayCostPerKm.entries)
      r: (stock[r] ?? 0) - price * km,
  };

  // Repairs first.
  var stock = {...?state.stocks[owner]};
  const repairPerDay = railwayKmPerDay / railwayRepairShare;
  final repaired = _nearest(
    toRepair,
    math.min(days * repairPerDay, payable(stock, railwayRepairShare)),
    fromStart: fromA,
  );
  stock = paid(stock, _km(repaired) * railwayRepairShare);

  // Then new track, in the time left once all is repaired.
  var laid = const <KmSpan>[];
  if (_km(toRepair) - _km(repaired) <= _tinyKm) {
    final daysLeft = days - _km(repaired) / repairPerDay;
    laid = _nearest(
      toLay,
      math.min(daysLeft * railwayKmPerDay, payable(stock, 1)),
      fromStart: fromA,
    );
    stock = paid(stock, _km(laid));
  }
  if (repaired.isEmpty && laid.isEmpty) return state;

  final next = state.copyWith(
    stocks: {...state.stocks, owner: stock},
    railways: {
      ...state.railways,
      road.id: Railway(
        working: _joined([...before.working, ...repaired, ...laid]),
        damaged: _without(before.damaged, repaired),
      ),
    },
  );
  final ownsRoad = reach.length >= road.length - _tinyKm;
  if (!ownsRoad || !railwayWhole(next, road)) return next;
  return next.withEvents([
    RailwayFinished(
      next.gameTime,
      cityId,
      owner,
      roadId: road.id,
      repaired: laid.isEmpty,
    ),
  ]);
}

/// [state] with the railways cut where a road changed hands since [before]:
/// the track there is damaged until a station repairs it (even if the first
/// owner takes it back). An event tells the loser.
GameState cutRailways(GameState before, GameState state, GameMap map) {
  if (state.railways.isEmpty || identical(before.roads, state.roads)) {
    return state;
  }
  final railways = {...state.railways};
  final events = <GameEvent>[];
  for (final MapEntry(key: id, value: railway) in state.railways.entries) {
    final road = map.road(id);
    final changed = _changedHands(
      stretchesOf(before, road),
      stretchesOf(state, road),
    );
    final lost = [
      for (final c in changed)
        for (final span in _shared(railway.working, [c.span]))
          (span: span, fromId: c.fromId),
    ];
    if (lost.isEmpty) continue;
    final spans = [for (final l in lost) l.span];
    railways[id] = Railway(
      working: _without(railway.working, spans),
      damaged: _joined([...railway.damaged, ...spans]),
    );
    final first = lost.where((l) => l.fromId != null).firstOrNull;
    if (first == null || _cutLately(state, id)) continue;
    events.add(
      RailwayCut(
        state.gameTime,
        _cityNear(road, first.span),
        first.fromId!,
        roadId: id,
      ),
    );
  }
  return state.copyWith(railways: railways).withEvents(events);
}

/// Whether an event said less than [_cutEventEvery] ago that [roadId]'s
/// railway was cut: a road changes hands little by little.
bool _cutLately(GameState state, String roadId) => state.events.any(
  (e) =>
      e is RailwayCut &&
      e.roadId == roadId &&
      state.gameTime.difference(e.time) < _cutEventEvery,
);

/// The parts of a road whose holder isn't the same in [before] and [after],
/// with who held them.
List<({KmSpan span, String? fromId})> _changedHands(
  List<RoadStretch> before,
  List<RoadStretch> after,
) {
  final changed = <({KmSpan span, String? fromId})>[];
  var startB = 0.0;
  for (final b in before) {
    var startA = 0.0;
    for (final a in after) {
      final from = math.max(startA, startB);
      final to = math.min(a.toKm, b.toKm);
      if (to > from && a.ownerId != b.ownerId) {
        changed.add((span: KmSpan(from, to), fromId: b.ownerId));
      }
      startA = a.toKm;
    }
    startB = b.toKm;
  }
  return changed;
}

/// What [owner] holds of a road without a break from its provinceA end (or,
/// not [fromA], from the other); null if nothing.
KmSpan? _heldFrom(
  List<RoadStretch> stretches,
  String owner, {
  required bool fromA,
}) {
  final nearest = fromA ? stretches.first : stretches.last;
  if (nearest.ownerId != owner) return null;
  if (fromA) return KmSpan(0, nearest.toKm);
  final last = stretches.length - 1;
  return KmSpan(last == 0 ? 0 : stretches[last - 1].toKm, nearest.toKm);
}

/// The city at the end of [road] nearest to [span]'s middle.
String _cityNear(Road road, KmSpan span) =>
    (span.fromKm + span.toKm) / 2 <= road.length / 2
    ? road.provinceA
    : road.provinceB;

/// How long [spans] are together.
double _km(List<KmSpan> spans) => spans.fold(0.0, (sum, s) => sum + s.length);

/// The first [km] of [spans] (in order), from their start or their end.
List<KmSpan> _nearest(
  List<KmSpan> spans,
  double km, {
  required bool fromStart,
}) {
  final taken = <KmSpan>[];
  var left = km;
  for (final s in fromStart ? spans : spans.reversed) {
    if (left <= 0) break;
    final length = math.min(left, s.length);
    taken.add(
      fromStart
          ? KmSpan(s.fromKm, s.fromKm + length)
          : KmSpan(s.toKm - length, s.toKm),
    );
    left -= length;
  }
  return taken;
}

/// The parts in both [a] and [b].
List<KmSpan> _shared(List<KmSpan> a, List<KmSpan> b) => [
  for (final x in a)
    for (final y in b)
      if (math.min(x.toKm, y.toKm) > math.max(x.fromKm, y.fromKm))
        KmSpan(math.max(x.fromKm, y.fromKm), math.min(x.toKm, y.toKm)),
];

/// [spans] without what is in [removed].
List<KmSpan> _without(List<KmSpan> spans, List<KmSpan> removed) {
  var left = spans;
  for (final r in removed) {
    left = [
      for (final s in left) ...[
        if (math.min(s.toKm, r.fromKm) - s.fromKm > _tinyKm)
          KmSpan(s.fromKm, math.min(s.toKm, r.fromKm)),
        if (s.toKm - math.max(s.fromKm, r.toKm) > _tinyKm)
          KmSpan(math.max(s.fromKm, r.toKm), s.toKm),
      ],
    ];
  }
  return left;
}

/// [spans] in order, with the ones that touch made one.
List<KmSpan> _joined(List<KmSpan> spans) {
  final sorted = [...spans]..sort((a, b) => a.fromKm.compareTo(b.fromKm));
  final joined = <KmSpan>[];
  for (final s in sorted) {
    if (joined.isNotEmpty && s.fromKm - joined.last.toKm <= _tinyKm) {
      final last = joined.removeLast();
      joined.add(KmSpan(last.fromKm, math.max(last.toKm, s.toKm)));
    } else {
      joined.add(s);
    }
  }
  return joined;
}
