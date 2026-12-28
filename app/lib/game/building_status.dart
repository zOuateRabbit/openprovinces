import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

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
  if (p.buildings.contains(building)) return BuildingStatus.damaged;
  return BuildingStatus.none;
}

/// The colour of each status.
final statusColors = {
  BuildingStatus.built: Colors.green.shade600,
  BuildingStatus.building: Colors.orange.shade700,
  BuildingStatus.queued: Colors.orange.shade700,
  BuildingStatus.damaged: Colors.grey.shade500,
  BuildingStatus.none: Colors.red.shade600,
};

/// The icon for each building.
const buildingIcons = {
  Building.recruitmentOffice: Icons.badge,
  Building.barracks: Icons.cabin,
  Building.fortress: Icons.castle,
  Building.farm: Icons.agriculture,
  Building.market: Icons.storefront,
};
