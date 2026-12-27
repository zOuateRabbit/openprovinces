import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game/game_controller.dart';
import 'army_drag.dart';
import 'army_labels.dart';
import 'details.dart' show destinationName, formatDuration;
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

  /// What is under [pos]: an Army, a group box's `List<Army>`, a road
  /// Battle (its swords), a MapProvince, a Road, or null. Armies first:
  /// their boxes are drawn on top.
  Object? _hitAt(Size size, Offset pos) {
    final layout = _layout(size);
    final label = labelAt(_labels.labels, pos, layout.symbolScale);
    if (label != null) return label.isGroup ? label.armies : label.armies.first;
    for (final b in widget.game.state.battles) {
      if (b.roadId != null && roadSwordsRect(layout, b).contains(pos)) return b;
    }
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
    if (hit is Battle) return widget.game.clickOnBattle(hit);
    final spot = hit is Road ? _layout(size).roadSpotAt(pos) : null;
    widget.game.clickOn(
      army: hit is Army ? hit : null,
      province: hit is MapProvince ? hit : null,
      road: spot?.road,
      km: spot?.km,
    );
  }

  /// The armies being dragged (one, or a group box's), and where the
  /// pointer is: null when none.
  ({List<String> armyIds, Offset pointer})? _drag;

  /// Whether the mouse is over armies it could drag: a grab cursor.
  bool _overOwnArmy = false;

  /// The player's armies under [pos], to drag: a box (one army, or a
  /// group's), or the dot of one on a road. Null if none.
  List<Army>? _ownArmiesAt(Size size, Offset pos) {
    final game = widget.game;
    final s = _layout(size).symbolScale;
    final label = labelAt(_labels.labels, pos, s);
    if (label != null) {
      return label.ownerId == game.playerId ? label.armies : null;
    }
    for (final l in _labels.labels) {
      if (l.isGroup || l.ownerId != game.playerId) continue;
      if (l.armies.single.roadId == null) continue; // in a city: no dot
      if ((l.anchor - pos).distance <= l.anchorRadius + 6) return l.armies;
    }
    return null;
  }

  /// Where a drop at [pos] sends armies: a city, or a spot on a road.
  ({MapProvince? province, RoadSpot? spot}) _dropAt(Size size, Offset pos) {
    final layout = _layout(size);
    final province = layout.provinceAt(pos);
    return (
      province: province,
      spot: province == null ? layout.roadSpotAt(pos) : null,
    );
  }

  /// Dragged [armies] let go at [pos]: a click if they never moved, else a
  /// drop (nothing happens if there is no order there).
  void _dragEnd(
    Size size,
    List<Army> armies,
    Offset pos, {
    required bool moved,
  }) {
    setState(() => _drag = null);
    if (!moved) return _tap(size, pos);
    final (:province, :spot) = _dropAt(size, pos);
    widget.game.dropArmies(
      armies,
      province: province,
      road: spot?.road,
      km: spot?.km,
    );
  }

  /// What the painter shows of the drag: the routes a drop here would give
  /// the armies, and where they go and how long the slowest takes.
  DragPreview? _preview(Size size) {
    final drag = _drag;
    if (drag == null) return null;
    final game = widget.game;
    final armies = [
      for (final a in game.state.armies)
        if (drag.armyIds.contains(a.id)) a,
    ];
    final (:province, :spot) = _dropAt(size, drag.pointer);
    final planned = [
      for (final a in game.plannedMoves(
        armies,
        province: province,
        road: spot?.road,
        km: spot?.km,
      ))
        if (a.moving) a,
    ];
    if (planned.isEmpty) {
      return (armies: const [], pointer: drag.pointer, note: null);
    }
    final days = planned
        .map((a) => daysToArrive(a, game.map))
        .reduce((a, b) => a > b ? a : b);
    final time = Duration(
      microseconds: (days * Duration.microsecondsPerDay).round(),
    );
    final where = 'To ${destinationName(planned.first, game.map)}';
    return (
      armies: planned,
      pointer: drag.pointer,
      note: [
        if (armies.length > 1) '${armies.length} armies',
        where,
        formatDuration(time),
      ].join(' · '),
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
        cursor: _drag != null
            ? SystemMouseCursors.grabbing
            : _overOwnArmy
            ? SystemMouseCursors.grab
            : MouseCursor.defer,
        onHover: (e) {
          _hover(size, e.localPosition);
          final over = _ownArmiesAt(size, e.localPosition) != null;
          if (over != _overOwnArmy) setState(() => _overOwnArmy = over);
        },
        onExit: (_) => game.hover(null),
        // A press on our armies drags them; anywhere else the
        // InteractiveViewer below pans, and a click selects or orders.
        child: RawGestureDetector(
          gestures: {
            ArmyDragRecognizer:
                GestureRecognizerFactoryWithHandlers<ArmyDragRecognizer>(
                  () => ArmyDragRecognizer(
                    armiesAt: (pos) => _ownArmiesAt(size, pos),
                  ),
                  (r) {
                    r.onMove = (armies, pos) => setState(
                      () => _drag = (
                        armyIds: [for (final a in armies) a.id],
                        pointer: pos,
                      ),
                    );
                    r.onEnd = (armies, pos, {required moved}) =>
                        _dragEnd(size, armies, pos, moved: moved);
                    r.onCancel = () => setState(() => _drag = null);
                  },
                ),
          },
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
                      drag: _preview(size),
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
        ),
      );
    },
  );
}
