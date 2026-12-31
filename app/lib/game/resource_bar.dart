import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show formatMen;
import 'game_controller.dart';

/// The player's national stocks, under the map: each resource with its
/// amount and how much it changes per story day ("Food 59.4k +8k/day"),
/// in red when it is falling; hovering one shows where the change comes
/// from. Then the upkeep warnings, in red, while they last.
class ResourceBar extends StatelessWidget {
  const ResourceBar({super.key, required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) {
    final state = game.state;
    final parts = perDayParts(state, game.map, game.playerId);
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
            // Hover: where the change per day comes from.
            Tooltip(
              message: [
                for (final p in parts[r]!)
                  '${p.label} ${formatChange(p.amount)}/day',
              ].join('\n'),
              child: Row(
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
            ),
          for (final warning in upkeepWarnings(state, game.playerId))
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.warning_amber_outlined, size: 18, color: falling),
                const SizedBox(width: 4),
                Text(warning, style: TextStyle(color: falling)),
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
/// what its provinces produce, minus what its armies eat, its buildings
/// (unless unpaid: they take nothing then), its guns, the shells they fire
/// now, and the track its railway stations lay.
Map<Resource, double> netPerDay(GameState state, GameMap map, String playerId) {
  final parts = perDayParts(state, map, playerId);
  return {
    for (final r in Resource.values)
      r: parts[r]!.fold(0.0, (sum, part) => sum + part.amount),
  };
}

/// [netPerDay]'s parts for each resource, for its tooltip: production
/// first, then each cost (negative), those at 0 left out.
Map<Resource, List<({String label, double amount})>> perDayParts(
  GameState state,
  GameMap map,
  String playerId,
) {
  final produced = nationalProductionPerDay(state, map, playerId);
  final unpaid = buildingsUnpaid(state, playerId);
  final buildings = buildingsUpkeepPerDay(state, playerId);
  final railways = railwaysCostPerDay(state, map, playerId);
  final costs = <Resource, List<({String label, double amount})>>{
    Resource.food: [
      (label: 'Armies', amount: -foodUpkeepPerDay(state, playerId)),
    ],
    Resource.money: [
      (label: 'Guns', amount: -gunsUpkeepPerDay(state, playerId)),
    ],
    Resource.materials: [
      (label: 'Shells', amount: -shellsPerDayNow(state, playerId)),
    ],
  };
  return {
    for (final r in Resource.values)
      r: [
        (label: 'Production', amount: produced[r] ?? 0),
        if (!unpaid) (label: 'Buildings', amount: -(buildings[r] ?? 0)),
        ...costs[r]!,
        (label: 'Railways', amount: -(railways[r] ?? 0)),
      ].where((p) => p.label == 'Production' || p.amount != 0).toList(),
  };
}

/// The warnings under the stocks while they last, in red: buildings
/// stopped, guns short of shells. Empty if all is well.
List<String> upkeepWarnings(GameState state, String playerId) => [
  if (buildingsUnpaid(state, playerId)) 'Buildings stopped: upkeep unpaid',
  if (shellShare(state, playerId) case final share? when share < 1)
    'Short of shells: guns fire at ${(share * 100).round()} %',
];

/// How [playerId]'s materials would pay for its guns' shells with
/// [gunners] firing too (their guns that aren't firing yet are added to
/// those firing now): [share], the strength they'd fire at now (1, or less
/// if the stock is already empty); [days], how long the stock lasts, if it
/// would fall (null: it doesn't); [after], the strength once it's empty,
/// what the income left for shells pays.
typedef ShellsOutlook = ({double share, double? days, double after});

/// [ShellsOutlook] when nothing is short.
const ShellsOutlook enoughShells = (share: 1, days: null, after: 1);

/// The [ShellsOutlook] of [playerId] with [gunners] firing too.
ShellsOutlook shellsOutlook(
  GameState state,
  GameMap map,
  String playerId,
  List<Army> gunners,
) {
  final added =
      shellsPerDay *
      gunners
          .where(
            (a) =>
                !state.barrages.any((b) => b.armyId == a.id) &&
                battleOf(state, a) == null,
          )
          .fold(0, (n, a) => n + a.guns);
  final used = shellsPerDayNow(state, playerId) + added;
  // Railway work stops before the stock runs out: it doesn't take shells.
  final net =
      netPerDay(state, map, playerId)[Resource.materials]! +
      railwaysCostPerDay(state, map, playerId)[Resource.materials]! -
      added;
  if (used <= 0 || net >= 0) return enoughShells;
  final after = ((net + used) / used).clamp(0.0, 1.0);
  final stock = state.stockOf(playerId, Resource.materials);
  return stock <= 0
      ? (share: after, days: 0, after: after)
      : (share: 1, days: stock / -net, after: after);
}

/// [outlook] in words for a guns note: "shells for ~3 days, then 40 %",
/// "no shells: 40 %", or "" if there are enough.
String shellsNote(ShellsOutlook outlook) {
  final days = outlook.days;
  if (days == null) return '';
  final after = '${(outlook.after * 100).round()} %';
  if (days <= 0) return 'no shells: $after';
  final left = days < 1
      ? 'under a day'
      : '~${days.round()} day${days.round() == 1 ? '' : 's'}';
  return 'shells for $left, then $after';
}

/// A resource amount, short like men: "850", "59.4k".
String formatAmount(double amount) => formatMen(amount.floor());

/// A change per day with its sign: "+8k", "-1.2k", "+0".
String formatChange(double change) {
  final text = formatMen(change.abs().round());
  return change < 0 ? '-$text' : '+$text';
}
