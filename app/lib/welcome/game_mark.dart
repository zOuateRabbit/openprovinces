import 'package:material_ui/material_ui.dart';

/// The mark by the game's name on the welcome page: cities linked by
/// roads, in a ring. A simple one of our own, until the game has a logo.
class GameMark extends StatelessWidget {
  const GameMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(Theme.of(context).colorScheme),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.scheme);

  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.shortestSide / 64);
    const centre = Offset(32, 32);
    const capital = Offset(32, 18);
    const others = [Offset(18, 40), Offset(44, 44)];
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas
      ..drawCircle(centre, 31, Paint()..color = scheme.primary)
      ..drawCircle(centre, 27, line(scheme.onPrimary, 1.5));
    final road = line(scheme.onPrimary, 3);
    canvas
      ..drawLine(capital, others[0], road)
      ..drawLine(others[0], others[1], road)
      ..drawLine(others[1], capital, road);
    for (final city in others) {
      canvas.drawCircle(city, 5.5, Paint()..color = scheme.onPrimary);
    }
    canvas
      ..drawCircle(capital, 8.5, Paint()..color = scheme.onPrimary)
      ..drawCircle(capital, 5, Paint()..color = Colors.amber);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.scheme != scheme;
}
