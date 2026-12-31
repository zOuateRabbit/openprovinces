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
const railwayRepairShare = 0.25;

/// Converting a km, damaged or not, to another gauge costs this share of
/// laying it, and of its time. (placeholder)
const railwayConversionShare = 0.5;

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
) => _withStation(
  state,
  playerId,
  provinceId,
  (province) => province.copyWith(railwaysPaused: paused),
);

/// [state] with [provinceId]'s railway station converting the track of
/// another gauge it reaches to its owner [playerId]'s, or ([convert] false)
/// keeping it as it is. Throws a StateError if the province isn't theirs or
/// has no station.
GameState setConvertsTrack(
  GameState state,
  String playerId,
  String provinceId,
  bool convert,
) => _withStation(
  state,
  playerId,
  provinceId,
  (province) => province.copyWith(convertsTrack: convert),
);

/// [state] with [provinceId] [changed], once checked to be [playerId]'s and
/// to have a railway station.
GameState _withStation(
  GameState state,
  String playerId,
  String provinceId,
  ProvinceState Function(ProvinceState) changed,
) {
  final province = state.provinces[provinceId]!;
  if (province.ownerId != playerId) throw StateError('Not your province');
  if (!province.buildings.contains(Building.railwayStation)) {
    throw StateError('No railway station');
  }
  return state.copyWith(
    provinces: {...state.provinces, provinceId: changed(province)},
  );
}

/// The gauge of [playerId]'s railways.
RailGauge gaugeOf(GameState state, String playerId) =>
    state.players.firstWhere((p) => p.id == playerId).gauge;

/// The gauge of [railway]'s track at [km] (from its road's provinceA end).
RailGauge gaugeAt(Railway railway, double km) =>
    railway.wide.any((s) => s.fromKm <= km && km <= s.toKm)
    ? RailGauge.wide
    : RailGauge.standard;

/// The track of [railway], working or damaged, that isn't of [gauge].
List<KmSpan> trackNotOf(Railway railway, RailGauge gauge) {
  final track = _joined([...railway.working, ...railway.damaged]);
  return switch (gauge) {
    RailGauge.standard => _shared(track, railway.wide),
    RailGauge.wide => _without(track, railway.wide),
  };
}

/// What a railway station is doing: [paused] by its owner; [stopped]
/// (damaged, its upkeep unpaid, or an enemy army in its city); [waiting]
/// for money or materials; [working]; or [done], nothing left to do.
enum StationWork { paused, stopped, waiting, working, done }

/// What a railway station is doing, and along how many of its roads its
/// next job is to repair track, to convert it, and to lay it.
/// [otherGaugeKm]: how much track it reaches that isn't of its owner's
/// gauge.
typedef StationReport = ({
  StationWork work,
  int repairing,
  int converting,
  int laying,
  double otherGaugeKm,
});

/// What [provinceId]'s railway station is doing; null if it has none.
StationReport? stationWork(GameState state, GameMap map, String provinceId) {
  final province = state.provinces[provinceId]!;
  final owner = province.ownerId;
  if (owner == null) return null;
  if (!province.buildings.contains(Building.railwayStation)) return null;
  var repairing = 0;
  var converting = 0;
  var laying = 0;
  var otherGaugeKm = 0.0;
  for (final road in map.roadsOf(provinceId)) {
    final left = _workLeft(state, road, provinceId, owner);
    if (left.toRepair.isNotEmpty) {
      repairing++;
    } else if (left.toConvert.isNotEmpty) {
      converting++;
    } else if (left.toLay.isNotEmpty) {
      laying++;
    }
    otherGaugeKm += left.otherGaugeKm;
  }
  final short = railwayCostPerKm.keys.any(
    (r) => state.stockOf(owner, r) < railwayReserve + 1,
  );
  final StationWork work;
  if (province.railwaysPaused) {
    work = StationWork.paused;
  } else if (!_canWork(state, provinceId)) {
    work = StationWork.stopped;
  } else if (repairing + converting + laying == 0) {
    work = StationWork.done;
  } else {
    work = short ? StationWork.waiting : StationWork.working;
  }
  return (
    work: work,
    repairing: repairing,
    converting: converting,
    laying: laying,
    otherGaugeKm: otherGaugeKm,
  );
}

