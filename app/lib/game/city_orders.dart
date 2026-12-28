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
/// double-click: build it, or queue it); and the construction queue.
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
        const SizedBox(height: 8),
        Text('BUILDINGS', style: theme.textTheme.labelSmall),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final b in Building.values)
              BuildingIcon(
                building: b,
                status: buildingStatus(game.state, provinceId, b),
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
    final title = switch (status) {
      BuildingStatus.built => '$name: working',
      BuildingStatus.building =>
        '$name: ${province.construction!.repair ? 'repairing' : 'building'}',
      BuildingStatus.queued =>
        '$name: in the queue (#${province.queue.indexOf(b) + 1})',
      BuildingStatus.damaged => '$name: damaged, does nothing',
      BuildingStatus.none => '$name: not built',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        if (status == BuildingStatus.building)
          _construction(province.construction!),
        if (status == BuildingStatus.queued)
          TextButton.icon(
            onPressed: () =>
                game.cancelQueuedInSelected(province.queue.indexOf(b)),
            icon: const Icon(Icons.close),
            label: const Text('Cancel'),
          ),
        if (status == BuildingStatus.none ||
            status == BuildingStatus.damaged) ...[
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

  /// Build (or Repair) [b], or queue it if the city is busy; disabled with
  /// the reason as tooltip if it can't be ordered.
  Widget _buildButton(Building b, {required bool busy}) {
    final state = game.state;
    final repair = state.provinces[provinceId]!.damaged.contains(b);
    final problem = buildProblem(state, game.playerId, provinceId, b);
    final verb = repair ? 'Repair' : 'Build';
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
            'Now: ${buildingNames[now.building]!} · '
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
            title: Text('${i + 1}. ${buildingNames[b]!}'),
            trailing: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Cancel',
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
/// progress while it is built. Hover: its name.
class BuildingIcon extends StatelessWidget {
  const BuildingIcon({
    super.key,
    required this.building,
    required this.status,
    required this.onTap,
    this.progress,
    this.picked = false,
  });

  final Building building;
  final BuildingStatus status;
  final double? progress;
  final bool picked;
  final VoidCallback onTap;

  static const size = 40.0;

  @override
  Widget build(BuildContext context) {
    final color = statusColors[status]!;
    final filled =
        status == BuildingStatus.built ||
        status == BuildingStatus.building ||
        status == BuildingStatus.damaged;
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: buildingNames[building]!,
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
            ],
          ),
        ),
      ),
    );
  }
}
