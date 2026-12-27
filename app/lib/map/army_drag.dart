import 'package:engine/engine.dart';
import 'package:flutter/gestures.dart';

/// Drags one of the player's armies: takes a pointer that goes down on an
/// army ([armyAt] finds it) at once, so the map doesn't pan with it, then
/// reports where it moves and where it is let go. A press that doesn't move
/// is a click: [onEnd] says so (moved: false).
class ArmyDragRecognizer extends OneSequenceGestureRecognizer {
  ArmyDragRecognizer({required this.armyAt, super.debugOwner});

  /// The army a press at a (local) position would drag, or null: then the
  /// pointer is left to the other gestures (panning, clicks).
  final Army? Function(Offset position) armyAt;

  /// The pointer moved, once past the slop.
  void Function(Army army, Offset position)? onMove;

  /// The pointer was let go: a drop, or a click if it never [moved].
  void Function(Army army, Offset position, {required bool moved})? onEnd;

  /// The pointer was lost (the window lost focus, for example).
  void Function()? onCancel;

  Army? _army;
  Offset _down = Offset.zero;
  bool _moved = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      _army == null &&
      event.buttons == kPrimaryButton &&
      super.isPointerAllowed(event) &&
      armyAt(event.localPosition) != null;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _army = armyAt(event.localPosition);
    _down = event.localPosition;
    _moved = false;
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted); // ours now: no pan, no tap
  }

  @override
  void handleEvent(PointerEvent event) {
    final army = _army;
    if (army == null) return;
    if (event is PointerMoveEvent) {
      // A mouse barely shakes; a finger does: a bigger slop for touch.
      final slop = event.kind == PointerDeviceKind.mouse ? 2.0 : kTouchSlop;
      if ((event.localPosition - _down).distance > slop) _moved = true;
      if (_moved) onMove?.call(army, event.localPosition);
    } else if (event is PointerUpEvent) {
      onEnd?.call(army, event.localPosition, moved: _moved);
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      onCancel?.call();
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) => _army = null;

  @override
  String get debugDescription => 'army drag';
}
