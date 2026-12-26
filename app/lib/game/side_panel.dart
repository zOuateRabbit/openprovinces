import 'package:material_ui/material_ui.dart';

import '../map/details.dart';
import 'game_controller.dart';

/// The selection in full, at the right of the map. Later: the events list
/// under it, and a bottom sheet on phones.
class SidePanel extends StatelessWidget {
  const SidePanel({super.key, required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final army = game.selectedArmy;
    final Object? item = army ?? game.selectedProvince;
    final ours = army != null && army.ownerId == game.playerId;
    final hint = theme.textTheme.bodySmall;

    return Container(
      width: 280,
      color: theme.colorScheme.surfaceContainerLow, // a shade off the map
      padding: const EdgeInsets.all(16),
      child: item == null
          ? Text(
              'Click an army to give orders, or a city to see it.',
              style: hint,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SELECTED', style: theme.textTheme.labelSmall),
                const SizedBox(height: 8),
                DetailLines(map: game.map, state: game.state, item: item),
                if (ours) ...[
                  const SizedBox(height: 16),
                  Text('Click a city to send it there.', style: hint),
                  if (army.moving) ...[
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: game.stopSelected,
                      icon: const Icon(Icons.stop),
                      label: const Text('Stop'),
                    ),
                  ],
                ],
              ],
            ),
    );
  }
}
