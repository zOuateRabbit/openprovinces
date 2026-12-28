import 'package:material_ui/material_ui.dart';

import 'game_controller.dart';

/// Story date, pause/play and speed, for the AppBar.
class ClockBar extends StatelessWidget {
  const ClockBar({super.key, required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: game,
    builder: (context, _) => Row(
      children: [
        Text(formatStoryTime(game.state.gameTime)),
        IconButton(
          icon: Icon(game.paused ? Icons.play_arrow : Icons.pause),
          tooltip: game.paused ? 'Play (Space)' : 'Pause (Space)',
          onPressed: game.togglePause,
        ),
        Tooltip(
          message: 'Speed (keys 1 to 4)',
          child: DropdownButton<int>(
            value: game.speed,
            items: [
              for (final s in GameController.speeds)
                DropdownMenuItem(value: s, child: Text('$s×')),
            ],
            onChanged: (s) => game.speed = s!,
          ),
        ),
        const SizedBox(width: 12),
      ],
    ),
  );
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
