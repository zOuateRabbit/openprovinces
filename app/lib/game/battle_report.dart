import 'dart:math' as math;

import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show formatDuration, formatMen, roadName;
import '../map/player_colors.dart';
import 'clock_bar.dart' show formatStoryTime;
import 'game_controller.dart';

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
class BattleChart extends StatefulWidget {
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
  State<BattleChart> createState() => _BattleChartState();
}

class _BattleChartState extends State<BattleChart> {
  int? _hovered; // the row under the pointer

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        final chart = _ChartPainter(
          rows: widget.rows,
          colorOf: widget.colorOf,
          hovered: _hovered,
          ink: theme.colorScheme.onSurface,
          labelStyle: theme.textTheme.bodySmall!,
        );
        final hovered = _hovered;
        return MouseRegion(
          onHover: (e) => setState(
            () => _hovered = chart.nearestRow(size, e.localPosition.dx),
          ),
          onExit: (_) => setState(() => _hovered = null),
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: chart)),
              if (hovered != null)
                Positioned(
                  // Beside the hovered row, on the side with more room.
                  left: chart.xOf(size, hovered) < size.width / 2
                      ? chart.xOf(size, hovered) + 8
                      : null,
                  right: chart.xOf(size, hovered) >= size.width / 2
                      ? size.width - chart.xOf(size, hovered) + 8
                      : null,
                  top: 0,
                  child: _tip(theme, hovered),
                ),
            ],
          ),
        );
      },
    );
  }

  /// The hovered row: "+5h", then "Westmark: 8.2k (−312)" per side.
  Widget _tip(ThemeData theme, int i) {
    final rows = widget.rows;
    final row = rows[i];
    final before = i > 0 ? rows[i - 1] : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '+${formatDuration(row.time.difference(rows.first.time))}',
              style: theme.textTheme.labelMedium,
            ),
            for (final s in row.sides)
              Text(
                '${widget.nameOf(s.playerId)}: ${formatMen(s.men)}'
                '${_lostSince(before, s)}',
                style: TextStyle(color: widget.colorOf(s.playerId)),
              ),
          ],
        ),
      ),
    );
  }

  /// " (−312)": the men [side] lost since [before]; "" if none.
  String _lostSince(BattleHour? before, BattleSideAt side) {
    final was = before?.sides
        .where((s) => s.playerId == side.playerId)
        .firstOrNull;
    final lost = side.lost - (was?.lost ?? 0);
    return lost > 0 ? ' (−${formatMen(lost)})' : '';
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.rows,
    required this.colorOf,
    required this.hovered,
    required this.ink,
    required this.labelStyle,
  });

  final List<BattleHour> rows;
  final Color Function(String playerId) colorOf;
  final int? hovered;
  final Color ink;
  final TextStyle labelStyle;

  /// Room for the labels: men at the left, time at the bottom.
  static const _left = 40.0;
  static const _bottom = 20.0;

  DateTime get _start => rows.first.time;

  /// The time the chart spans, in microseconds: at least an hour.
  int get _span => math.max(
    rows.last.time.difference(_start).inMicroseconds,
    const Duration(hours: 1).inMicroseconds,
  );

  int get _maxMen => math.max(
    1,
    rows.fold(0, (m, r) => r.sides.fold(m, (m, s) => math.max(m, s.men))),
  );

  double xOf(Size size, int i) =>
      _left +
      (size.width - _left) *
          rows[i].time.difference(_start).inMicroseconds /
          _span;

  double _yOf(Size size, int men) =>
      (size.height - _bottom) * (1 - men / _maxMen);

  /// The row whose time is nearest [x].
  int nearestRow(Size size, double x) {
    var best = 0;
    for (var i = 1; i < rows.length; i++) {
      if ((xOf(size, i) - x).abs() < (xOf(size, best) - x).abs()) best = i;
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final axis = Paint()
      ..color = ink.withValues(alpha: 0.3)
      ..strokeWidth = 1;
    final bottom = size.height - _bottom;
    canvas.drawLine(Offset(_left, 0), Offset(_left, bottom), axis);
    canvas.drawLine(Offset(_left, bottom), Offset(size.width, bottom), axis);

    // Labels: the most men and 0 at the left, the start and end times.
    _label(canvas, formatMen(_maxMen), const Offset(0, 0));
    _label(canvas, '0', Offset(0, bottom - 14));
    _label(canvas, '0h', Offset(_left, bottom + 4));
    final end = '+${formatDuration(rows.last.time.difference(_start))}';
    _label(canvas, end, Offset(size.width, bottom + 4), alignRight: true);

    // A line per side.
    final players = {
      for (final r in rows)
        for (final s in r.sides) s.playerId,
    };
    for (final p in players) {
      final line = Path();
      var started = false;
      for (var i = 0; i < rows.length; i++) {
        final side = rows[i].sides.where((s) => s.playerId == p).firstOrNull;
        if (side == null) continue; // not in the battle yet
        final point = Offset(xOf(size, i), _yOf(size, side.men));
        started
            ? line.lineTo(point.dx, point.dy)
            : line.moveTo(point.dx, point.dy);
        started = true;
      }
      canvas.drawPath(
        line,
        Paint()
          ..color = colorOf(p)
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
    }

    // The hovered row: a thin line across.
    final h = hovered;
    if (h != null) {
      final x = xOf(size, h);
      canvas.drawLine(Offset(x, 0), Offset(x, bottom), axis);
    }
  }

  void _label(
    Canvas canvas,
    String text,
    Offset at, {
    bool alignRight = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, alignRight ? at - Offset(painter.width, 0) : at);
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.rows != rows || old.hovered != hovered || old.ink != ink;
}
