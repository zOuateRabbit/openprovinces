import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game/game_controller.dart';
import 'army_labels.dart';
import 'map_layout.dart';
import 'map_painter.dart';

/// Shows a game in the graph view, filling the space it's given.
/// Hovering an army, a city or a road shows its details in the side panel;
/// clicking selects, and gives orders to the selected army.
class MapView extends StatefulWidget {
  const MapView({super.key, required this.game});

  /// The running game: map, state, selection and orders.
  final GameController game;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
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
    final layout = _layout(size);
    final label = labelAt(_labels.labels, pos, layout.symbolScale);
    if (label != null) return label.isGroup ? label.armies : label.armies.first;
    return layout.provinceAt(pos) ?? layout.roadAt(pos);
  }

  /// The side panel shows what the pointer is on (see GameController.hover).
  void _hover(Size size, Offset pos) => widget.game.hover(_hitAt(size, pos));

  /// The layout now: built at each use, so hit testing follows the current
  /// zoom and pan.
  MapLayout _layout(Size size) =>
      MapLayout.fromMatrix(widget.game.map, size, _transform.value);

  void _tap(Size size, Offset pos) {
    final hit = _hitAt(size, pos);
    if (hit is List<Army>) return widget.game.clickOnGroup(hit);
    final spot = hit is Road ? _layout(size).roadSpotAt(pos) : null;
    widget.game.clickOn(
      army: hit is Army ? hit : null,
      province: hit is MapProvince ? hit : null,
      road: spot?.road,
      km: spot?.km,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final game = widget.game;
      // The hovered armies: their routes are drawn too, lighter.
      final hoveredArmyIds = switch (game.hovered) {
        Army a => {a.id},
        List<Army> group => {for (final a in group) a.id},
        _ => const <String>{},
      };
      return MouseRegion(
        onHover: (e) => _hover(size, e.localPosition),
        onExit: (_) => game.hover(null),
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
                    hoveredArmyIds: hoveredArmyIds,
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
            ],
          ),
        ),
      );
    },
  );
}
