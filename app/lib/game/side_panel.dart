import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart';
import '../map/player_colors.dart' show playerName;
import 'battle_report.dart';
import 'city_orders.dart';
import 'events_list.dart';
import 'game_controller.dart';

/// At the right of the map, in tabs: the selection in full with its
/// orders (while something is selected), the player's armies, and the
/// latest events. Selecting anything shows the first tab. Later: a bottom
/// sheet on phones.
class SidePanel extends StatefulWidget {
  const SidePanel({super.key, required this.game});

  final GameController game;

  /// The panel's width.
  static const width = 280.0;

  @override
  State<SidePanel> createState() => _SidePanelState();
}

class _SidePanelState extends State<SidePanel> with TickerProviderStateMixin {
  GameController get game => widget.game;

  /// The tabs: Selected, Armies, Events while something is selected; only
  /// Armies and Events while nothing is. A new controller each time the
  /// Selected tab comes or goes (its length is fixed).
  late TabController _tabs = _newTabs(withSelected: _hasSelection());

  TabController _newTabs({required bool withSelected, int index = 0}) =>
      TabController(
        length: withSelected ? 3 : 2,
        initialIndex: index,
        vsync: this,
      );

  bool get _showsSelected => _tabs.length == 3;

  /// The Events tab's filter: kept here, so it stays while other tabs are
  /// shown (a tab's widgets go when it is left).
  EventFilter _eventFilter = noEventFilter;

  /// Whether anything is selected.
  bool _hasSelection() => _selectionKey().isNotEmpty;

  /// The selection when the game last changed: a new one shows the first
  /// tab.
  late String _lastSelection; // set in initState: `late x = …` would wait

  /// What is selected, as one string: it changes when the selection does.
  /// Empty when nothing is selected (`?` leaves the missing ids out: a
  /// null would join as "null").
  String _selectionKey() => [
    ?game.selectedArmy?.id,
    ?game.selectedProvince?.id,
    ?game.selectedBattle?.id,
    for (final a in game.selectedGroup) a.id,
  ].join('|');

