import 'package:engine/engine.dart';
import 'package:flutter/gestures.dart'
    show kDoubleTapTimeout; // not in material_ui
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show buildingNames, formatDuration, formatMen;
import 'building_status.dart';
import 'game_controller.dart';

/// The orders for one of the player's cities, in the side panel: the
/// recruitment switch (with an office); a row of its five buildings as
/// coloured icons (hover: the name; click: its details and orders below;
/// double-click: build it, or queue it); the construction queue; and with
/// a factory (or guns), the guns: in the city, its target, being made.
class CityOrders extends StatefulWidget {
  const CityOrders({super.key, required this.game, required this.provinceId});

  final GameController game;
  final String provinceId;

  @override
  State<CityOrders> createState() => _CityOrdersState();
}

class _CityOrdersState extends State<CityOrders> {
  GameController get game => widget.game;
  String get provinceId => widget.provinceId;

  /// The building clicked, shown below the icons; at first the one being
  /// built, if any.
  late Building? _picked =
      game.state.provinces[provinceId]!.construction?.building;

  /// The last icon clicked, and how long ago: a second click on it soon
  /// after is a double-click.
  Building? _lastTapped;
  final _sinceTap = Stopwatch();

  /// A click on [b]'s icon: picks it, at once. A double-click also orders
  /// it (build, repair, or queue it if the city is busy), when it can be
  /// ordered (see buildProblem).
  void _tapIcon(Building b) {
    final double = b == _lastTapped && _sinceTap.elapsed < kDoubleTapTimeout;
    _lastTapped = double ? null : b; // a third click starts anew
    _sinceTap
      ..reset()
      ..start();
    setState(() => _picked = b);
    if (double) game.buildInSelected(b);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hint = theme.textTheme.bodySmall;
    final province = game.state.provinces[provinceId]!;
    final picked = _picked;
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
        if (stationWork(game.state, game.map, provinceId)
            case final station?) ...[
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Railways'),
            subtitle: Text(stationLine(station), style: hint),
            value: station.work != StationWork.paused,
            onChanged: (on) => game.setSelectedRailwaysPaused(!on),
          ),
          if (station.otherGaugeKm > 0)
            _otherGauge(theme, province, station.otherGaugeKm),
        ],
        if (railLinkLine(game.state, game.map, provinceId) case final line?)
          Row(
            children: [
              Icon(Icons.link, size: 18, color: hint?.color),
              const SizedBox(width: 8),
              Expanded(child: Text(line, style: hint)),
            ],
          ),
        const SizedBox(height: 8),
        Text('BUILDINGS', style: theme.textTheme.labelSmall),
        const SizedBox(height: 8),
        // Spread across; on a narrow panel, on two lines.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            for (final b in Building.values)
              BuildingIcon(
                building: b,
                status: buildingStatus(game.state, provinceId, b),
                level: province.levelOf(b),
                progress: province.construction?.building == b
                    ? constructionProgress(game.state, provinceId)
                    : null,
                picked: b == picked,
                onTap: () => _tapIcon(b),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (picked == null)
          Text('Click a building to see it.', style: hint)
        else
          _details(theme, picked),
        if (province.construction != null || province.queue.isNotEmpty)
          _queue(theme, province),
        if (province.works(Building.factory) ||
            province.guns > 0 ||
            province.makingGun != null ||
            province.targetGuns > 0)
          _guns(theme, province),
      ],
    );
  }

  /// The [km] of track the station reaches that isn't of its owner's gauge:
  /// keep it or convert it, and what that means. Also while the station is
  /// off, to choose before it spends anything.
  Widget _otherGauge(ThemeData theme, ProvinceState province, double km) {
    final hint = theme.textTheme.bodySmall;
    final own = gaugeOf(game.state, province.ownerId!);
    final other = RailGauge.values.firstWhere((g) => g != own);
    final cost = conversionCostText(km);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${km.toStringAsFixed(1)} km of ${other.name} track, '
          'yours is ${own.name}',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 4),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Keep')),
            ButtonSegment(value: true, label: Text('Convert')),
          ],
          selected: {province.convertsTrack},
          showSelectedIcon: false,
          onSelectionChanged: (picked) =>
              game.setSelectedConvertsTrack(picked.single),
        ),
        const SizedBox(height: 4),
        Text(
          province.convertsTrack
              ? 'Made ${own.name}, for $cost.'
              : 'Only repaired: armies change trains where the gauges meet. '
                    'Converting costs $cost.',
          style: hint,
        ),
      ],
    );
  }

  /// The guns: how many the city has, its gun target (− and + set it at
  /// once) with what a gun costs, the gun being made (with its progress),
  /// or why its factory waits.
  Widget _guns(ThemeData theme, ProvinceState province) {
    final state = game.state;
    final hint = theme.textTheme.bodySmall;
    final gun = province.makingGun;
    final factory = province.works(Building.factory);
    final target = province.targetGuns;
    final costText = [
      for (final MapEntry(key: r, value: amount) in gunCost.entries)
        '${formatMen(amount.round())} ${r.name}',
      formatDuration(gunTime(province.levelOf(Building.factory))),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text('GUNS', style: theme.textTheme.labelSmall),
        Text('In the city: ${province.guns}'),
        Text(
          'Select one of your armies in the city to take them.',
          style: hint,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Expanded(child: Text('Keep in the city:')),
            IconButton(
              icon: const Icon(Icons.remove),
              tooltip: 'Fewer guns',
              onPressed: target > 0
                  ? () => game.setSelectedCityGunTarget(target - 1)
                  : null,
            ),
            Text('$target'),
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: 'More guns',
              onPressed: () => game.setSelectedCityGunTarget(target + 1),
            ),
          ],
        ),
        Text(
          factory
              ? 'Its factory makes guns while it has fewer: $costText a gun.'
              : 'Only a working factory makes guns.',
          style: hint,
        ),
        if (gun == null && factory && province.guns < target)
          Text('Waiting for money to start a gun.', style: hint),
        if (gun != null) ...[
          const SizedBox(height: 4),
          Text(
            'Making a gun · '
            '${(gunProgress(state, provinceId)! * 100).floor()} %, '
            '${formatDuration(gun.readyAt.difference(state.gameTime))} left',
          ),
          const SizedBox(height: 4),
          TweenAnimationBuilder<double>(
            tween: Tween(end: gunProgress(state, provinceId)!),
            duration: GameController.slowRefresh,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 6,
              color: statusColors[BuildingStatus.building],
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ],
      ],
    );
  }

  /// [b] in full: its status, and what can be done with it.
  Widget _details(ThemeData theme, Building b) {
    final state = game.state;
    final hint = theme.textTheme.bodySmall;
    final province = state.provinces[provinceId]!;
    final status = buildingStatus(state, provinceId, b);
    final name = buildingNames[b]!;
    final busy = province.construction != null || province.queue.isNotEmpty;
    final level = province.levelOf(b);
    final top = maxLevel[b]!;
    // What a new order of it would do, after those already given.
    final (level: next, :repair) = nextStep(province, b);
    final place = province.queue.indexOf(b); // its first order waiting
    // ", level 2 of 3" for a building with levels.
    final levelNote = top > 1 && level > 0 ? ', level $level of $top' : '';
    final c = province.construction;
    final title = switch (status) {
      BuildingStatus.built => '$name$levelNote: working',
      BuildingStatus.building =>
        c!.repair
            ? '$name$levelNote: repairing'
            : c.level > 1
            ? '$name: building level ${c.level}'
            : '$name: building',
      BuildingStatus.queued =>
        '${_stepName(b, queuedStep(province, place))}: '
            'in the queue (#${place + 1})',
      BuildingStatus.damaged => '$name$levelNote: damaged, does nothing',
      BuildingStatus.unpaid => '$name$levelNote: stopped, upkeep unpaid',
      BuildingStatus.none => '$name: not built',
    };
    // What it gives now, and what the next level would add.
    final terrain = game.map.province(provinceId).terrain;
    final now = province.works(b) ? effectAt(b, level, terrain) : null;
    final orderable = next <= top;
    final effect = orderable && !repair ? effectAt(b, next, terrain) : null;
    final then = effect == null || next == 1 ? effect : 'Level $next: $effect';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        if (now != null) Text('Gives $now'),
        if (status == BuildingStatus.built && level >= top && top > 1)
          Text('At its top level.', style: hint),
        if (status == BuildingStatus.building)
          _construction(province.construction!),
        if (status == BuildingStatus.queued)
          TextButton.icon(
            onPressed: () => game.cancelQueuedInSelected(place),
            icon: const Icon(Icons.close),
            label: Text(_cancelText(province, place)),
          ),
        if (orderable) ...[
          if (then != null) Text(then),
          Text(_costText(b)),
          if (!canPay(state, game.playerId, costOf(state, provinceId, b)))
            Text(
              'Not enough in stock now: it will wait in the queue.',
              style: hint,
            ),
          const SizedBox(height: 4),
          _buildButton(b, busy: busy),
        ],
      ],
    );
  }

  /// What an order of [b] is, for the queue: "Farm", "Farm 2", or "Farm
  /// (repair)".
  static String _stepName(Building b, BuildStep step) => step.repair
      ? '${buildingNames[b]!} (repair)'
      : buildingWithLevel(buildingNames[b]!, b, step.level);

  /// What cancelling the [index]th order of [province]'s queue does: the
  /// higher levels of the same building go with it.
  static String _cancelText(ProvinceState province, int index) =>
      province.queue.skip(index + 1).contains(province.queue[index])
      ? 'Cancel, with its higher levels'
      : 'Cancel';

  /// "5k money · 5k materials · 1d 0h"
  String _costText(Building b) => [
    for (final MapEntry(key: r, value: amount) in costOf(
      game.state,
      provinceId,
      b,
    ).entries)
      '${formatMen(amount.round())} ${r.name}',
    formatDuration(timeOf(game.state, provinceId, b)),
  ].join(' · ');

  /// Build (or Repair, or Build level 2) [b], or queue it if the city is
  /// busy; disabled with the reason as tooltip if it can't be ordered.
  Widget _buildButton(Building b, {required bool busy}) {
    final state = game.state;
    final province = state.provinces[provinceId]!;
    final step = nextStep(province, b);
    final problem = buildProblem(state, game.playerId, provinceId, b);
    final verb = step.repair
        ? 'Repair'
        : step.level == 1
        ? 'Build'
        : 'Build level ${step.level}';
    final button = FilledButton.tonal(
      onPressed: problem == null ? () => game.buildInSelected(b) : null,
      child: Text(busy ? 'Queue: ${verb.toLowerCase()}' : verb),
    );
    return problem == null ? button : Tooltip(message: problem, child: button);
  }

  /// The construction going on: how far, a progress bar, and the buttons
  /// to pay for it to go faster.
  Widget _construction(Construction c) {
    final state = game.state;
    final progress = constructionProgress(state, provinceId)!;
    final left = c.readyAt.difference(state.gameTime);
    Widget rush(Rush r, String label) {
      final problem = rushProblem(state, game.playerId, provinceId, r);
      final cost = formatMen(rushCost(state, provinceId, r).ceil());
      final button = OutlinedButton(
        onPressed: problem == null ? () => game.rushSelected(r) : null,
        child: Text('$label ($cost money)'),
      );
      return problem == null
          ? button
          : Tooltip(message: problem, child: button);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${(progress * 100).floor()} %, ${formatDuration(left)} left'),
          const SizedBox(height: 4),
          // Moves smoothly to each new value (they come once a second).
          TweenAnimationBuilder<double>(
            tween: Tween(end: progress),
            duration: GameController.slowRefresh,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 6,
              color: statusColors[BuildingStatus.building],
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              rush(Rush.speedUp, 'Speed up'),
              rush(Rush.finish, 'Finish now'),
            ],
          ),
        ],
      ),
    );
  }

  /// The queue: what is built now, then what waits, each with a ✕.
  Widget _queue(ThemeData theme, ProvinceState province) {
    final hint = theme.textTheme.bodySmall;
    final now = province.construction;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text('QUEUE', style: theme.textTheme.labelSmall),
        if (now != null)
          Text(
            'Now: ${now.repair ? buildingNames[now.building]! : buildingWithLevel(buildingNames[now.building]!, now.building, now.level)} · '
            '${(constructionProgress(game.state, provinceId)! * 100).floor()} %',
          ),
        if (waitsForMoney(game.state, provinceId))
          Text(
            'Waiting for money to start '
            '${buildingNames[province.queue.first]!.toLowerCase()}.',
            style: hint,
          ),
        for (final (i, b) in province.queue.indexed)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(buildingIcons[b], size: 18),
            title: Text('${i + 1}. ${_stepName(b, queuedStep(province, i))}'),
            trailing: IconButton(
              icon: const Icon(Icons.close),
              tooltip: _cancelText(province, i),
              onPressed: () => game.cancelQueuedInSelected(i),
            ),
            onTap: () => setState(() => _picked = b),
          ),
      ],
    );
  }
}

