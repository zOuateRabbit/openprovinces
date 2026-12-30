import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

/// What an army box shows an army (or a group) is made of. Later:
/// motorized, tanks...
enum UnitKind {
  /// Men only.
  infantry,

  /// Men with guns.
  artillery,
}

/// The kind of [armies] together: artillery if any has guns.
UnitKind kindOf(Iterable<Army> armies) =>
    armies.any((a) => a.guns > 0) ? UnitKind.artillery : UnitKind.infantry;

/// How unit symbols are drawn in army boxes: a setting (see settings.dart).
/// Each style draws every [UnitKind]; a new style is a new value here and
/// its case in [symbolWidth] and [paintUnitSymbol].
enum UnitSymbolStyle {
  /// Map-symbol tradition: a small frame with a cross (infantry), a dot
  /// for guns.
  military('Military symbols'),

  /// App icons: a walking person, a crosshair for guns.
  icons('App icons');

  const UnitSymbolStyle(this.label);

  /// Its name in the settings menu.
  final String label;
}

/// The style saved as [name]; military if none or unknown.
UnitSymbolStyle unitSymbolStyleNamed(String? name) => UnitSymbolStyle.values
    .firstWhere((s) => s.name == name, orElse: () => UnitSymbolStyle.military);

/// The room a symbol takes in a box, before the men, at symbol scale 1
/// (a gap after it included).
double symbolWidth(UnitSymbolStyle style, UnitKind kind) => switch (style) {
  UnitSymbolStyle.military => 15,
  UnitSymbolStyle.icons => kind == UnitKind.artillery ? 23 : 12,
};

/// Draws [kind]'s symbol in [style] and [color], its left edge's middle at
/// [at], at symbol scale [s].
void paintUnitSymbol(
  Canvas canvas,
  UnitSymbolStyle style,
  UnitKind kind,
  Offset at,
  double s,
  Color color,
) {
  switch (style) {
    case UnitSymbolStyle.military:
      _paintMilitary(canvas, kind, at, s, color);
    case UnitSymbolStyle.icons:
      _paintIcons(canvas, kind, at, s, color);
  }
}

/// Draws a battle's two crossed swords, red with a white outline, centred
/// on [c], at symbol scale [s].
void paintSwords(Canvas canvas, Offset c, double s) {
  final h = 6 * s; // half the symbol's size
  final outline = Paint()
    ..color = Colors.white
    ..strokeWidth = 4 * s
    ..strokeCap = StrokeCap.round;
  final blade = Paint()
    ..color = Colors.red.shade700
    ..strokeWidth = 2 * s
    ..strokeCap = StrokeCap.round;
  for (final paint in [outline, blade]) {
    // The outline first, under the blades.
    // Blades: hilt at a bottom corner, tip at the opposite top corner.
    canvas.drawLine(c + Offset(-h, h), c + Offset(h, -h), paint);
    canvas.drawLine(c + Offset(h, h), c + Offset(-h, -h), paint);
    // Crossguards near the hilts, across each blade.
    canvas.drawLine(
      c + Offset(-0.9 * h, 0.3 * h),
      c + Offset(-0.3 * h, 0.9 * h),
      paint,
    );
    canvas.drawLine(
      c + Offset(0.3 * h, 0.9 * h),
      c + Offset(0.9 * h, 0.3 * h),
      paint,
    );
  }
}

/// A 12 × 8 frame with a cross corner to corner; with guns, a dot at its
/// centre.
void _paintMilitary(
  Canvas canvas,
  UnitKind kind,
  Offset at,
  double s,
  Color color,
) {
  final frame = Rect.fromLTWH(at.dx, at.dy - 4 * s, 12 * s, 8 * s);
  final line = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2 * s;
  canvas.drawRect(frame, line);
  canvas.drawLine(frame.topLeft, frame.bottomRight, line);
  canvas.drawLine(frame.topRight, frame.bottomLeft, line);
  if (kind == UnitKind.artillery) {
    canvas.drawCircle(frame.center, 2 * s, Paint()..color = color);
  }
}

/// A walking person; with guns, a crosshair after it.
void _paintIcons(
  Canvas canvas,
  UnitKind kind,
  Offset at,
  double s,
  Color color,
) {
  var left = at.dx;
  for (final icon in [
    Icons.directions_walk,
    if (kind == UnitKind.artillery) Icons.gps_fixed,
  ]) {
    final glyph = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 11 * s,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    glyph.paint(canvas, Offset(left, at.dy - glyph.height / 2));
    left += 11 * s;
  }
}
