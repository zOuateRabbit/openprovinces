import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game/clock_bar.dart';

/// The details of an army, a province or a road: a bold title, then one
/// line per fact. Used by the hover card and the side panel.
class DetailLines extends StatelessWidget {
  const DetailLines({
    super.key,
    required this.map,
    required this.state,
    required this.item,
  });

  final GameMap map;
  final GameState state;
  final Object item;

  String _playerName(String id) =>
      state.players.firstWhere((p) => p.id == id).name;

  /// "Owner: Westmark", or "Neutral".
  String _ownerLine(MapProvince p) {
    final ownerId = state.provinces[p.id]?.ownerId;
    return ownerId == null ? 'Neutral' : 'Owner: ${_playerName(ownerId)}';
  }

  /// Story time when [a] arrives: now + daysToArrive.
  DateTime _arrival(Army a) => state.gameTime.add(
    Duration(
      microseconds: (daysToArrive(a, map) * Duration.microsecondsPerDay)
          .round(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // First line = title (bold), then the details.
    final lines = switch (item) {
      Army a => [
        'Army of ${_playerName(a.ownerId)}',
        for (final MapEntry(key: type, value: n) in a.units.entries) '$n $type',
        'Morale: ${a.morale.round()}',
        if (a.moving)
          'To ${map.province(destinationOf(a, map)).name}, '
              'arrives ${formatStoryTime(_arrival(a))}'
        else if (a.roadId != null)
          'Stopped on the road'
        else
          'In ${map.province(a.provinceId).name}',
      ],
      MapProvince p => [
        p.isCapital ? '${p.name} (capital)' : p.name,
        _ownerLine(p),
        'Morale: ${state.provinces[p.id]!.morale.round()}',
        'Terrain: ${p.terrain.name}',
        'Production: ${_number(p.baseProduction)}/day',
      ],
      Road r => [
        '${map.province(r.provinceA).name} – ${map.province(r.provinceB).name}',
        'Length: ${r.length.toStringAsFixed(0)} km',
        if (r.quality < 1) 'Slow track (×${r.quality})',
        'Infantry: ${_infantryDays(r).toStringAsFixed(1)} days',
      ],
      _ => <String>['?'],
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(lines.first, style: const TextStyle(fontWeight: FontWeight.bold)),
        for (final line in lines.skip(1)) Text(line),
      ],
    );
  }

  /// 4.0 -> "4", 2.5 -> "2.5": no ".0" on whole numbers.
  String _number(double n) => n.toStringAsFixed(n % 1 == 0 ? 0 : 1);

  /// Days for infantry to march the whole road, with the same formula as
  /// the engine's movement: km/day × road quality.
  double _infantryDays(Road r) =>
      r.length / (unitSpeedsKmPerDay['infantry']! * r.quality);
}