  void _onGame() {
    final key = _selectionKey();
    if (key == _lastSelection) return;
    _lastSelection = key;
    final has = _hasSelection();
    if (has == _showsSelected) {
      if (has) _tabs.animateTo(0); // a new selection: show it
      return;
    }
    // The Selected tab comes (and opens) or goes (the same other tab
    // stays open).
    final old = _tabs;
    setState(() {
      _tabs = _newTabs(
        withSelected: has,
        index: has ? 0 : (old.index - 1).clamp(0, 1),
      );
    });
    // Released after this frame: the tab bar still holds it until then.
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void initState() {
    super.initState();
    _lastSelection = _selectionKey();
    game.addListener(_onGame);
  }

  @override
  void didUpdateWidget(SidePanel old) {
    super.didUpdateWidget(old);
    if (old.game != game) {
      old.game.removeListener(_onGame);
      game.addListener(_onGame);
    }
  }

  @override
  void dispose() {
    game.removeListener(_onGame);
    _tabs.dispose();
    super.dispose();
  }

  /// Infantry in the garrison of [provinceId].
  int _garrison(String provinceId) =>
      game.state.provinces[provinceId]!.garrison['infantry'] ?? 0;

  /// The guns kept in [provinceId]'s city.
  int _cityGuns(String provinceId) => game.state.provinces[provinceId]!.guns;

  /// "1 gun", "4 guns".
  static String _gunsText(int n) => '$n gun${n == 1 ? '' : 's'}';

  bool _isOurs(String provinceId) =>
      game.state.provinces[provinceId]!.ownerId == game.playerId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ourArmies = game.state.armies
        .where((a) => a.ownerId == game.playerId)
        .toList();

    // Material, not a coloured Container: list rows draw their click
    // highlight on the nearest Material, which a plain colour would hide.
    return Material(
      color: theme.colorScheme.surfaceContainerLow, // a shade off the map
      child: SizedBox(
        width: SidePanel.width,
        child: Column(
          children: [
            TabBar(
              controller: _tabs,
              // Thin, so that "Armies (12)" fits in a third of the panel.
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              tabs: [
                if (_showsSelected) const Tab(text: 'Selected'),
                Tab(text: 'Armies (${ourArmies.length})'),
                const Tab(text: 'Events'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  // A new selection fades in over the old one.
                  if (_showsSelected)
                    _page(
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        // The old and new stacked at the top, not centred.
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.topLeft,
                          children: [
                            // The leaving one takes no clicks.
                            for (final p in previous) IgnorePointer(child: p),
                            ?current,
                          ],
                        ),
                        child: KeyedSubtree(
                          key: ValueKey(_selectionKey()),
                          child: _selection(theme),
                        ),
                      ),
                    ),
                  _page(_armies(theme, ourArmies)),
                  _page(
                    EventsList(
                      game: game,
                      filter: _eventFilter,
                      onFilter: (f) => setState(() => _eventFilter = f),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A tab's content, scrolling if long.
  Widget _page(Widget child) =>
      SingleChildScrollView(padding: const EdgeInsets.all(16), child: child);

  /// The first tab: the selection, then its orders.
  Widget _selection(ThemeData theme) {
    final hint = theme.textTheme.bodySmall;
    final heading = theme.textTheme.labelSmall;
    final army = game.selectedArmy;
    final province = game.selectedProvince;
    final group = game.selectedGroup;
    final Object? item = army ?? province ?? game.selectedBattle;
    final ourArmy = army != null && army.ownerId == game.playerId;
    // Our army standing in one of our cities: it can trade men with it.
    final inOurCity =
        ourArmy && army.roadId == null && _isOurs(army.provinceId);

    return Column(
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
          if (group.first.ownerId != game.playerId)
            for (final a in group) _armyTile(a, selected: false)
          else ...[
            _MergeList(
              game: game,
              group: group,
              tile: (a, tick) => _armyTile(a, selected: false, leading: tick),
            ),
            const SizedBox(height: 8),
            Text(
              'Move to (M), then click a city or a road to send them all '
              'there; or drag their box.',
              style: hint,
            ),
            const SizedBox(height: 8),
            _moveOrders(group, stop: false),
            if (group.any((a) => a.guns > 0)) ...[
              const SizedBox(height: 8),
              _bombardOrder(group, hint),
              const SizedBox(height: 12),
              _fireModes(hint),
            ],
          ],
        ] else if (item == null)
          Text(
            'Click an army to give orders, or a city to see it.',
            style: hint,
          )
        else ...[
          Text('SELECTED', style: heading),
          const SizedBox(height: 8),
          DetailLines(
            map: game.map,
            state: game.state,
            item: item,
            speed: game.speed,
          ),
          if (_battleOfSelection() case final battle?) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => showBattleReport(context, game, battle.number),
              icon: const Icon(Icons.bar_chart),
              label: const Text('Battle report'),
            ),
          ],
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
          CityOrders(
            key: ValueKey('orders-${province.id}'), // a new city: anew
            game: game,
            provinceId: province.id,
          ),
        ],
        if (ourArmy) ...[
          const SizedBox(height: 16),
          Text(
            game.addingStop
                ? 'Click cities or road spots to add stops, in order.'
                : game.choosingMove
                ? 'Click the city or the road spot it should go to.'
                : 'Move to (M), then click a city or a road; or drag it. '
                      'Shift+click adds a stop.',
            style: hint,
          ),
          if (battleOf(game.state, army) != null)
            Text(
              'Leaving the battle costs ${pullOutMorale.round()} morale.',
              style: hint,
            ),
          const SizedBox(height: 8),
          _moveOrders([army], stop: true),
          if (army.guns > 0) ...[
            const SizedBox(height: 8),
            _bombardOrder([army], hint),
            const SizedBox(height: 12),
            _fireModes(hint),
          ],
          if (game.mergeableWith(army) case final others
              when others.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Merge with an army here:', style: hint),
            for (final other in others) ...[
              const SizedBox(height: 4),
              Tooltip(
                message: _mergePreview([army, other]),
                child: OutlinedButton.icon(
                  onPressed: () => game.merge([army, other]),
                  icon: const Icon(Icons.call_merge),
                  label: Text(
                    '${other.name} (${formatMen(troopCount(other.units))})',
                  ),
                ),
              ),
            ],
          ],
        ],
        if (ourArmy &&
            game.canSplit(army) &&
            _SplitPicker.partsOf(troopCount(army.units)) > 1) ...[
          const SizedBox(height: 16),
          Text('Split into two armies; the new one gets:', style: hint),
          _SplitPicker(
            key: ValueKey('split-${army.id}'),
            men: troopCount(army.units),
            guns: army.guns,
            onSplit: game.splitSelected,
          ),
        ],
        if (ourArmy) ...[
          const SizedBox(height: 16),
          _TroopTarget(
            target: army.targetMen,
            men: troopCount(army.units),
            onChanged: game.setSelectedTroopTarget,
          ),
          _GunTarget(
            target: army.targetGuns,
            guns: army.guns,
            onChanged: game.setSelectedArmyGunTarget,
          ),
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
        if (inOurCity && _cityGuns(army.provinceId) > 0) ...[
          const SizedBox(height: 16),
          Text('Take guns from the city:', style: hint),
          _MenPicker(
            key: ValueKey('take-guns-${army.id}'),
            max: _cityGuns(army.provinceId),
            label: 'Take',
            step: 1,
            format: _gunsText,
            onPick: game.takeGunsIntoSelected,
          ),
        ],
        if (inOurCity && army.guns > 0) ...[
          const SizedBox(height: 16),
          Text('Leave guns in the city:', style: hint),
          _MenPicker(
            key: ValueKey('leave-guns-${army.id}'),
            max: army.guns,
            label: 'Leave',
            step: 1,
            format: _gunsText,
            onPick: game.leaveGunsFromSelected,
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
    );
  }

  /// The movement orders of our selected army or group ([armies]): Move to
  /// (on while choosing where it goes), Forced march (on while it is), and
  /// while marching, Stop (if [stop]: a single army) and Add stop.
  Widget _moveOrders(List<Army> armies, {required bool stop}) {
    final marching = armies.any((a) => a.moving);
    final forced = game.selectedForced;
    // Too tired to start one: every army at the floor or below.
    final tired = armies.every((a) => a.morale <= forcedMarchMinMorale);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        game.choosingMove
            ? FilledButton.tonalIcon(
                onPressed: game.toggleChoosingMove,
                icon: const Icon(Icons.close),
                label: const Text('Cancel move'),
              )
            : FilledButton.icon(
                onPressed: game.toggleChoosingMove,
                icon: const Icon(Icons.near_me),
                label: const Text('Move to (M)'),
              ),
        if (armies.length > 1)
          game.choosingGather
              ? FilledButton.tonalIcon(
                  onPressed: game.toggleChoosingGather,
                  icon: const Icon(Icons.close),
                  label: const Text('Cancel gather'),
                )
              : Tooltip(
                  message:
                      'They march to one place and merge there into one army',
                  child: OutlinedButton.icon(
                    onPressed: game.toggleChoosingGather,
                    icon: const Icon(Icons.join_full),
                    label: const Text('Gather (G)'),
                  ),
                ),
        if (marching && stop)
          OutlinedButton.icon(
            onPressed: game.stopSelected,
            icon: const Icon(Icons.stop),
            label: const Text('Stop (S)'),
          ),
        if (marching)
          game.addingStop
              ? FilledButton.tonalIcon(
                  onPressed: game.toggleAddingStop,
                  icon: const Icon(Icons.check),
                  label: const Text('Done adding stops'),
                )
              : OutlinedButton.icon(
                  onPressed: game.toggleAddingStop,
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: const Text('Add stop'),
                ),
        Tooltip(
          message: tired && !forced
              ? 'Too tired: morale must be above '
                    '${forcedMarchMinMorale.round()}'
              : '×$forcedMarchSpeed speed, '
                    '−${forcedMarchMoralePerDay.round()} morale a day of '
                    'marching, until the end of the route',
          child: forced
              ? FilledButton.tonalIcon(
                  onPressed: game.toggleForcedMarch,
                  icon: const Icon(Icons.directions_run),
                  label: const Text('Forced march: on (F)'),
                )
              : OutlinedButton.icon(
                  onPressed: tired ? null : game.toggleForcedMarch,
                  icon: const Icon(Icons.directions_run),
                  label: const Text('Forced march (F)'),
                ),
        ),
      ],
    );
  }

  /// The Bombard order of our selected army or group ([armies], some with
  /// guns): a button that asks to click the target on the map (on while
  /// choosing it), and what they bombard now: "Bombarding Midvale".
  Widget _bombardOrder(List<Army> armies, TextStyle? hint) {
    final targets = {for (final a in armies) ?a.bombard};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        game.choosingBombard
            ? FilledButton.tonalIcon(
                onPressed: game.toggleChoosingBombard,
                icon: const Icon(Icons.close),
                label: const Text('Cancel bombard'),
              )
            : OutlinedButton.icon(
                onPressed: game.toggleChoosingBombard,
                icon: const Icon(Icons.track_changes),
                label: const Text('Bombard'),
              ),
        for (final t in targets)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Bombarding ${game.bombardTargetName(t)}', style: hint),
          ),
      ],
    );
  }

  /// When the guns of our selected army or group fire at enemies within
  /// range: a 3-way switch (none lit for a group whose armies differ).
  Widget _fireModes(TextStyle? hint) {
    final mode = game.selectedFireMode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Guns fire (range ${gunRangeKm.round()} km'
          '${game.map.hasHeights ? ', more from higher ground' : ''}):',
          style: hint,
        ),
        const SizedBox(height: 4),
        SegmentedButton<FireMode>(
          segments: const [
            ButtonSegment(
              value: FireMode.atWill,
              icon: Icon(Icons.gps_fixed),
              tooltip: 'At will: at any enemy within range',
            ),
            ButtonSegment(
              value: FireMode.returnFire,
              icon: Icon(Icons.reply),
              tooltip: 'Return fire: only at armies whose guns fire at it',
            ),
            ButtonSegment(
              value: FireMode.hold,
              icon: Icon(Icons.block),
              tooltip: 'Hold fire: never',
            ),
          ],
          selected: {?mode},
          emptySelectionAllowed: true,
          showSelectedIcon: false,
          onSelectionChanged: (picked) {
            if (picked.isNotEmpty) game.setSelectedFireMode(picked.first);
          },
        ),
      ],
    );
  }

  /// The battle the selection is in: the selected battle, the selected
  /// army's, or the one in the selected city. Null if none.
  Battle? _battleOfSelection() {
    final state = game.state;
    final army = game.selectedArmy;
    final province = game.selectedProvince;
    return game.selectedBattle ??
        (army == null ? null : battleOf(state, army)) ??
        (province == null ? null : battleIn(state, province.id));
  }

  /// The second tab: our armies, by name; click one to select it.
  Widget _armies(ThemeData theme, List<Army> ourArmies) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (ourArmies.isEmpty) Text('None.', style: theme.textTheme.bodySmall),
      for (final a in ourArmies)
        _armyTile(a, selected: a.id == game.selectedArmy?.id),
    ],
  );

  /// A row for [a]: name, men and where it is, after [leading] if there is
  /// one; click it to select it.
  Widget _armyTile(Army a, {required bool selected, Widget? leading}) =>
      ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: leading,
        selected: selected,
        title: Text(a.name),
        subtitle: Text('${formatMen(troopCount(a.units))} · ${_where(a)}'),
        onTap: () => game.selectArmyFromList(a), // and the map looks at it
      );

  String _playerName(String id) => playerName(game.state, id);

  /// "To Eastholm", or where it stands ("In Westmark", "Stopped on the
  /// road", "Fighting on the road near Midvale"...).
  String _where(Army a) {
    // (Another player's Gather orders are not for us to see.)
    final gathers = a.gatherId != null && a.ownerId == game.playerId;
    if (a.moving) {
      final to = 'To ${destinationName(a, game.map)}';
      return gathers ? '$to, to merge' : to;
    }
    final status = armyStatus(game.state, game.map, a);
    return gathers ? '$status, to merge' : status;
  }
}

