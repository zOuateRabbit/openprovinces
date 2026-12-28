import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show formatDuration, formatMen, roadName;
import '../map/player_colors.dart';
import 'clock_bar.dart' show formatStoryTime;
import 'game_controller.dart';
import 'line_chart.dart';

/// Opens battle [number]'s report over the map: a card on the dimmed map;
/// a click beside it, or Esc, closes it.
Future<void> showBattleReport(
  BuildContext context,
  GameController game,
  int number,
) => showDialog<void>(
  context: context,
  builder: (_) => BattleReport(game: game, number: number),
);

/// "Battle of Midvale", or "Battle on the Midvale–Eastholm road".
String battleTitle(GameMap map, Battle battle) {
  final roadId = battle.roadId;
  return roadId == null
      ? 'Battle of ${map.province(battle.provinceId).name}'
      : 'Battle on the ${roadName(map, roadId)} road';
}

/// A battle's report, filling the map but for a margin (a click there
/// closes it): the title, when and how long, then a card per side (men
/// now, at first and lost, and morale) beside a chart of the men each side
/// has over time. A running battle's report follows it live.
class BattleReport extends StatelessWidget {
  const BattleReport({super.key, required this.game, required this.number});

  final GameController game;
  final int number;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: game,
    builder: (context, _) {
      final theme = Theme.of(context);
      final report = battleReport(game.state, number);
      return Dialog(
        // The margin left around it is the map, dimmed: a click closes.
        insetPadding: const EdgeInsets.symmetric(horizontal: 64, vertical: 48),
        child: SizedBox.expand(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: report == null
                ? const Text('This battle is not known.')
                : _content(context, theme, report),
          ),
        ),
      );
    },
  );

  Widget _content(
    BuildContext context,
    ThemeData theme,
    ({
      Battle battle,
      DateTime? endedAt,
      String? winnerId,
      List<BattleHour> rows,
    })
    report,
  ) {
    final state = game.state;
    final battle = report.battle;
    final endedAt = report.endedAt;
    final rows = report.rows;
    final lasted = (endedAt ?? state.gameTime).difference(battle.startedAt);
    final winner = report.winnerId;
    final scheme = theme.colorScheme;

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      battleTitle(game.map, battle),
                      style: theme.textTheme.headlineSmall,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Chip(
                    label: Text(endedAt == null ? 'Fighting' : 'Over'),
                    backgroundColor: endedAt == null
                        ? scheme.errorContainer
                        : scheme.surfaceContainerHighest,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [
                  'Began ${formatStoryTime(battle.startedAt)}',
                  endedAt == null
                      ? '${formatDuration(lasted)} so far'
                      : 'lasted ${formatDuration(lasted)}',
                  if (endedAt != null)
                    winner == null
                        ? 'nobody left standing'
                        : '${_name(winner)} won',
                ].join(' · '),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Close (Esc)',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );

    final sides = [
      for (final s in rows.last.sides)
        _sideCard(theme, s, _startOf(rows, s.playerId), s.playerId == winner),
    ];
    final chart = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('MEN FIGHTING', style: theme.textTheme.labelSmall),
        const SizedBox(height: 8),
        Expanded(
          child: BattleChart(
            rows: rows,
            colorOf: (p) => colorOf(state, p),
            nameOf: _name,
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const SizedBox(height: 24),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 720
                // Wide: the sides at the left, the chart beside them.
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: 300, child: ListView(children: sides)),
                      const SizedBox(width: 24),
                      Expanded(child: chart),
                    ],
                  )
                // Narrow: the sides in a row on top, the chart below.
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        children: [
                          for (final card in sides)
                            SizedBox(width: 280, child: card),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Expanded(child: chart),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  String _name(String playerId) =>
      game.state.players.firstWhere((p) => p.id == playerId).name;

  /// The men [playerId]'s side had when it joined: its first row with men.
  static int _startOf(List<BattleHour> rows, String playerId) {
    for (final r in rows) {
      final s = r.sides.where((s) => s.playerId == playerId).firstOrNull;
      if (s != null && s.men > 0) return s.men;
    }
    return 0;
  }

  /// A side's card: a stripe of its colour, its name (a cup for the
  /// winner), its men now in large, at first and lost, and its morale as
  /// a bar.
  Widget _sideCard(ThemeData theme, BattleSideAt side, int atFirst, bool won) {
    final color = colorOf(game.state, side.playerId);
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Card.outlined(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12, right: 12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 6, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _name(side.playerId),
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (won) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.emoji_events,
                            size: 18,
                            color: Colors.amber.shade700,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      side.men == 0
                          ? 'None left'
                          : '${formatMen(side.men)} men',
                      style: theme.textTheme.headlineSmall,
                    ),
                    Text(
                      'At first ${formatMen(atFirst)} · '
                      'lost ${formatMen(side.lost)}',
                      style: hint,
                    ),
                    if (side.men > 0) ...[
                      const SizedBox(height: 8),
                      Text('Morale ${side.morale.round()}', style: hint),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: (side.morale / 100).clamp(0.0, 1.0),
                        color: color,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The men each side has over a battle's [rows]: a line per side in its
/// colour, time across, men up. Hovering shows the nearest row: the time
/// since the battle began, and each side's men and losses since the row
/// before.
class BattleChart extends StatelessWidget {
  const BattleChart({
    super.key,
    required this.rows,
    required this.colorOf,
    required this.nameOf,
  });

  final List<BattleHour> rows;
  final Color Function(String playerId) colorOf;
  final String Function(String playerId) nameOf;

  @override
  Widget build(BuildContext context) {
    final players = [
      ...{
        for (final r in rows)
          for (final s in r.sides) s.playerId,
      },
    ];
    BattleSideAt? sideAt(int i, String p) =>
        rows[i].sides.where((s) => s.playerId == p).firstOrNull;
    final start = rows.first.time;
    return LineChart(
      times: [for (final r in rows) r.time],
      series: [
        for (final p in players)
          (
            name: nameOf(p),
            color: colorOf(p),
            values: [
              for (var i = 0; i < rows.length; i++)
                sideAt(i, p)?.men.toDouble(),
            ],
          ),
      ],
      valueLabel: (v) => formatMen(v.round()),
      timeLabel: (t) => '+${formatDuration(t.difference(start))}',
      // "Westmark: 8.2k (−312)": its men, and its losses since the row
      // before.
      tipLine: (s, i) {
        final p = players[s];
        final side = sideAt(i, p)!;
        final lost = side.lost - (i > 0 ? sideAt(i - 1, p)?.lost ?? 0 : 0);
        return '${nameOf(p)}: ${formatMen(side.men)}'
            '${lost > 0 ? ' (−${formatMen(lost)})' : ''}';
      },
    );
  }
}
