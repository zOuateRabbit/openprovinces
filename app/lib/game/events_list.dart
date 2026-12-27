import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show buildingNames, formatMen;
import '../map/player_colors.dart';
import 'game_controller.dart';

/// The match's latest events, newest first: when, a dot in the colour of
/// who did it, and what. Clicking one selects its city.
class EventsList extends StatelessWidget {
  const EventsList({super.key, required this.game});

  final GameController game;

  /// How many of the latest events are shown.
  static const shown = 30;

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).textTheme.bodySmall;
    final events = game.state.events;
    final latest = events.reversed.take(shown).toList();
    if (latest.isEmpty) return Text('Nothing yet.', style: hint);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in latest)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            minLeadingWidth: 12,
            leading: Icon(
              Icons.circle,
              size: 10,
              color: colorOf(game.state, actorOf(e)),
            ),
            title: Text(eventText(game.state, game.map, e)),
            subtitle: Text(formatShortTime(e.time)),
            onTap: () => game.selectProvince(game.map.province(e.provinceId)),
          ),
      ],
    );
  }
}

/// Who the event is about, for its colour: the capturer, the winner, the
/// army's owner; null (grey) for a battle's start, recap or a draw.
String? actorOf(GameEvent e) => switch (e) {
  BattleStarted() || BattleDay() => null,
  BattleEnded(:final winnerId) => winnerId,
  ProvinceCaptured(:final ownerId) => ownerId,
  ProvinceRebelled(:final toOwnerId) => toOwnerId,
  BuildingFinished(:final ownerId) => ownerId,
  ArmyBroke(:final ownerId) ||
  ArmySurrendered(:final ownerId) ||
  ArmyDestroyed(:final ownerId) => ownerId,
};

/// One line saying what happened, e.g. "Westmark took Southfen from
/// Eastholm". A `switch` on a sealed class: a new kind of event will not
/// compile until it has its text here.
String eventText(GameState state, GameMap map, GameEvent e) {
  String player(String id) =>
      state.players.where((p) => p.id == id).firstOrNull?.name ?? id;
  String city(String id) => map.province(id).name;
  String losses(Map<String, int> lost) => [
    for (final MapEntry(key: p, value: n) in lost.entries)
      '${player(p)} lost ${formatMen(n)}',
  ].join(', ');
  final at = city(e.provinceId);
  // In the city, or on a road near it.
  final where = e.roadId == null ? 'at $at' : 'near $at';

  return switch (e) {
    BattleStarted(:final playerIds) =>
      'Battle $where: ${playerIds.map(player).join(' vs ')}',
    BattleDay(:final day, losses: final lost) =>
      '${e.roadId == null ? at : 'Near $at'}, day $day: ${losses(lost)}',
    BattleEnded(:final winnerId, losses: final lost) =>
      winnerId == null
          ? 'Battle $where over, nobody left: ${losses(lost)}'
          : '${player(winnerId)} won $where: ${losses(lost)}',
    ProvinceCaptured(:final ownerId, :final previousOwnerId) =>
      previousOwnerId == null
          ? '${player(ownerId)} took $at'
          : '${player(ownerId)} took $at from ${player(previousOwnerId)}',
    ProvinceRebelled(
      :final fromOwnerId,
      :final toOwnerId,
      :final fledMen,
      :final fledToId,
    ) =>
      (toOwnerId == null
              ? '$at rebelled against ${player(fromOwnerId)} and is free'
              : '$at rebelled against ${player(fromOwnerId)}, '
                    'back to ${player(toOwnerId)}') +
          (fledToId == null
              ? ''
              : '; ${formatMen(fledMen)} men fled to ${city(fledToId)}'),
    BuildingFinished(:final ownerId, :final building, :final repaired) =>
      // "built a fortress", "repaired the barracks".
      '${player(ownerId)} ${repaired ? 'repaired the' : 'built'} '
          '${repaired || building == Building.barracks ? '' : 'a '}'
          '${buildingNames[building]!.toLowerCase()} in $at',
    ArmyBroke(:final ownerId, :final armyName, :final retreatToId) =>
      "${player(ownerId)}'s $armyName broke $where, "
          'retreating to ${city(retreatToId)}',
    ArmySurrendered(:final ownerId, :final armyName, :final men) =>
      "${player(ownerId)}'s $armyName surrendered at $at "
          '(${formatMen(men)} men)',
    ArmyDestroyed(:final ownerId, :final armyName) =>
      "${player(ownerId)}'s $armyName was destroyed $where",
  };
}

const _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "2 Jun, 14:05"
String formatShortTime(DateTime t) =>
    '${t.day} ${_shortMonths[t.month - 1]}, '
    '${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}';
