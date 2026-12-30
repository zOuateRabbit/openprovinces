import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// The game's own icons, drawn here (no outside art): what an army has.
enum UnitIcon {
  /// A soldier in a helmet, a rifle on the shoulder.
  infantry(_paintSoldier),

  /// A field gun, seen from the side.
  gun(_paintFieldGun);

  const UnitIcon(this._paint);

  /// Draws it on a 24 × 24 grid.
  final void Function(Canvas canvas, Color color) _paint;

  /// Draws it in [color], filling the [size] × [size] square at [topLeft].
  void paint(Canvas canvas, Offset topLeft, double size, Color color) {
    canvas
      ..save()
      ..translate(topLeft.dx, topLeft.dy)
      ..scale(size / 24);
    _paint(canvas, color);
    canvas.restore();
  }
}

/// [icon] as a widget, like [Icon]: in the text's colour unless told.
class UnitIconView extends StatelessWidget {
  const UnitIconView(this.icon, {super.key, this.size = 20, this.color});

  final UnitIcon icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _UnitIconPainter(
      icon,
      color ??
          DefaultTextStyle.of(context).style.color ??
          Theme.of(context).colorScheme.onSurface,
    ),
  );
}

class _UnitIconPainter extends CustomPainter {
  const _UnitIconPainter(this.icon, this.color);

  final UnitIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      icon.paint(canvas, Offset.zero, size.shortestSide, color);

  @override
  bool shouldRepaint(_UnitIconPainter old) =>
      old.icon != icon || old.color != color;
}

/// A line [width] wide with round ends.
Paint _line(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round;

void _paintSoldier(Canvas canvas, Color color) {
  final fill = Paint()..color = color;
  // The helmet: a dome on a wide brim.
  canvas.drawPath(
    Path()
      ..moveTo(5.4, 6.4)
      ..lineTo(6.6, 5.4)
      ..arcToPoint(const Offset(13.4, 5.4), radius: const Radius.circular(3.5))
      ..lineTo(14.6, 6.4)
      ..close(),
    fill,
  );
  // The face, below a thin gap.
  canvas.drawPath(
    Path()
      ..moveTo(7.6, 7.2)
      ..lineTo(12.4, 7.2)
      ..arcToPoint(const Offset(7.6, 7.2), radius: const Radius.circular(2.45))
      ..close(),
    fill,
  );
  // The coat, then the legs.
  canvas.drawPath(
    Path()
      ..moveTo(7, 10.8)
      ..lineTo(13, 10.8)
      ..quadraticBezierTo(15, 10.8, 15, 12.8)
      ..lineTo(14.2, 17.4)
      ..lineTo(5.8, 17.4)
      ..lineTo(5, 12.8)
      ..quadraticBezierTo(5, 10.8, 7, 10.8)
      ..close(),
    fill,
  );
  canvas.drawRect(const Rect.fromLTRB(6.4, 17.2, 9.3, 23), fill);
  canvas.drawRect(const Rect.fromLTRB(10.7, 17.2, 13.6, 23), fill);
  // The rifle, upright at the side: a thin barrel, a thicker stock, and
  // the arm that holds it.
  canvas.drawLine(
    const Offset(18.6, 2),
    const Offset(18.6, 12),
    _line(color, 1.2),
  );
  canvas.drawLine(
    const Offset(18.6, 11),
    const Offset(18.6, 21),
    _line(color, 2.4),
  );
  canvas.drawLine(
    const Offset(14, 12.4),
    const Offset(18, 14.6),
    _line(color, 2),
  );
}

void _paintFieldGun(Canvas canvas, Color color) {
  const hub = Offset(12, 16);
  // The barrel, up to the right, thicker at the breech.
  canvas.drawLine(
    const Offset(8.4, 12.4),
    const Offset(22, 6),
    _line(color, 2),
  );
  canvas.drawLine(
    const Offset(7.6, 12.8),
    const Offset(13.4, 10),
    _line(color, 3.4),
  );
  // The trail, down to the ground behind.
  canvas.drawLine(hub, const Offset(2, 21.6), _line(color, 2));
  // The shield, in front of the breech.
  canvas.drawLine(
    const Offset(13.8, 5.4),
    const Offset(16, 12.2),
    _line(color, 1.6),
  );
  // The wheel: a rim, spokes and a hub.
  canvas.drawCircle(hub, 5.6, _line(color, 1.7));
  final spoke = _line(color, 0.9);
  for (var i = 0; i < 4; i++) {
    final way = Offset.fromDirection(i * pi / 4 + pi / 8, 5);
    canvas.drawLine(hub - way, hub + way, spoke);
  }
  canvas.drawCircle(hub, 1.5, Paint()..color = color);
}
