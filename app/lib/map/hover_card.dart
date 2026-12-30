import 'package:engine/engine.dart';
import 'package:flutter/foundation.dart' show listEquals; // not in material_ui
import 'package:material_ui/material_ui.dart';

import '../game/game_controller.dart';
import 'details.dart';

/// What the pointer is on, in a small card floating next to it over the
/// map: fills the map's whole area, draws only the card, and never takes
/// clicks. Nothing while the pointer is on nothing, or on the selection
/// (the side panel shows it already).
class HoverCard extends StatelessWidget {
  const HoverCard({super.key, required this.game, required this.pointer});

  final GameController game;

  /// Where the pointer is, in the map's coordinates; null when it is off
  /// the map.
  final Offset? pointer;

  /// The card's widest.
  static const width = 240.0;

  /// How far from the pointer the card sits.
  static const gap = 16.0;

  /// Whether [hovered] is what is selected already.
  bool _isSelected(Object hovered) => switch (hovered) {
    Army a => a.id == game.selectedArmy?.id,
    MapProvince p => p.id == game.selectedProvince?.id,
    Battle b => b.id == game.selectedBattle?.id,
    List<Army> g => listEquals(
      [for (final a in g) a.id],
      [for (final a in game.selectedGroup) a.id],
    ),
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    final hovered = game.hovered;
    final at = pointer;
    if (hovered == null || at == null || _isSelected(hovered)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return IgnorePointer(
      child: CustomSingleChildLayout(
        delegate: _NextTo(at),
        // Fades in, again for each new thing hovered.
        child: TweenAnimationBuilder<double>(
          key: ValueKey(_identity(hovered)),
          tween: Tween(begin: 0, end: 1),
          duration: fadeIn,
          builder: (context, v, child) => Opacity(opacity: v, child: child),
          child: _card(theme, hovered),
        ),
      ),
    );
  }

  /// How long the card takes to fade in.
  static const fadeIn = Duration(milliseconds: 120);

  /// What stays the same while the same thing is hovered: armies and
  /// battles are new objects every frame, so their ids.
  static Object _identity(Object hovered) => switch (hovered) {
    Army a => a.id,
    Battle b => b.id,
    List<Army> g => g.map((a) => a.id).join('|'),
    final other => other, // a MapProvince or a Road: the map's own objects
  };

  Widget _card(ThemeData theme, Object hovered) => Card(
    elevation: 4,
    margin: EdgeInsets.zero,
    color: theme.colorScheme.surfaceContainerHigh,
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: DefaultTextStyle.merge(
        style: theme.textTheme.bodySmall,
        child: switch (hovered) {
          // A group box: how many, then each army's line.
          List<Army> g => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${g.length} armies · ${formatMen(groupMen(g))}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              for (final a in g)
                Text(
                  '${a.name}: ${formatMen(troopCount(a.units))}'
                  '${a.guns > 0 ? ', ${a.guns} guns' : ''}',
                ),
            ],
          ),
          _ => DetailLines(
            map: game.map,
            state: game.state,
            item: hovered,
            speed: game.speed,
          ),
        },
      ),
    ),
  );
}

/// Places the card below and right of the pointer, flipped to the other
/// side where it would leave the map.
class _NextTo extends SingleChildLayoutDelegate {
  _NextTo(this.pointer);

  final Offset pointer;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(Size(HoverCard.width, constraints.maxHeight))
          .enforce(BoxConstraints.loose(constraints.biggest));

  @override
  Offset getPositionForChild(Size size, Size card) {
    const gap = HoverCard.gap;
    var x = pointer.dx + gap;
    if (x + card.width > size.width) x = pointer.dx - gap - card.width;
    var y = pointer.dy + gap;
    if (y + card.height > size.height) y = pointer.dy - gap - card.height;
    return Offset(
      x.clamp(0, (size.width - card.width).clamp(0, double.infinity)),
      y.clamp(0, (size.height - card.height).clamp(0, double.infinity)),
    );
  }

  @override
  bool shouldRelayout(_NextTo old) => old.pointer != pointer;
}