/// What [armies] would become if merged: "→ 1st Army: 18k men, 24 guns,
/// morale 71".
String _mergePreview(List<Army> armies) {
  final army = mergedArmy(armies);
  return [
    '→ ${army.name}: ${formatMen(troopCount(army.units))} men',
    if (army.guns > 0) army.guns == 1 ? '1 gun' : '${army.guns} guns',
    'morale ${army.morale.round()}',
  ].join(', ');
}

/// The armies of our selected [group], each with a tick, and the Merge
/// button for the ticked ones (all of them while none is ticked), with what
/// they would become, or why they can't merge. The ticks go with the
/// selection.
class _MergeList extends StatefulWidget {
  const _MergeList({
    required this.game,
    required this.group,
    required this.tile,
  });

  final GameController game;
  final List<Army> group;
  final Widget Function(Army army, Widget tick) tile;

  @override
  State<_MergeList> createState() => _MergeListState();
}

class _MergeListState extends State<_MergeList> {
  final _ticked = <String>{};

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final armies = _ticked.isEmpty
        ? widget.group
        : [
            for (final a in widget.group)
              if (_ticked.contains(a.id)) a,
          ];
    final why = whyNotMerge(game.state, game.map, armies);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final a in widget.group)
          widget.tile(
            a,
            Checkbox(
              value: _ticked.contains(a.id),
              semanticLabel: 'Merge ${a.name}',
              onChanged: (on) => setState(
                () => on! ? _ticked.add(a.id) : _ticked.remove(a.id),
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: why == null ? () => game.merge(armies) : null,
          icon: const Icon(Icons.call_merge),
          label: Text(
            _ticked.isEmpty ? 'Merge all' : 'Merge ticked (${_ticked.length})',
          ),
        ),
        Text(
          why ?? _mergePreview(armies),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// An army's troop target: a switch to refill from its owner's garrisons
/// (in the cities it stands in or passes through), and the number of men
/// it refills to, by steps of 1,000.
class _TroopTarget extends StatelessWidget {
  const _TroopTarget({
    required this.target,
    required this.men,
    required this.onChanged,
  });

  final int? target; // null: it doesn't refill
  final int men; // the men it has now
  final void Function(int? men) onChanged;

  static const step = 1000;

  @override
  Widget build(BuildContext context) {
    final target = this.target;
    final hint = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Refill from garrisons'),
          // Turned on: it refills to the men it has now.
          value: target != null,
          onChanged: (on) => onChanged(on ? men : null),
        ),
        if (target != null)
          Row(
            children: [
              Expanded(child: Text('Up to ${formatMen(target)} men')),
              IconButton(
                tooltip: 'Fewer',
                icon: const Icon(Icons.remove),
                onPressed: target > step
                    ? () => onChanged(_snap(target, -1))
                    : null,
              ),
              IconButton(
                tooltip: 'More',
                icon: const Icon(Icons.add),
                onPressed: () => onChanged(_snap(target, 1)),
              ),
            ],
          ),
        if (target != null && men < target)
          Text(
            'Short of ${formatMen(target - men)}: it refills in its '
            'own cities.',
            style: hint,
          ),
      ],
    );
  }

  /// [target] one step up ([direction] 1) or down (-1), on a round
  /// thousand: 10,400 goes to 11,000 or 10,000.
  static int _snap(int target, int direction) {
    final down = (target ~/ step) * step;
    if (direction < 0) return down == target ? target - step : down;
    return down + step;
  }
}

