import 'package:engine/engine.dart';
import 'package:flutter/foundation.dart' show listEquals; // not in material_ui
import 'package:material_ui/material_ui.dart';

import '../map/details.dart';
import 'city_orders.dart';
import 'events_list.dart';
import 'game_controller.dart';

/// The selection in full, with its orders, and the list of the player's
/// armies, at the right of the map. Later: the events list, and a bottom
/// sheet on phones.
class SidePanel extends StatelessWidget {
  const SidePanel({super.key, required this.game});

  final GameController game;

  /// Infantry in the garrison of [provinceId].
  int _garrison(String provinceId) =>
      game.state.provinces[provinceId]!.garrison['infantry'] ?? 0;

  bool _isOurs(String provinceId) =>
      game.state.provinces[provinceId]!.ownerId == game.playerId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hint = theme.textTheme.bodySmall;
    final heading = theme.textTheme.labelSmall;
    final army = game.selectedArmy;
    final province = game.selectedProvince;
    final group = game.selectedGroup;
    final Object? item = army ?? province ?? game.selectedBattle;
    final hovered = game.hovered;
    // Hovering what is already selected shows the selection as usual.
    final hovering =
        hovered != null &&
        !switch (hovered) {
          Army a => a.id == army?.id,
          MapProvince p => p.id == province?.id,
          List<Army> g => listEquals(
            [for (final a in g) a.id],
            [for (final a in group) a.id],
          ),
          _ => false,
        };
    final ourArmy = army != null && army.ownerId == game.playerId;
    // Our army standing in one of our cities: it can trade men with it.
    final inOurCity =
        ourArmy && army.roadId == null && _isOurs(army.provinceId);
    final ourArmies = game.state.armies
        .where((a) => a.ownerId == game.playerId)
        .toList();

    // Material, not a coloured Container: list rows draw their click
    // highlight on the nearest Material, which a plain colour would hide.
    return Material(
      color: theme.colorScheme.surfaceContainerLow, // a shade off the map
      child: SizedBox(
        width: 280,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 0. What the pointer is on, over the selection (which comes
              //    back when the pointer leaves it).
              if (hovering)
                _HoverBox(
                  child: DetailLines(
                    map: game.map,
                    state: game.state,
                    item: hovered, // known non-null: `hovering` checks it
                  ),
                ),
              // Hidden, not removed, while hovering: sliders keep their
              // position.
              Visibility(
                visible: !hovering,
                maintainState: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. The selection.
                    if (group.isNotEmpty) ...[
                      // A group box: pick one of its armies.
                      Text('SELECTED', style: heading),
                      const SizedBox(height: 8),
                      Text(
                        '${group.length} armies · ${formatMen(groupMen(group))}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text('Owner: ${_playerName(group.first.ownerId)}'),
                      const SizedBox(height: 8),
                      Text('Click one to select it:', style: hint),
                      for (final a in group) _armyTile(a, selected: false),
                      if (group.first.ownerId == game.playerId) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Click a city or a road to send them all there, '
                          'or drag their box.',
                          style: hint,
                        ),
                      ],
                    ] else if (item == null)
                      Text(
                        'Click an army to give orders, or a city to see it.',
                        style: hint,
                      )
                    else ...[
                      Text('SELECTED', style: heading),
                      const SizedBox(height: 8),
                      DetailLines(map: game.map, state: game.state, item: item),
                    ],

                    // 2. Its orders.
                    if (province != null &&
                        _isOurs(province.id) &&
                        _garrison(province.id) > 0) ...[
                      const SizedBox(height: 16),
                      Text('Raise an army from the garrison:', style: hint),
                      _MenPicker(
                        key: ValueKey('raise-${province.id}'),
                        max: _garrison(province.id),
                        label: 'Raise',
                        onPick: game.raiseArmyFromSelected,
                      ),
                    ],
                    if (province != null && _isOurs(province.id)) ...[
                      const SizedBox(height: 16),
                      CityOrders(game: game, provinceId: province.id),
                    ],
                    if (ourArmy) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Click a city or a road to send it there, or drag it.',
                        style: hint,
                      ),
                      if (battleOf(game.state, army) != null)
                        Text(
                          'Leaving the battle costs ${pullOutMorale.round()} '
                          'morale.',
                          style: hint,
                        ),
                      if (army.moving) ...[
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: game.stopSelected,
                          icon: const Icon(Icons.stop),
                          label: const Text('Stop'),
                        ),
                      ],
                    ],
                    if (inOurCity && _garrison(army.provinceId) > 0) ...[
                      const SizedBox(height: 16),
                      Text('Reinforce from the garrison:', style: hint),
                      _MenPicker(
                        key: ValueKey('reinforce-${army.id}'),
                        max: _garrison(army.provinceId),
                        label: 'Reinforce',
                        onPick: game.reinforceSelected,
                      ),
                    ],
                    if (inOurCity) ...[
                      const SizedBox(height: 16),
                      Text('Leave men in the garrison:', style: hint),
                      _MenPicker(
                        key: ValueKey('leave-${army.id}'),
                        max: troopCount(army.units),
                        label: 'Leave',
                        labelAtMax: 'Disband',
                        onPick: game.leaveGarrisonFromSelected,
                      ),
                    ],
                  ],
                ),
              ),

              // 3. Our armies, by name: click one to select it.
              const Divider(height: 32),
              Text('YOUR ARMIES', style: heading),
              if (ourArmies.isEmpty) Text('None.', style: hint),
              for (final a in ourArmies)
                _armyTile(a, selected: a.id == army?.id),

              // 4. What happened lately: click one to see its city.
              const Divider(height: 32),
              Text('EVENTS', style: heading),
              EventsList(game: game),
            ],
          ),
        ),
      ),
    );
  }

  /// A row for [a]: name, men and where it is; click it to select it.
  Widget _armyTile(Army a, {required bool selected}) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    selected: selected,
    title: Text(a.name),
    subtitle: Text('${formatMen(troopCount(a.units))} · ${_where(a)}'),
    onTap: () => game.clickOn(army: a),
  );

  String _playerName(String id) =>
      game.state.players.firstWhere((p) => p.id == id).name;

  /// "To Eastholm", or where it stands ("In Westmark", "Stopped on the
  /// road", "Fighting on the road near Midvale"...).
  String _where(Army a) {
    if (a.moving) {
      return 'To ${destinationName(a, game.map)}';
    }
    return armyStatus(game.state, game.map, a);
  }
}

