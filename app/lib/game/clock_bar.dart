import 'package:material_ui/material_ui.dart';

import '../map/army_details.dart' show realTime;
import 'game_controller.dart';

/// Story date, pause/play and speed, for the AppBar. Online (the server
/// has the clock): the date and the match's speed only. Once the match
/// is over, a button to the victory window ([onVictory]) in place of the
/// pause and the speed.
class ClockBar extends StatelessWidget {
  const ClockBar({super.key, required this.game, required this.onVictory});

  final GameController game;
  final VoidCallback onVictory;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: game,
    builder: (context, _) => Row(
      children: [
        Text(formatStoryTime(game.state.gameTime)),
        if (game.state.victory != null)
          TextButton.icon(
            icon: const Icon(Icons.emoji_events),
            label: const Text('Match over'),
            onPressed: onVictory,
          )
        else if (game.backend.controlsTime) ...[
          IconButton(
            icon: Icon(game.paused ? Icons.play_arrow : Icons.pause),
            tooltip: game.paused ? 'Play (Space)' : 'Pause (Space)',
            onPressed: game.togglePause,
          ),
          Tooltip(
            message:
                '${speedLabel(game.speed)}: ${speedMeaning(game.speed)}\n'
                'Speed (keys 1 to ${GameController.speeds.length})',
            child: DropdownButton<int>(
              value: game.speed.toInt(),
              items: [
                for (final s in GameController.speeds)
                  DropdownMenuItem(value: s, child: Text('$s×')),
              ],
              onChanged: (s) => game.speed = s!,
            ),
          ),
        ] else
          Tooltip(
            message:
                '${speedLabel(game.speed)}: ${speedMeaning(game.speed)}\n'
                "Online: the server keeps the match's time",
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text('Online · ${speedLabel(game.speed)}'),
            ),
          ),
        const SizedBox(width: 12),
      ],
    ),
  );
}

/// "60×", or "1.5×".
String speedLabel(double speed) =>
    '${speed == speed.roundToDouble() ? speed.toInt() : speed}×';

/// What [speed] is in real time: "1 story day every hour", "every 6
/// minutes", or "every real day".
String speedMeaning(double speed) {
  final day = realTime(const Duration(days: 1), speed);
  final seconds = day.inMicroseconds / Duration.microsecondsPerSecond;
  final (amount, unit) = seconds >= 24 * 3600
      ? (seconds / (24 * 3600), 'real day')
      : seconds >= 3600
      ? (seconds / 3600, 'hour')
      : seconds >= 60
      ? (seconds / 60, 'minute')
      : (seconds, 'second');
  final text = amount.toStringAsFixed(1).replaceFirst('.0', '');
  return '1 story day every ${text == '1' ? unit : '$text ${unit}s'}';
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "1 June 1914, 14:05"
String formatStoryTime(DateTime t) =>
    '${t.day} ${_months[t.month - 1]} ${t.year}, '
    '${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}';
