import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show formatDuration;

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
  Building.factory: Icons.factory,
  Building.railwayStation: Icons.train,
};

/// What each building improves, and its level 1 factor (a farm: ×1.5
/// food). The recruitment office has none: it is an on/off switch.
const buildingEffects = {
  Building.barracks: ('recruits', barracksFactor),
  Building.fortress: ('city defence', fortressBonus),
  Building.farm: ('food', farmFactor),
  Building.market: ('money', marketFactor),
};

/// What [building] gives at [level]: "+75 % food", or for a factory "a gun
/// every 2h"; null for one with no bonus (the recruitment office).
String? effectAt(Building building, int level) {
  if (building == Building.factory) {
    return 'a gun every ${formatDuration(gunTime(level))}';
  }
  final (what, factor) = buildingEffects[building] ?? (null, 1.0);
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
