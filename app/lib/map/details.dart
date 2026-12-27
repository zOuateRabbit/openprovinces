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

  /// "Garrison: 10k infantry", or "Garrison: none".
  String _garrisonLine(MapProvince p) {
    final garrison = state.provinces[p.id]!.garrison;
    if (troopCount(garrison) == 0) return 'Garrison: none';
    return 'Garrison: ${[for (final MapEntry(key: type, value: n) in garrison.entries) '${formatMen(n)} $type'].join(', ')}';
  }

  /// "Battle: 1d 14h", then one line per side, or nothing if no battle.
  List<String> _battleLines(String provinceId) {
    final battle = battleIn(state, provinceId);
    if (battle == null) return const [];
    return [
      'Battle: ${formatDuration(state.gameTime.difference(battle.startedAt))}',
      for (final side in battleSides(state, battle))
        '${_playerName(side.playerId)}: ${formatMen(side.men)}, '
            'morale ${side.morale.round()}, lost ${formatMen(side.lost)}',
    ];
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
        a.name,
        'Owner: ${_playerName(a.ownerId)}',
        for (final MapEntry(key: type, value: n) in a.units.entries)
          '${formatMen(n)} $type',
        'Morale: ${a.morale.round()}',
        if (a.moving)
          'To ${destinationName(a, map)}, '
              'arrives ${formatStoryTime(_arrival(a))}'
        else if (a.roadId != null)
          'Stopped on the road'
        else
          armyStatus(state, map, a),
        if (a.roadId == null) ..._battleLines(a.provinceId),
      ],
      // A group box: several armies of one owner, too close for a box each.
      List<Army> group => [
        '${group.length} armies · ${formatMen(groupMen(group))}',
        'Owner: ${_playerName(group.first.ownerId)}',
        for (final a in group) '${a.name}: ${formatMen(troopCount(a.units))}',
      ],
      MapProvince p => [
        p.isCapital ? '${p.name} (capital)' : p.name,
        _ownerLine(p),
        'Morale: ${state.provinces[p.id]!.morale.round()}',
        'Terrain: ${p.terrain.name}',
        _garrisonLine(p),
        'Recruits: ${_number(recruitsPerDay(state, map, p.id))}/day '
            '(base ${_number(p.baseRecruitment)})',
        ..._battleLines(p.id),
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

/// Where an army standing in a city is: "In Westmark", "Fighting at
/// Midvale", or "Fighting at Midvale, then to Eastholm" when a battle
/// stopped it on its way.
String armyStatus(GameState state, GameMap map, Army a) {
  final city = map.province(a.provinceId).name;
  if (battleIn(state, a.provinceId) == null) return 'In $city';
  if (a.path.isEmpty) return 'Fighting at $city';
  return 'Fighting at $city, then to ${destinationName(a, map)}';
}

/// Where [a] is going, after "To": its destination city ("Eastholm"),
/// or the road it will stop on ("the Midvale–Eastholm road").
String destinationName(Army a, GameMap map) {
  final roads = [?a.roadId, ...a.path];
  if (a.stopKm == null || roads.isEmpty) {
    return map.province(destinationOf(a, map)).name;
  }
  final road = map.road(roads.last);
  return 'the ${map.province(road.provinceA).name}–'
      '${map.province(road.provinceB).name} road';
}

/// All the men of [armies].
int groupMen(List<Army> armies) =>
    armies.fold(0, (n, a) => n + troopCount(a.units));

/// 38 hours -> "1d 14h", 5 hours -> "5h".
String formatDuration(Duration d) =>
    d.inDays > 0 ? '${d.inDays}d ${d.inHours % 24}h' : '${d.inHours}h';

/// Men, short: 850, 9.6k, 10k, 11.5k, 120k.
String formatMen(int men) {
  if (men < 1000) return '$men';
  final thousands = men / 1000;
  // One decimal below 100k, none above; no ".0".
  final text = thousands < 100
      ? thousands.toStringAsFixed(1)
      : thousands.toStringAsFixed(0);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}k';
}