/// An army's gun target: a switch to resupply in its owner's cities (in
/// those it stands in or passes through), and the number of guns it keeps
/// there: it takes the city's up to it, and leaves those above it.
class _GunTarget extends StatelessWidget {
  const _GunTarget({
    required this.target,
    required this.guns,
    required this.onChanged,
  });

  final int? target; // null: it neither takes nor leaves guns
  final int guns; // the guns it has now
  final void Function(int? guns) onChanged;

  @override
  Widget build(BuildContext context) {
    final target = this.target;
    final hint = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Resupply guns in its cities'),
          // Turned on: it keeps the guns it has now.
          value: target != null,
          onChanged: (on) => onChanged(on ? guns : null),
        ),
        if (target != null)
          Row(
            children: [
              Expanded(
                child: Text('Keep ${target == 1 ? '1 gun' : '$target guns'}'),
              ),
              IconButton(
                tooltip: 'Fewer guns',
                icon: const Icon(Icons.remove),
                onPressed: target > 0 ? () => onChanged(target - 1) : null,
              ),
              IconButton(
                tooltip: 'More guns',
                icon: const Icon(Icons.add),
                onPressed: () => onChanged(target + 1),
              ),
            ],
          ),
        if (target != null && guns < target)
          Text(
            'Short of ${target - guns}: it takes them in its own cities.',
            style: hint,
          )
        else if (target != null && guns > target)
          Text(
            '${guns - target} above: it leaves them in its next own city.',
            style: hint,
          ),
      ],
    );
  }
}

