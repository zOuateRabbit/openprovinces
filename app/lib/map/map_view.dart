import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game/game_controller.dart';
import 'army_labels.dart';
import 'details.dart';
import 'map_layout.dart';
import 'map_painter.dart';

/// Shows a game in the graph view, filling the space it's given.
/// Hovering an army, a city or a road shows a card with its details;
/// clicking selects, and gives orders to the selected army.
class MapView extends StatefulWidget {
  const MapView({super.key, required this.game});

  /// The running game: map, state, selection and orders.
  final GameController game;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  /// What the pointer is on: an Army, a MapProvince, a Road, or null.
  Object? _hovered;

  /// Where the pointer is, in pixels: the card is placed next to it.
  Offset _pointer = Offset.zero;

  /// Zoom and pan: InteractiveViewer writes them, the painter reads them.
  final _transform = TransformationController();

  /// Where army boxes were last frame, and the labels on screen: the
  /// painter writes it, clicks and hovering read it.
  final _labels = LabelMemory();

  @override
  void dispose() {
    _transform.dispose(); // controllers must be released
    super.dispose();
  }

  /// What is under [pos]: an Army, a group box's `List<Army>`, a
  /// MapProvince, a Road, or null. Armies first: their boxes are drawn on top.
  Object? _hitAt(Size size, Offset pos) {
    // Built now, so hit testing uses the current zoom and pan.
    final layout = MapLayout.fromMatrix(
      widget.game.map,
      size,
      _transform.value,
    );
    final label = labelAt(_labels.labels, pos, layout.symbolScale);
    if (label != null) return label.isGroup ? label.armies : label.armies.first;
    return layout.provinceAt(pos) ?? layout.roadAt(pos);
  }

  void _hover(Size size, Offset pos) {
    final hit = _hitAt(size, pos);
    if (hit == null && _hovered == null) return; // nothing changes
    setState(() {
      _hovered = hit;
      _pointer = pos;
    });
  }

  void _tap(Size size, Offset pos) {
    final hit = _hitAt(size, pos);
    if (hit is List<Army>) return widget.game.clickOnGroup(hit);
    widget.game.clickOn(
      army: hit is Army ? hit : null,
      province: hit is MapProvince ? hit : null,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final game = widget.game;
      // Keep the card on screen: in the right half, put it left of the
      // pointer; in the bottom half, above it.
      final onRight = _pointer.dx > size.width / 2;
      final onBottom = _pointer.dy > size.height / 2;
      return MouseRegion(
        onHover: (e) => _hover(size, e.localPosition),
        onExit: (_) => setState(() => _hovered = null),
        child: GestureDetector(
          onTapUp: (e) => _tap(size, e.localPosition),
          child: Stack(
            children: [
              SizedBox.expand(
                child: CustomPaint(
                  painter: MapPainter(
                    game.map,
                    game.state,
                    _transform,
                    selectedArmyId: game.selectedArmy?.id,
                    selectedProvinceId: game.selectedProvince?.id,
                    selectedGroupIds: {
                      for (final a in game.selectedGroup) a.id,
                    },
                    playerId: game.playerId,
                    memory: _labels,
                  ),
                ),
              ),
              // Draws nothing: it only turns wheel, pinch and drag into the
              // zoom/pan matrix inside _transform.
              InteractiveViewer(
                transformationController: _transform,
                minScale: 1,
                maxScale: 8,
                child: SizedBox.fromSize(size: size),
              ),
              if (_hovered != null)
                Positioned(
                  left: onRight ? null : _pointer.dx + 12,
                  right: onRight ? size.width - _pointer.dx + 12 : null,
                  top: onBottom ? null : _pointer.dy + 12,
                  bottom: onBottom ? size.height - _pointer.dy + 12 : null,
                  // The card must not catch the mouse, or it would "exit"
                  // the map and flicker.
                  child: IgnorePointer(
                    child: _InfoCard(
                      map: game.map,
                      state: game.state,
                      item: _hovered!,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// The hover card: the details of an army, a province or a road.
class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.map, required this.state, required this.item});

  final GameMap map;
  final GameState state;
  final Object item;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: DetailLines(map: map, state: state, item: item),
    ),
  );
}
