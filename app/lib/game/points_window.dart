import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/player_colors.dart';
import 'game_controller.dart';
import 'victory_window.dart' show heldToWin, holdText;

/// "10.5", or "45": points, with a decimal only if they have one.
String formatPoints(double points) {
  final text = points.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

/// "44.8 %". Rounded down, so that it never shows a share as reached
/// before it is.
String formatShare(double percent) =>
    '${formatPoints((percent * 10 + 1e-6).floor() / 10)} %';

/// The player's share of the points, in the game's bar; a click opens the
/// [PointsWindow].
class PointsButton extends StatelessWidget {
  const PointsButton({super.key, required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: game,
    builder: (context, _) => Tooltip(
      message: 'Your share of the points',
      child: TextButton.icon(
        icon: const Icon(Icons.leaderboard_outlined),
        label: Text('${pointsShare(game.state, game.playerId).floor()} %'),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => PointsWindow(game: game),
        ),
      ),
    ),
  );
}

/// Every nation's points and what gives them, the most first, then those
/// of the neutral cities. It follows the game while open.
class PointsWindow extends StatelessWidget {
  const PointsWindow({super.key, required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Points'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: ListenableBuilder(
          listenable: game,
          builder: (context, _) => _content(context, game.state),
        ),
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
    ],
  );

  Widget _content(BuildContext context, GameState state) {
    final theme = Theme.of(context);
    final nations = [
      for (final p in state.players)
        (id: p.id, name: p.name, points: pointsOf(state, p.id)),
    ]..sort((a, b) => b.points.total.compareTo(a.points.total));
    final neutral = pointsOf(state, null);
    final all = nations.fold(neutral.total, (sum, n) => sum + n.points.total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          state.settings.victory.pointsPercent == null
              ? "In this match, points don't win: they show who is ahead."
              : 'Holding ${heldToWin(state, VictoryCondition.pointsShare)} '
                    'for $holdText wins the match.',
        ),
        const SizedBox(height: 12),
        for (final n in nations)
          _row(theme, colorOf(state, n.id), n.name, n.points, all),
        if (neutral.total > 0)
          _row(theme, neutralColor, 'Neutral cities', neutral, all),
        const SizedBox(height: 12),
        Text(
          'A city gives ${formatPoints(pointsPerCity)} points, a capital '
          '${formatPoints(pointsPerCapital)} more, each level of a building '
          '${formatPoints(pointsPerBuildingLevel)} (none while damaged), '
          'every $menPerPoint men 1 and every $gunsPerPoint guns 1.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  /// "● Westmark              45 points · 44.7 %", then what gives them.
  Widget _row(
    ThemeData theme,
    Color color,
    String name,
    Points points,
    double all,
  ) {
    final parts = [
      ('Cities', points.cities),
      ('capitals', points.capitals),
      ('buildings', points.buildings),
      ('men', points.men),
      ('guns', points.guns),
    ];
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.circle, size: 12, color: color),
      minLeadingWidth: 12,
      title: Text(name, style: theme.textTheme.bodyLarge),
      subtitle: Text(
        [
          for (final (label, value) in parts)
            if (value > 0) '$label ${formatPoints(value)}',
        ].join(' · '),
      ),
      trailing: Text(
        '${formatPoints(points.total)} · '
        '${formatShare(all == 0 ? 0 : points.total * 100 / all)}',
        style: theme.textTheme.bodyLarge,
      ),
    );
  }
}