/// Splitting an army of [men] and [guns]: a slider for the men the new army
/// gets, one for its guns (if there are any), and the button. The guns
/// follow the men's share until their own slider is moved.
class _SplitPicker extends StatefulWidget {
  const _SplitPicker({
    super.key,
    required this.men,
    required this.guns,
    required this.onSplit,
  });

  final int men;
  final int guns;
  final void Function(int men, int guns) onSplit;

  /// Men by thousands; by hundreds in a small army.
  static int _stepOf(int men) => men > 2000 ? 1000 : 100;

  /// How many steps an army of [men] makes: it can be split if over 1.
  static int partsOf(int men) => (men / _stepOf(men)).ceil();

  @override
  State<_SplitPicker> createState() => _SplitPickerState();
}

class _SplitPickerState extends State<_SplitPicker> {
  double _share = 0.5; // of the men, for the new army
  int? _guns; // null: the men's share of them

  @override
  Widget build(BuildContext context) {
    // Its men can change while the panel is open (it refills).
    final step = _SplitPicker._stepOf(widget.men);
    final most = _SplitPicker.partsOf(widget.men) - 1; // some must stay
    final position = (_share * widget.men / step).round().clamp(1, most);
    final men = position * step;
    final guns = (_guns ?? (widget.guns * men / widget.men).round()).clamp(
      0,
      widget.guns,
    );
    final gunsText = guns == 1 ? '1 gun' : '$guns guns';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (most > 1)
          Slider(
            value: position.toDouble(),
            min: 1,
            max: most.toDouble(),
            divisions: most - 1,
            label: formatMen(men),
            onChanged: (v) =>
                setState(() => _share = v.round() * step / widget.men),
          ),
        if (widget.guns > 0)
          Slider(
            value: guns.toDouble(),
            max: widget.guns.toDouble(),
            divisions: widget.guns,
            label: gunsText,
            onChanged: (v) => setState(() => _guns = v.round()),
          ),
        FilledButton.tonalIcon(
          onPressed: () => widget.onSplit(men, guns),
          icon: const Icon(Icons.call_split),
          label: Text(
            'Split off ${formatMen(men)}${guns > 0 ? ', $gunsText' : ''}',
          ),
        ),
      ],
    );
  }
}

/// A slider for a number of men, in steps of [step] (the last step is
/// [max] itself), and a button that uses it. Also for guns: step 1, and
/// [format] "4 guns".
class _MenPicker extends StatefulWidget {
  const _MenPicker({
    super.key,
    required this.max,
    required this.label,
    required this.onPick,
    this.labelAtMax,
    this.step = 1000,
    this.format = formatMen,
  });

  final int max;
  final String label; // "Raise" -> button "Raise 4k"
  final String? labelAtMax; // e.g. "Disband", when all the men are picked
  final void Function(int men) onPick;
  final int step;
  final String Function(int n) format;

  @override
  State<_MenPicker> createState() => _MenPickerState();
}

class _MenPickerState extends State<_MenPicker> {
  int get _step => widget.step;

  /// Slider positions 1.._steps; position i means i × step, the last one
  /// means all of [max].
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
            label: widget.format(men),
            onChanged: (v) => setState(() => _position = v.round()),
          ),
        FilledButton.tonal(
          onPressed: () => widget.onPick(men),
          child: Text(
            all ? widget.labelAtMax! : '${widget.label} ${widget.format(men)}',
          ),
        ),
      ],
    );
  }
}