/// What the pointer is on: a "HOVER" heading and its details, on a tinted
/// background, so it reads as temporary.
class _HoverBox extends StatelessWidget {
  const _HoverBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('HOVER', style: theme.textTheme.labelSmall),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// A slider for a number of men, in steps of 1,000 (the last step is
/// [max] itself), and a button that uses it.
class _MenPicker extends StatefulWidget {
  const _MenPicker({
    super.key,
    required this.max,
    required this.label,
    required this.onPick,
    this.labelAtMax,
  });

  final int max;
  final String label; // "Raise" -> button "Raise 4k"
  final String? labelAtMax; // e.g. "Disband", when all the men are picked
  final void Function(int men) onPick;

  @override
  State<_MenPicker> createState() => _MenPickerState();
}

class _MenPickerState extends State<_MenPicker> {
  static const _step = 1000;

  /// Slider positions 1.._steps; position i means i × 1,000 men, the last
  /// one means all of [max].
  int get _steps => (widget.max / _step).ceil();

  late int _position = (_steps / 2).ceil(); // start at about half

  @override
  Widget build(BuildContext context) {
    // max can change while the panel is open (the garrison recruits).
    final position = _position.clamp(1, _steps);
    final men = position >= _steps ? widget.max : position * _step;
    final all = men == widget.max && widget.labelAtMax != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_steps > 1)
          Slider(
            value: position.toDouble(),
            min: 1,
            max: _steps.toDouble(),
            divisions: _steps - 1,
            label: formatMen(men),
            onChanged: (v) => setState(() => _position = v.round()),
          ),
        FilledButton.tonal(
          onPressed: () => widget.onPick(men),
          child: Text(
            all ? widget.labelAtMax! : '${widget.label} ${formatMen(men)}',
          ),
        ),
      ],
    );
  }
}
