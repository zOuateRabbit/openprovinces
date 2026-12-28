import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show formatMen;
import '../map/player_colors.dart';
import 'events_list.dart' show formatShortTime;
import 'game_controller.dart';
import 'line_chart.dart';

/// Opens the match's history over the map, like a battle report: a click
/// beside it, or Esc, closes it.
Future<void> showHistory(BuildContext context, GameController game) =>
    showDialog<void>(
      context: context,
      builder: (_) => HistorySheet(game: game),
    );

/// What the History chart shows, per player, at each daily snapshot.
enum HistoryMeasure {
  armyMen('Men in armies'),
  garrisonMen('Men in garrisons'),
  allMen('All men'),
  provinces('Provinces'),
  money('Money'),
  food('Food'),
  materials('Materials');

  const HistoryMeasure(this.label);

  final String label;

  double of(PlayerDay d) => switch (this) {
    armyMen => d.armyMen.toDouble(),
    garrisonMen => d.garrisonMen.toDouble(),
    allMen => (d.armyMen + d.garrisonMen).toDouble(),
    provinces => d.provinces.toDouble(),
    money => d.stock[Resource.money] ?? 0,
    food => d.stock[Resource.food] ?? 0,
    materials => d.stock[Resource.materials] ?? 0,
  };

  /// A value as text: men and stock short ("8.2k"), provinces whole.
  String format(double v) =>
      this == provinces ? '${v.round()}' : formatMen(v.round());
}

/// The match so far, from the daily snapshots: chips to pick a measure,
/// a line per player over the days, and a legend with today's values.
/// It follows the game live.
class HistorySheet extends StatefulWidget {
  const HistorySheet({super.key, required this.game});

  final GameController game;

  @override
  State<HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends State<HistorySheet> {
  var _measure = HistoryMeasure.armyMen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.game,
    builder: (context, _) {
      final theme = Theme.of(context);
      return Dialog(
        // The margin left around it is the map, dimmed: a click closes.
        insetPadding: const EdgeInsets.symmetric(horizontal: 64, vertical: 48),
        child: SizedBox.expand(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _content(theme),
          ),
        ),
      );
    },
  );

  /// The last snapshot's value as text, or "–" if there is none.
  String _latest(List<double?> values) {
    final v = values.lastOrNull;
    return v == null ? '–' : _measure.format(v);
  }

  Widget _content(ThemeData theme) {
    final state = widget.game.state;
    final history = state.history;
    final times = [
      ...{for (final d in history) d.time},
    ];
    // Each player's snapshot at each time (null: none then).
    final byTime = {for (final d in history) (d.playerId, d.time): d};
    final series = [
      for (final p in state.players)
        (
          name: p.name,
          color: colorOf(state, p.id),
          values: [
            for (final t in times)
              if (byTime[(p.id, t)] case final d?) _measure.of(d) else null,
          ],
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('History', style: theme.textTheme.headlineSmall),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Close (Esc)',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        Text(
          'A snapshot each day at midnight.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in HistoryMeasure.values)
              ChoiceChip(
                label: Text(m.label),
                selected: m == _measure,
                onSelected: (_) => setState(() => _measure = m),
              ),
          ],
        ),
        const SizedBox(height: 16),
        // The legend: each player's value at the last snapshot.
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            for (final s in series)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 12, height: 12, color: s.color),
                  const SizedBox(width: 6),
                  Text('${s.name}: ${_latest(s.values)}'),
                ],
              ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: times.isEmpty
              ? const Center(child: Text('No snapshot yet.'))
              : LineChart(
                  times: times,
                  series: series,
                  valueLabel: _measure.format,
                  timeLabel: formatShortTime,
                ),
        ),
      ],
    );
  }
}
