import 'package:engine/engine.dart';
import 'package:flutter/gestures.dart';

/// Drags the player's armies: one army, or a group box's armies. Takes a
/// pointer that goes down on them ([armiesAt] finds them) at once, so the
/// map doesn't pan with it, then reports where it moves and where it is let
/// go. A press that doesn't move is a click: [onEnd] says so (moved: false).
class ArmyDragRecognizer extends OneSequenceGestureRecognizer {
  ArmyDragRecognizer({required this.armiesAt, super.debugOwner});

  /// The armies a press at a (local) position would drag, or null: then
  /// the pointer is left to the other gestures (panning, clicks).
  final List<Army>? Function(Offset position) armiesAt;

  /// The pointer moved, once past the slop.
  void Function(List<Army> armies, Offset position)? onMove;

  /// The pointer was let go: a drop, or a click if it never [moved].
  void Function(List<Army> armies, Offset position, {required bool moved})?
  onEnd;

  /// The pointer was lost (the window lost focus, for example).
  void Function()? onCancel;

  List<Army>? _armies;
  Offset _down = Offset.zero;
  bool _moved = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      _armies == null &&
      event.buttons == kPrimaryButton &&
      super.isPointerAllowed(event) &&
      armiesAt(event.localPosition) != null;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _armies = armiesAt(event.localPosition);
    _down = event.localPosition;
    _moved = false;
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted); // ours now: no pan, no tap
  }

  @override
  void handleEvent(PointerEvent event) {
    final armies = _armies;
    if (armies == null) return;
    if (event is PointerMoveEvent) {
      // A mouse barely shakes; a finger does: a bigger slop for touch.
      final slop = event.kind == PointerDeviceKind.mouse ? 2.0 : kTouchSlop;
      if ((event.localPosition - _down).distance > slop) _moved = true;
      if (_moved) onMove?.call(armies, event.localPosition);
    } else if (event is PointerUpEvent) {
      onEnd?.call(armies, event.localPosition, moved: _moved);
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      onCancel?.call();
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) => _armies = null;

  @override
  String get debugDescription => 'army drag';
}
