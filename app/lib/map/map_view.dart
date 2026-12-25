import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import 'map_painter.dart';

/// Shows a map in the graph view, filling the space it's given.
class MapView extends StatelessWidget {
  const MapView({super.key, required this.map});

  final GameMap map;

  @override
  Widget build(BuildContext context) =>
      SizedBox.expand(child: CustomPaint(painter: MapPainter(map)));
}
