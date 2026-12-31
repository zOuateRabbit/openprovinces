import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show formatDuration, formatMen;

/// Where a building of a city stands, for its icon's colour.
enum BuildingStatus {
  /// Built and working: green.
  built,

  /// Being built or repaired now: orange, with its progress.
  building,

  /// Waiting in the city's queue: orange outline.
  queued,

  /// Built, but damaged (it does nothing): grey.
  damaged,

  /// Built, but its nation's upkeep is unpaid (it does nothing): amber.
  unpaid,

  /// Not built: red.
  none,
}

/// [building]'s status in [provinceId].
BuildingStatus buildingStatus(
  GameState state,
  String provinceId,
  Building building,
) {
  final p = state.provinces[provinceId]!;
  if (p.construction?.building == building) return BuildingStatus.building;
  if (p.queue.contains(building)) return BuildingStatus.queued;
  if (p.works(building)) return BuildingStatus.built;
  if (p.damaged.contains(building)) return BuildingStatus.damaged;
  if (p.buildings.contains(building)) return BuildingStatus.unpaid;
  return BuildingStatus.none;
}

/// The colour of each status.
final statusColors = {
  BuildingStatus.built: Colors.green.shade600,
  BuildingStatus.building: Colors.orange.shade700,
  BuildingStatus.queued: Colors.orange.shade700,
  BuildingStatus.damaged: Colors.grey.shade500,
  BuildingStatus.unpaid: Colors.amber.shade600,
  BuildingStatus.none: Colors.red.shade600,
};

/// The icon for each building.
const buildingIcons = {
  Building.recruitmentOffice: Icons.badge,
  Building.barracks: Icons.cabin,
  Building.fortress: Icons.castle,
  Building.farm: Icons.agriculture,
  Building.market: Icons.storefront,
  Building.mine: Icons.hardware,
  Building.sawmill: Icons.carpenter,
  Building.factory: Icons.factory,
  Building.railwayStation: Icons.train,
};

/// What a railway station is doing, in words: "Laying track on 2 roads ·
/// 7k money, 10k materials a day".
String stationLine(StationReport station) {
  final StationReport(:work, :repairing, :converting, :laying) = station;
  String roads(int n) => '$n road${n == 1 ? '' : 's'}';
  switch (work) {
    case StationWork.paused:
      return 'Paused: no track laid or repaired';
    case StationWork.stopped:
      return 'Stopped: station damaged, unpaid or under attack';
    case StationWork.waiting:
      return 'Waiting: it leaves ${formatMen(railwayReserve.round())} money '
          'and materials in your stock';
    case StationWork.done:
      return 'All track laid, as far as you hold the roads';
    case StationWork.working:
      final onRoads = repairing + converting + laying;
      final cost = [
        for (final MapEntry(key: r, value: perDay)
            in railwayCostPerRoadDay.entries)
          '${formatMen((perDay * onRoads).round())} ${r.name}',
      ].join(', ');
      final what = [
        if (repairing > 0) 'repairing track on ${roads(repairing)}',
        if (converting > 0) 'converting track on ${roads(converting)}',
        if (laying > 0) 'laying track on ${roads(laying)}',
      ].join(', ');
      return '${what[0].toUpperCase()}${what.substring(1)} · $cost a day';
  }
}

/// What its rail links give [provinceId], in words: "Linked to Westmark by
/// rail: +25 % production"; for a capital, "2 cities linked by rail: +10 %
/// production". Null for a city without link nor railway station.
String? railLinkLine(GameState state, GameMap map, String provinceId) {
  final province = state.provinces[provinceId]!;
  final owner = province.ownerId;
  if (owner == null) return null;
  final links = railLinks(state, map, owner);
  final factor = railLinkFactors(state, map, owner)[provinceId] ?? 1;
  final percent = ((factor - 1) * 1000).round() / 10;
  final bonus =
      '+${percent.toStringAsFixed(1).replaceFirst('.0', '')} % production';
  final capital = state.players.firstWhere((p) => p.id == owner).capitalId;
  if (provinceId == capital) {
    if (links.isEmpty) return null;
    final cities = links.length == 1 ? '1 city' : '${links.length} cities';
    return '$cities linked by rail: $bonus';
  }
  final name = map.province(capital).name;
  return switch (links[provinceId]) {
    RailLink.direct => 'Linked to $name by rail: $bonus',
    RailLink.changing =>
      'Linked to $name by rail: $bonus, halved by the change of gauge on '
          'the way',
    null when province.buildings.contains(Building.railwayStation) =>
      'Not linked to $name: that takes working track all the way, on roads '
          'you hold',
    null => null,
  };
}

/// What converting [km] of track to another gauge costs: "4.2k money, 6k
/// materials".
String conversionCostText(double km) => [
  for (final MapEntry(key: r, value: price) in railwayCostPerKm.entries)
    '${formatMen((price * railwayConversionShare * km).round())} ${r.name}',
].join(', ');

/// What each building improves, and its level 1 factor (a farm: ×1.5
/// food). The recruitment office has none: it is an on/off switch. The
/// mine's and the sawmill's depend on the terrain: see [effectAt].
const buildingEffects = {
  Building.barracks: ('recruits', barracksFactor),
  Building.fortress: ('city defence', fortressBonus),
  Building.farm: ('food', farmFactor),
  Building.market: ('money', marketFactor),
};

/// What [building] gives at [level] on [terrain]: "+75 % food", "+60 %
/// materials (hills)", or for a factory "a gun every 2h"; null for one with
/// no bonus (the recruitment office).
String? effectAt(Building building, int level, Terrain terrain) {
  if (building == Building.factory) {
    return 'a gun every ${formatDuration(gunTime(level))}';
  }
  final (what, factor) = switch (building) {
    Building.mine => ('materials (${terrain.name})', mineFactor[terrain]!),
    Building.sawmill => (
      'materials (${terrain.name})',
      sawmillFactor[terrain]!,
    ),
    _ => buildingEffects[building] ?? (null, 1.0),
  };
  if (what == null) return null;
  final working = ProvinceState(levels: {building: level});
  // Rounded to a tenth first: 34.99999 is 35.
  final percent =
      ((buildingFactor(working, building, factor) - 1) * 1000).round() / 10;
  // 50, 75, 87.5: one decimal only when it has one.
  final text = percent == percent.roundToDouble()
      ? '${percent.round()}'
      : percent.toStringAsFixed(1);
  return '+$text % $what';
}

/// "Farm 2" from level 2 on; "Farm" at level 1 (and for a building
/// without levels).
String buildingWithLevel(String name, Building building, int level) =>
    maxLevel[building]! > 1 && level > 1 ? '$name $level' : name;
