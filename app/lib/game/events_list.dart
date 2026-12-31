import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show buildingNames, formatDuration, formatMen;
import '../map/player_colors.dart';
import 'battle_report.dart';
import 'clock_bar.dart' show formatStoryTime;
import 'game_controller.dart';

/// The kinds of events, for the filter chips.
enum EventKind { battles, cities, buildings, armies, victory }

/// The chips' labels.
const eventKindNames = {
  EventKind.battles: 'Battles',
  EventKind.cities: 'Cities',
  EventKind.buildings: 'Buildings',
  EventKind.armies: 'Armies',
  EventKind.victory: 'Victory',
};

/// [e]'s kind: battles (start, days, end, and shelling), cities (captures,
/// rebellions), buildings (and guns made), armies (broke, surrendered,
/// destroyed, exhausted), or victory (and nations defeated).
EventKind kindOf(GameEvent e) => switch (e) {
  BattleStarted() ||
  BattleDay() ||
  BattleEnded() ||
  ShellingStarted() ||
  ShellingEnded() => EventKind.battles,
  ProvinceCaptured() || ProvinceRebelled() => EventKind.cities,
  BuildingFinished() ||
  RailwayFinished() ||
  RailwayCut() ||
  GunTargetReached() ||
  BuildingsStopped() ||
  BuildingsRestarted() => EventKind.buildings,
  ArmyBroke() ||
  ArmySurrendered() ||
  ArmyDestroyed() ||
  ArmyExhausted() => EventKind.armies,
  NationDefeated() ||
  VictoryNear() ||
  VictoryPrevented() ||
  MatchWon() => EventKind.victory,
};

/// The players [e] is about: who fought, took, lost, built... (An army's
/// end names only its owner.)
Set<String> playersIn(GameEvent e) => switch (e) {
  BattleStarted(:final playerIds) => {...playerIds},
  BattleDay(:final losses) => {...losses.keys},
  BattleEnded(:final winnerId, :final losses) => {?winnerId, ...losses.keys},
  ShellingStarted(:final ownerId, :final targetOwnerId) ||
  ShellingEnded(
    :final ownerId,
    :final targetOwnerId,
  ) => {ownerId, targetOwnerId},
  ProvinceCaptured(:final ownerId, :final previousOwnerId) => {
    ownerId,
    ?previousOwnerId,
  },
  ProvinceRebelled(:final fromOwnerId, :final toOwnerId) => {
    fromOwnerId,
    ?toOwnerId,
  },
  BuildingFinished(:final ownerId) ||
  RailwayFinished(:final ownerId) ||
  RailwayCut(:final ownerId) ||
  GunTargetReached(:final ownerId) => {ownerId},
  BuildingsStopped(:final playerId) ||
  BuildingsRestarted(:final playerId) ||
  NationDefeated(:final playerId) ||
  VictoryNear(:final playerId) ||
  VictoryPrevented(:final playerId) => {playerId},
  MatchWon(:final winnerId) => {?winnerId},
  ArmyBroke(:final ownerId) ||
  ArmySurrendered(:final ownerId) ||
  ArmyDestroyed(:final ownerId) ||
  ArmyExhausted(:final ownerId) => {ownerId},
};

/// Which events the list shows: those of [kinds] and about [players];
/// an empty set lets everything through.
typedef EventFilter = ({Set<EventKind> kinds, Set<String> players});

const noEventFilter = (kinds: <EventKind>{}, players: <String>{});

/// Whether [filter] lets [e] through.
bool passes(EventFilter filter, GameEvent e) =>
    (filter.kinds.isEmpty || filter.kinds.contains(kindOf(e))) &&
    (filter.players.isEmpty || playersIn(e).any(filter.players.contains));

/// The match's latest events, newest first: when, a dot in the colour of
/// who did it, and what. Clicking one selects its city. A filter button at
/// the top filters them by kind and by player.
class EventsList extends StatelessWidget {
  const EventsList({
    super.key,
    required this.game,
    this.filter = noEventFilter,
    this.onFilter,
  });

  final GameController game;

  /// What is shown; [onFilter] (if given) gets the new filter when one is
  /// ticked: no filter button without it.
  final EventFilter filter;
  final void Function(EventFilter filter)? onFilter;

