import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/army_details.dart' show formatCountdown, realTime;
import '../map/details.dart' show formatDuration, formatMen;
import '../map/player_colors.dart';
import 'clock_bar.dart' show formatStoryTime;
import 'game_controller.dart';

/// What a nation holds to win by [condition]: "all capitals".
String heldToWin(GameState state, VictoryCondition condition) =>
    switch (condition) {
      VictoryCondition.enemiesDefeated => 'the field alone',
      VictoryCondition.allCapitals => 'all capitals',
      VictoryCondition.provinceShare =>
        '${state.settings.victory.provincePercent} % of the provinces',
      VictoryCondition.pointsShare =>
        '${state.settings.victory.pointsPercent} % of the points',
    };

/// The victory window's title, for [playerId].
String victoryTitle(Victory victory, String playerId) =>
    switch (victory.winnerId) {
      null => 'Nobody won',
      final id when id == playerId => 'Victory',
      _ => 'Defeat',
    };

/// Who won [state]'s match, and how, in one sentence.
String victoryReason(GameState state, Victory victory) {
  final winner = victory.winnerId;
  if (winner == null) return 'The last nations fell together.';
  final name = playerName(state, winner);
  return switch (victory.condition) {
    VictoryCondition.enemiesDefeated =>
      '$name defeated every other nation: no city and no army left.',
    final held => '$name held ${heldToWin(state, held)} for $holdText.',
  };
}

/// [victoryHold] in words.
final holdText = victoryHold == const Duration(days: 1)
    ? 'a story day'
    : formatDuration(victoryHold);

/// What to do after the victory window; closed otherwise, one looks around.
enum AfterVictory { history, home }

/// Shows how [game]'s match, which is over, ended.
Future<AfterVictory?> showVictory(BuildContext context, GameController game) =>
    showDialog<AfterVictory>(
      context: context,
      builder: (_) => VictoryWindow(state: game.state, playerId: game.playerId),
    );

/// Who won, how and when, and what each nation has at the end.
class VictoryWindow extends StatelessWidget {
  const VictoryWindow({super.key, required this.state, required this.playerId});

  final GameState state;
  final String playerId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final victory = state.victory!;
    return AlertDialog(
      icon: Icon(
        victory.winnerId == playerId
            ? Icons.emoji_events
            : Icons.emoji_events_outlined,
        size: 48,
        color: colorOf(state, victory.winnerId),
      ),
      title: Text(victoryTitle(victory, playerId)),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(victoryReason(state, victory)),
              const SizedBox(height: 4),
              Text(
                formatStoryTime(victory.time),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              for (final p in state.players) _nation(theme, p),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(AfterVictory.home),
          child: const Text('Home'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(AfterVictory.history),
          child: const Text('History'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Look around'),
        ),
      ],
    );
  }

  /// "● Westmark        4 cities · 23k men", or "Defeated".
  Widget _nation(ThemeData theme, Player p) {
    final cities = state.provinces.values.where((c) => c.ownerId == p.id);
    var men = 0;
    for (final c in cities) {
      men += troopCount(c.garrison);
    }
    for (final a in state.armies) {
      if (a.ownerId == p.id) men += troopCount(a.units);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(Icons.circle, size: 12, color: colorOf(state, p.id)),
          const SizedBox(width: 8),
          Expanded(child: Text(p.name)),
          Text(
            p.eliminated
                ? 'Defeated'
                : '${cities.length} ${cities.length == 1 ? 'city' : 'cities'}'
                      ' · ${formatMen(men)} men',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

/// The victory drawing near, on a small card at the top of the map:
/// "Westmark wins in 45:00", in real time. Nothing while nobody is about
/// to win.
class VictoryCountdown extends StatelessWidget {
  const VictoryCountdown({super.key, required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) {
    final state = game.state;
    final at = nextVictory(state);
    if (at == null || state.victory != null) return const SizedBox.shrink();
    final claim = state.claims.firstWhere((c) => wonAt(c) == at);
    final left = at.difference(state.gameTime);
    final name = playerName(state, claim.playerId);
    return Tooltip(
      message:
          '$name holds ${heldToWin(state, claim.condition)}: '
          'it wins on ${formatStoryTime(at)} unless stopped',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.emoji_events,
                size: 18,
                color: colorOf(state, claim.playerId),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '$name wins in '
                  '${formatCountdown(realTime(left, game.speed))}',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