/// One building as a round icon in its status colour: filled when built,
/// building or damaged, outlined when queued or missing; a ring shows the
/// progress while it is built, and a small number its [level] (for a
/// building with levels, once built). Hover: its name.
class BuildingIcon extends StatelessWidget {
  const BuildingIcon({
    super.key,
    required this.building,
    required this.status,
    required this.onTap,
    this.progress,
    this.picked = false,
    this.level = 0,
  });

  final Building building;
  final BuildingStatus status;
  final double? progress;
  final bool picked;
  final int level; // 0: not built
  final VoidCallback onTap;

  static const size = 40.0;

  @override
  Widget build(BuildContext context) {
    final color = statusColors[status]!;
    final filled =
        status == BuildingStatus.built ||
        status == BuildingStatus.building ||
        status == BuildingStatus.damaged ||
        status == BuildingStatus.unpaid;
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: buildingWithLevel(buildingNames[building]!, building, level),
      child: InkResponse(
        onTap: onTap,
        radius: size / 2 + 4,
        child: SizedBox.square(
          dimension: size + 8,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // The picked one: a ring in the theme's main colour.
              if (picked)
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.primary, width: 2),
                  ),
                ),
              Container(
                width: size - 8,
                height: size - 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: filled ? color : null,
                  border: filled ? null : Border.all(color: color, width: 2),
                ),
                child: Icon(
                  buildingIcons[building],
                  size: 18,
                  color: filled ? Colors.white : color,
                ),
              ),
              if (progress case final p?)
                SizedBox.square(
                  dimension: size - 2,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: p),
                    duration: const Duration(seconds: 1),
                    builder: (context, v, _) => CircularProgressIndicator(
                      value: v,
                      strokeWidth: 3,
                      color: color,
                      backgroundColor: color.withValues(alpha: 0.2),
                    ),
                  ),
                ),
              if (level > 0 && maxLevel[building]! > 1)
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Container(
                    width: 16,
                    height: 16,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.surface,
                      border: Border.all(color: color, width: 1.5),
                    ),
                    child: Text(
                      '$level',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