  /// How many of the latest events (that pass the filter) are shown.
  static const shown = 30;

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).textTheme.bodySmall;
    final events = game.state.events;
    final latest = events.reversed
        .where((e) => passes(filter, e))
        .take(shown)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onFilter case final set?) _filterBar(set),
        if (latest.isEmpty)
          Text(
            events.isEmpty ? 'Nothing yet.' : 'Nothing with these filters.',
            style: hint,
          ),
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
            // A battle's event opens its report; others select the city.
            trailing: e.battleNumber == null
                ? null
                : const Icon(Icons.bar_chart, size: 18),
            onTap: () => switch (e.battleNumber) {
              final number? => showBattleReport(context, game, number),
              null => game.selectProvince(game.map.province(e.provinceId)),
            },
          ),
      ],
    );
  }

  /// The filter, in one row: what it shows ("All events", "Buildings ·
  /// Westmark"), and a filter button (with a badge counting the filters
  /// on) opening a menu of checkboxes: the kinds, then the players in
  /// their colours, then Clear. The menu stays open while ticking. None
  /// ticked in a group means all of it.
  Widget _filterBar(void Function(EventFilter) set) {
    Set<T> flip<T>(Set<T> s, T x) =>
        s.contains(x) ? ({...s}..remove(x)) : {...s, x};
    final on = filter.kinds.length + filter.players.length;
    String player(String id) =>
        game.state.players.firstWhere((p) => p.id == id).name;
    final summary = on == 0
        ? 'All events'
        : [
            for (final k in EventKind.values)
              if (filter.kinds.contains(k)) eventKindNames[k]!,
            for (final p in game.state.players)
              if (filter.players.contains(p.id)) player(p.id),
          ].join(' · ');
    return Row(
      children: [
        Expanded(child: Text(summary, style: const TextStyle(fontSize: 12))),
        MenuAnchor(
          menuChildren: [
            for (final k in EventKind.values)
              CheckboxMenuButton(
                value: filter.kinds.contains(k),
                closeOnActivate: false, // tick several in a row
                onChanged: (_) => set((
                  kinds: flip(filter.kinds, k),
                  players: filter.players,
                )),
                child: Text(eventKindNames[k]!),
              ),
            const Divider(height: 1),
            for (final p in game.state.players)
              CheckboxMenuButton(
                value: filter.players.contains(p.id),
                closeOnActivate: false,
                onChanged: (_) => set((
                  kinds: filter.kinds,
                  players: flip(filter.players, p.id),
                )),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 10,
                      color: colorOf(game.state, p.id),
                    ),
                    const SizedBox(width: 6),
                    Text(p.name),
                  ],
                ),
              ),
            const Divider(height: 1),
            MenuItemButton(
              onPressed: on == 0 ? null : () => set(noEventFilter),
              leadingIcon: const Icon(Icons.filter_alt_off),
              child: const Text('Clear filters'),
            ),
          ],
          builder: (context, menu, _) => IconButton(
            tooltip: 'Filter events',
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            icon: Badge(
              isLabelVisible: on > 0,
              label: Text('$on'),
              child: Icon(
                on > 0 ? Icons.filter_alt : Icons.filter_alt_outlined,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Who the event is about, for its colour: the capturer, the winner, the
/// army's owner, who shells; null (grey) for a battle's start, recap or a
/// draw.
String? actorOf(GameEvent e) => switch (e) {
  BattleStarted() || BattleDay() => null,
  BattleEnded(:final winnerId) => winnerId,
  ShellingStarted(:final ownerId) || ShellingEnded(:final ownerId) => ownerId,
  ProvinceCaptured(:final ownerId) => ownerId,
  ProvinceRebelled(:final toOwnerId) => toOwnerId,
  BuildingFinished(:final ownerId) ||
  RailwayFinished(:final ownerId) ||
  RailwayCut(:final ownerId) ||
  GunTargetReached(:final ownerId) => ownerId,
  BuildingsStopped(:final playerId) ||
  BuildingsRestarted(:final playerId) ||
  NationDefeated(:final playerId) ||
  VictoryNear(:final playerId) ||
  VictoryPrevented(:final playerId) => playerId,
  MatchWon(:final winnerId) => winnerId,
  ArmyBroke(:final ownerId) ||
  ArmySurrendered(:final ownerId) ||
  ArmyDestroyed(:final ownerId) ||
  ArmyExhausted(:final ownerId) => ownerId,
};

/// The cities road [roadId] joins: "Northwood–Midvale".
String _roadCities(GameMap map, String roadId) {
  final road = map.road(roadId);
  return '${map.province(road.provinceA).name}–'
      '${map.province(road.provinceB).name}';
}

/// One line saying what happened, e.g. "Westmark took Southfen from
/// Eastholm". A `switch` on a sealed class: a new kind of event will not
/// compile until it has its text here.
String eventText(GameState state, GameMap map, GameEvent e) {
  String player(String id) => playerName(state, id);
  String city(String id) => map.province(id).name;
  String losses(Map<String, int> lost) => [
    for (final MapEntry(key: p, value: n) in lost.entries)
      '${player(p)} lost ${formatMen(n)}',
  ].join(', ');
  final at = city(e.provinceId);
  // In the city, or on a road near it.
  final where = e.roadId == null ? 'at $at' : 'near $at';
  // What is shelled: "Midvale" (its garrison), or "Eastholm's 1st Army
  // at Midvale".
  String shelled(String ownerId, String? armyName) =>
      armyName == null ? at : "${player(ownerId)}'s $armyName $where";
  // What a nation holds to win.
  String held(VictoryCondition condition) => switch (condition) {
    VictoryCondition.enemiesDefeated => 'the field alone',
    VictoryCondition.allCapitals => 'all capitals',
    VictoryCondition.provinceShare =>
      '${state.settings.victory.provincePercent} % of the provinces',
  };

  return switch (e) {
    BattleStarted(:final playerIds) =>
      'Battle $where: ${playerIds.map(player).join(' vs ')}',
    BattleDay(:final day, losses: final lost) =>
      '${e.roadId == null ? at : 'Near $at'}, day $day: ${losses(lost)}',
    BattleEnded(:final winnerId, losses: final lost) =>
      winnerId == null
          ? 'Battle $where over, nobody left: ${losses(lost)}'
          : '${player(winnerId)} won $where: ${losses(lost)}',
    ShellingStarted(
      :final ownerId,
      :final armyName,
      :final targetOwnerId,
      :final targetArmyName,
    ) =>
      "${player(ownerId)}'s $armyName shells "
          '${shelled(targetOwnerId, targetArmyName)}',
    ShellingEnded(
      :final ownerId,
      :final armyName,
      :final targetOwnerId,
      :final targetArmyName,
      :final men,
      :final startedAt,
    ) =>
      "${player(ownerId)}'s $armyName stopped shelling "
          '${shelled(targetOwnerId, targetArmyName)}: '
          '${formatMen(men)} men in ${_lasted(e.time.difference(startedAt))}',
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
    BuildingFinished(
      :final ownerId,
      :final building,
      :final repaired,
      :final level,
    ) =>
      // "built a fortress", "repaired the barracks", "built the farm's
      // level 2".
      !repaired && level > 1
          ? "${player(ownerId)} built the "
                "${buildingNames[building]!.toLowerCase()}'s level $level "
                'in $at'
          : '${player(ownerId)} ${repaired ? 'repaired the' : 'built'} '
                '${repaired || building == Building.barracks ? '' : 'a '}'
                '${buildingNames[building]!.toLowerCase()} in $at',
    // All have a road: between which cities.
    RailwayFinished(:final ownerId, converted: true) =>
      '${player(ownerId)} converted the railway '
          '${_roadCities(map, e.roadId!)} to its gauge',
    RailwayFinished(:final ownerId, :final repaired) =>
      '${player(ownerId)} ${repaired ? 'repaired' : 'finished'} the railway '
          '${_roadCities(map, e.roadId!)}',
    RailwayCut(:final ownerId) =>
      "${player(ownerId)}'s railway ${_roadCities(map, e.roadId!)} was cut "
          'near $at',
    GunTargetReached(:final guns) =>
      '$at has its $guns gun${guns == 1 ? '' : 's'}',
    BuildingsStopped(:final playerId) =>
      "${player(playerId)}'s buildings stopped: upkeep unpaid",
    BuildingsRestarted(:final playerId) =>
      "${player(playerId)}'s buildings work again",
    NationDefeated(:final playerId) => '${player(playerId)} is defeated',
    VictoryNear(:final playerId, :final condition, :final wonAt) =>
      '${player(playerId)} holds ${held(condition)}, and wins on '
          '${formatStoryTime(wonAt)} unless stopped',
    VictoryPrevented(:final playerId, :final condition) =>
      '${player(playerId)} no longer holds ${held(condition)}',
    MatchWon(:final winnerId) =>
      winnerId == null
          ? 'The match is over: nobody is left'
          : '${player(winnerId)} won the match',
    ArmyBroke(:final ownerId, :final armyName, :final retreatToId) =>
      "${player(ownerId)}'s $armyName broke $where, "
          'retreating to ${city(retreatToId)}',
    ArmySurrendered(:final ownerId, :final armyName, :final men) =>
      "${player(ownerId)}'s $armyName surrendered at $at "
          '(${formatMen(men)} men)',
    ArmyDestroyed(:final ownerId, :final armyName) =>
      "${player(ownerId)}'s $armyName was destroyed $where",
    ArmyExhausted(:final ownerId, :final armyName) =>
      "${player(ownerId)}'s $armyName is exhausted $where: "
          'back to a normal march',
  };
}

/// How long something lasted: "5h", "1d 14h", or "under 1h".
String _lasted(Duration d) =>
    d < const Duration(hours: 1) ? 'under 1h' : formatDuration(d);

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
