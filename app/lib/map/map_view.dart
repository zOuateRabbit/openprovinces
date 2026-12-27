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

  /// The army being dragged, and where the pointer is: null when none.
  ({String armyId, Offset pointer})? _drag;

  /// Whether the mouse is over an army it could drag: a grab cursor.
  bool _overOwnArmy = false;

  /// One of the player's armies under [pos], to drag: a single army's box,
  /// or the dot of one on a road. (Group boxes: later.)
  Army? _ownArmyAt(Size size, Offset pos) {
    final game = widget.game;
    final s = _layout(size).symbolScale;
    final label = labelAt(_labels.labels, pos, s);
    if (label != null) {
      return !label.isGroup && label.ownerId == game.playerId
          ? label.armies.single
          : null;
    }
    for (final l in _labels.labels) {
      if (l.isGroup || l.ownerId != game.playerId) continue;
      if (l.armies.single.roadId == null) continue; // in a city: no dot
      if ((l.anchor - pos).distance <= l.anchorRadius + 6) {
        return l.armies.single;
      }
    }
    return null;
  }

  /// [army] as a drop at [pos] would send it, or null if there is no order
  /// there: a city, or a spot on a road.
  Army? _plannedAt(Size size, Army army, Offset pos) {
    final layout = _layout(size);
    final province = layout.provinceAt(pos);
    final spot = province == null ? layout.roadSpotAt(pos) : null;
    return widget.game.plannedMove(
      army,
      province: province,
      road: spot?.road,
      km: spot?.km,
    );
  }

  /// A dragged army let go at [pos]: a click if it never moved, else a drop
  /// (nothing happens if there is no order there).
  void _dragEnd(Size size, Army army, Offset pos, {required bool moved}) {
    setState(() => _drag = null);
    if (!moved) return _tap(size, pos);
    final layout = _layout(size);
    final province = layout.provinceAt(pos);
    final spot = province == null ? layout.roadSpotAt(pos) : null;
    widget.game.dropArmy(
      army,
      province: province,
      road: spot?.road,
      km: spot?.km,
    );
  }

  /// What the painter shows of the drag: the route a drop here would give
  /// the army, and where it goes and how long it takes.
  DragPreview? _preview(Size size) {
    final drag = _drag;
    if (drag == null) return null;
    final game = widget.game;
    final army = game.state.armies.where((a) => a.id == drag.armyId);
    final planned = army.isEmpty
        ? null
        : _plannedAt(size, army.first, drag.pointer);
    if (planned == null || !planned.moving) {
      return (army: null, pointer: drag.pointer, note: null);
    }
    final days = daysToArrive(planned, game.map);
    final time = Duration(
      microseconds: (days * Duration.microsecondsPerDay).round(),
    );
    return (
      army: planned,
      pointer: drag.pointer,
      note:
          'To ${destinationName(planned, game.map)} · ${formatDuration(time)}',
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
          final over = _ownArmyAt(size, e.localPosition) != null;
          if (over != _overOwnArmy) setState(() => _overOwnArmy = over);
        },
        onExit: (_) => game.hover(null),
        // A press on one of our armies drags it; anywhere else the
        // InteractiveViewer below pans, and a click selects or orders.
        child: RawGestureDetector(
          gestures: {
            ArmyDragRecognizer:
                GestureRecognizerFactoryWithHandlers<ArmyDragRecognizer>(
                  () => ArmyDragRecognizer(
                    armyAt: (pos) => _ownArmyAt(size, pos),
                  ),
                  (r) {
                    r.onMove = (army, pos) =>
                        setState(() => _drag = (armyId: army.id, pointer: pos));
                    r.onEnd = (army, pos, {required moved}) =>
                        _dragEnd(size, army, pos, moved: moved);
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
