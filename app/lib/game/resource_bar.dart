import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show formatMen;
import 'game_controller.dart';

/// The player's national stocks, under the map: each resource with its
/// amount and how much it changes per story day ("Food 59.4k +8k/day"),
/// in red when it is falling.
class ResourceBar extends StatelessWidget {
  const ResourceBar({super.key, required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) {
    final state = game.state;
    final net = netPerDay(state, game.map, game.playerId);
    final falling = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      // A Wrap: on a narrow screen the resources go on several lines.
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          for (final r in Resource.values)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_icons[r], size: 18),
                const SizedBox(width: 4),
                // The amount counts to its new value over the time until
                // the next refresh, so it moves smoothly, not in jumps.
                TweenAnimationBuilder<double>(
                  tween: Tween(end: state.stockOf(game.playerId, r)),
                  duration: GameController.slowRefresh,
                  builder: (context, amount, _) => Text(
                    '${_names[r]} ${formatAmount(amount)} '
                    '${formatChange(net[r]!)}/day',
                    style: net[r]! < 0 ? TextStyle(color: falling) : null,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

const _names = {
  Resource.money: 'Money',
  Resource.food: 'Food',
  Resource.materials: 'Materials',
};

const _icons = {
  Resource.money: Icons.payments_outlined,
  Resource.food: Icons.bakery_dining_outlined,
  Resource.materials: Icons.construction_outlined,
};

/// How much [playerId]'s stock of each resource changes per story day:
/// what its provinces produce, minus what its armies eat.
Map<Resource, double> netPerDay(GameState state, GameMap map, String playerId) {
  final net = nationalProductionPerDay(state, map, playerId);
  net[Resource.food] = net[Resource.food]! - foodUpkeepPerDay(state, playerId);
  return net;
}

/// A resource amount, short like men: "850", "59.4k".
String formatAmount(double amount) => formatMen(amount.floor());

/// A change per day with its sign: "+8k", "-1.2k", "+0".
String formatChange(double change) {
  final text = formatMen(change.abs().round());
  return change < 0 ? '-$text' : '+$text';
}
