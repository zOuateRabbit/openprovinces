import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import 'map_layout.dart';
import 'map_painter.dart';

/// Shows a game in the graph view, filling the space it's given.
/// Hovering (or tapping) a city or a road shows a card with its details.
class MapView extends StatefulWidget {
  const MapView({super.key, required this.map, required this.state});

  final GameMap map;

  /// The match on this map: owners and armies.
  final GameState state;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  /// What the pointer is on: a MapProvince, a Road, or null.
  Object? _hovered;

  /// Where the pointer is, in pixels: the card is placed next to it.
  Offset _pointer = Offset.zero;

  /// Zoom and pan: InteractiveViewer writes them, the painter reads them.
  final _transform = TransformationController();

  @override
  void dispose() {
    _transform.dispose(); // controllers must be released
    super.dispose();
  }

  void _pointAt(Size size, Offset pos) {
    // Built now, so hit testing uses the current zoom and pan.
    final layout = MapLayout.fromMatrix(widget.map, size, _transform.value);
    // A city first: its circle is drawn on top of its road ends.
    final hit = layout.provinceAt(pos) ?? layout.roadAt(pos);
    if (hit == null && _hovered == null) return; // nothing changes
    setState(() {
      _hovered = hit;
      _pointer = pos;
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      // Keep the card on screen: in the right half, put it left of the
      // pointer; in the bottom half, above it.
      final onRight = _pointer.dx > size.width / 2;
      final onBottom = _pointer.dy > size.height / 2;
      return MouseRegion(
        onHover: (e) => _pointAt(size, e.localPosition),
        onExit: (_) => setState(() => _hovered = null),
        child: GestureDetector(
          onTapUp: (e) => _pointAt(size, e.localPosition), // touch screens
          child: Stack(
            children: [
              SizedBox.expand(
                child: CustomPaint(
                  painter: MapPainter(widget.map, widget.state, _transform),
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
              if (_hovered != null)
                Positioned(
                  left: onRight ? null : _pointer.dx + 12,
                  right: onRight ? size.width - _pointer.dx + 12 : null,
                  top: onBottom ? null : _pointer.dy + 12,
                  bottom: onBottom ? size.height - _pointer.dy + 12 : null,
                  // The card must not catch the mouse, or it would "exit"
                  // the map and flicker.
                  child: IgnorePointer(
                    child: _InfoCard(
                      map: widget.map,
                      state: widget.state,
                      item: _hovered!,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// The details of a province or a road.
class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.map, required this.state, required this.item});

  final GameMap map;
  final GameState state;
  final Object item;

  /// "Owner: Westmark", or "Neutral".
  String _ownerLine(MapProvince p) {
    final ownerId = state.provinces[p.id]?.ownerId;
    if (ownerId == null) return 'Neutral';
    return 'Owner: ${state.players.firstWhere((pl) => pl.id == ownerId).name}';
  }

  @override
  Widget build(BuildContext context) {
    // First line = title (bold), then the details.
    final lines = switch (item) {
      MapProvince p => [
        p.isCapital ? '${p.name} (capital)' : p.name,
        _ownerLine(p),
        'Terrain: ${p.terrain.name}',
        'Production: ${_number(p.baseProduction)}/day',
      ],
      Road r => [
        '${map.province(r.provinceA).name} – ${map.province(r.provinceB).name}',
        'Length: ${r.length.toStringAsFixed(0)} km',
        if (r.quality < 1) 'Slow track (×${r.quality})',
        'Infantry: ${_infantryDays(r).toStringAsFixed(1)} days',
      ],
      _ => <String>['?'],
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lines.first,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            for (final line in lines.skip(1)) Text(line),
          ],
        ),
      ),
    );
  }

  /// 4.0 -> "4", 2.5 -> "2.5": no ".0" on whole numbers.
  String _number(double n) => n.toStringAsFixed(n % 1 == 0 ? 0 : 1);

  /// Days for infantry to march the whole road, with the same formula as
  /// the engine's movement: km/day × road quality.
  double _infantryDays(Road r) =>
      r.length / (unitSpeedsKmPerDay['infantry']! * r.quality);
}