/// What work along one road costs per story day, whatever the work: at half
/// the price of laying, twice the km are done.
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
    roads += station.repairing + station.converting + station.laying;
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
/// track of its owner's gauge where there is none. Track of another gauge
/// is repaired as it is, or, if the station converts it (see
/// [setConvertsTrack]), made its owner's gauge after the repairs. Paid km by
/// km; short of money or materials (see [railwayReserve]), it waits. None
/// works with an enemy army in its city.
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
/// nothing), and what is left to do there. [otherGaugeKm]: how much of the
/// track there isn't of [owner]'s gauge.
({
  KmSpan? reach,
  List<KmSpan> toRepair,
  List<KmSpan> toConvert,
  List<KmSpan> toLay,
  double otherGaugeKm,
})
_workLeft(GameState state, Road road, String cityId, String owner) {
  final fromA = road.provinceA == cityId;
  final reach = _heldFrom(stretchesOf(state, road), owner, fromA: fromA);
  if (reach == null) {
    return (
      reach: null,
      toRepair: const [],
      toConvert: const [],
      toLay: const [],
      otherGaugeKm: 0,
    );
  }
  final railway = state.railways[road.id] ?? Railway();
  final other = _shared(trackNotOf(railway, gaugeOf(state, owner)), [reach]);
  final toConvert = state.provinces[cityId]!.convertsTrack
      ? other
      : const <KmSpan>[];
  return (
    reach: reach,
    toRepair: _without(_shared(railway.damaged, [reach]), toConvert),
    toConvert: toConvert,
    toLay: _without([reach], [...railway.working, ...railway.damaged]),
    otherGaugeKm: _km(other),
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
  final work = _workLeft(state, road, cityId, owner);
  final reach = work.reach;
  if (reach == null) return state;
  final before = state.railways[road.id] ?? Railway();

  // Its jobs, one after the other: each only in the time left once the one
  // before is all done. [share]: of the price and time of laying.
  final stock = {...?state.stocks[owner]};
  var daysLeft = days;
  List<KmSpan> workOn(List<KmSpan> spans, double share) {
    if (spans.isEmpty || daysLeft <= 0) return const [];
    final kmPerDay = railwayKmPerDay / share;
    final payable = [
      for (final MapEntry(key: r, value: price) in railwayCostPerKm.entries)
        math.max(0.0, (stock[r] ?? 0) - railwayReserve) / (price * share),
    ].reduce(math.min);
    final done = _nearest(
      spans,
      math.min(daysLeft * kmPerDay, payable),
      fromStart: fromA,
    );
    final km = _km(done);
    for (final MapEntry(key: r, value: price) in railwayCostPerKm.entries) {
      stock[r] = (stock[r] ?? 0) - price * share * km;
    }
    final allDone = _km(spans) - km <= _tinyKm;
    daysLeft = allDone ? daysLeft - km / kmPerDay : 0;
    return done;
  }

  final repaired = workOn(work.toRepair, railwayRepairShare);
  final converted = workOn(work.toConvert, railwayConversionShare);
  final laid = workOn(work.toLay, 1);
  if (repaired.isEmpty && converted.isEmpty && laid.isEmpty) return state;

  final gauge = gaugeOf(state, owner);
  final ofItsGauge = [...converted, ...laid];
  final next = state.copyWith(
    stocks: {...state.stocks, owner: stock},
    railways: {
      ...state.railways,
      road.id: Railway(
        working: _joined([...before.working, ...repaired, ...ofItsGauge]),
        damaged: _without(before.damaged, [...repaired, ...converted]),
        wide: gauge == RailGauge.wide
            ? _joined([...before.wide, ...ofItsGauge])
            : _without(before.wide, ofItsGauge),
      ),
    },
  );

  // An event once the whole line works, and once all of it is converted.
  final ownsRoad = reach.length >= road.length - _tinyKm;
  if (!ownsRoad || !railwayWhole(next, road)) return next;
  final allConverted =
      converted.isNotEmpty &&
      trackNotOf(next.railways[road.id]!, gauge).isEmpty;
  if (railwayWhole(state, road) && !allConverted) return next;
  return next.withEvents([
    RailwayFinished(
      next.gameTime,
      cityId,
      owner,
      roadId: road.id,
      repaired: laid.isEmpty && !allConverted,
      converted: allConverted,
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
      wide: railway.wide,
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
