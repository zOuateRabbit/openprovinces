import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show buildingNames, formatDuration, formatMen;
import 'game_controller.dart';

/// The orders for one of the player's cities, in the side panel: the
/// recruitment switch (with an office), and a row per building it can
/// build or repair, with its cost, time and button.
class CityOrders extends StatelessWidget {
  const CityOrders({super.key, required this.game, required this.provinceId});

  final GameController game;
  final String provinceId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hint = theme.textTheme.bodySmall;
    final state = game.state;
    final province = state.provinces[provinceId]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (province.buildings.contains(Building.recruitmentOffice))
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Recruitment'),
            subtitle: Text(
              province.recruitmentPaused
                  ? 'Paused'
                  : 'Recruits join the garrison',
              style: hint,
            ),
            value: !province.recruitmentPaused,
            onChanged: (on) => game.setSelectedRecruitmentPaused(!on),
          ),
        const SizedBox(height: 8),
        Text('BUILD', style: theme.textTheme.labelSmall),
        for (final b in Building.values)
          if (!province.works(b)) _row(context, b),
      ],
    );
  }

  /// A row for [building]: its name, cost and time, and a Build (or
  /// Repair) button, disabled with the reason as tooltip if it can't be.
  Widget _row(BuildContext context, Building building) {
    final state = game.state;
    final repair = state.provinces[provinceId]!.damaged.contains(building);
    final cost = costOf(state, provinceId, building);
    final problem = buildProblem(state, game.playerId, provinceId, building);
    final costText = [
      for (final MapEntry(key: r, value: amount) in cost.entries)
        '${formatMen(amount.round())} ${r.name}',
      formatDuration(timeOf(state, provinceId, building)),
    ].join(' · ');
    final button = FilledButton.tonal(
      onPressed: problem == null ? () => game.buildInSelected(building) : null,
      child: Text(repair ? 'Repair' : 'Build'),
    );
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(buildingNames[building]!),
      subtitle: Text(costText),
      trailing: problem == null
          ? button
          : Tooltip(message: problem, child: button),
    );
  }
}
