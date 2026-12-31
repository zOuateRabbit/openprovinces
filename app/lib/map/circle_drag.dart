import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'army_labels.dart';

/// Draws a loop on the map, to select the armies in it. Takes a pointer
/// that goes down where [startsAt] says so at once, so the map doesn't pan
/// with it. A press that doesn't move is a click: [onEnd] then gives a loop
/// of one point.
class CircleDragRecognizer extends OneSequenceGestureRecognizer {
  CircleDragRecognizer({required this.startsAt, super.debugOwner});

  /// Whether a press at a (local) position starts a loop; if not, the
  /// pointer is left to the other gestures.
  final bool Function(Offset position) startsAt;

  /// The loop drawn so far.
  void Function(List<Offset> loop)? onDraw;

  /// The pointer was let go: the whole loop.
  void Function(List<Offset> loop)? onEnd;

  /// The pointer was lost (the window lost focus, for example).
  void Function()? onCancel;

  List<Offset>? _loop;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      _loop == null &&
      event.buttons == kPrimaryButton &&
      super.isPointerAllowed(event) &&
      startsAt(event.localPosition);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _loop = [event.localPosition];
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted); // ours now: no pan, no tap
  }

  @override
  void handleEvent(PointerEvent event) {
    final loop = _loop;
    if (loop == null) return;
    if (event is PointerMoveEvent) {
      // A mouse barely shakes; a finger does: a bigger slop for touch, then
      // a point every few pixels.
      final slop = loop.length > 1 || event.kind == PointerDeviceKind.mouse
          ? 3.0
          : kTouchSlop;
      if ((event.localPosition - loop.last).distance <= slop) return;
      loop.add(event.localPosition);
      onDraw?.call([...loop]);
    } else if (event is PointerUpEvent) {
      onEnd?.call(loop);
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      onCancel?.call();
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) => _loop = null;

  @override
  String get debugDescription => 'circle drag';
}

/// The closed shape of [loop].
Path _shape(List<Offset> loop) => Path()..addPolygon(loop, true);

/// The [labels] of [ownerId]'s armies inside [loop]: those whose box, or
/// whose spot on the map, is in it.
List<ArmyLabel> labelsInside(
  List<Offset> loop,
  List<ArmyLabel> labels,
  String ownerId,
) {
  final shape = _shape(loop);
  return [
    for (final l in labels)
      if (l.ownerId == ownerId &&
          (shape.contains(l.box.center) || shape.contains(l.anchor)))
        l,
  ];
}

/// Draws the [loop] being drawn, closed, in [color].
class CirclePainter extends CustomPainter {
  const CirclePainter(this.loop, this.color);

  final List<Offset> loop;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _shape(loop);
    canvas
      ..drawPath(shape, Paint()..color = color.withValues(alpha: 0.12))
      ..drawPath(
        shape,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
  }

  @override
  bool shouldRepaint(CirclePainter old) =>
      old.loop != loop || old.color != color;
}
