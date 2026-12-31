import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:engine/engine.dart';
import 'package:flutter/foundation.dart' show setEquals; // not in material_ui
import 'package:material_ui/material_ui.dart';

import '../game/building_status.dart';
import 'army_labels.dart';
import 'details.dart' show formatMen;
import 'fire_floats.dart';
import 'land.dart';
import 'map_layout.dart';
import 'player_colors.dart';
import 'unit_symbols.dart';

/// Draws a map as a graph: roads as lines, cities as lettered circles in
/// their owner's colour, armies as dots with a box of their men.
class MapPainter extends CustomPainter {
  // repaint: redraw on every zoom or pan step, without rebuilding widgets.
  MapPainter(
    this.map,
    this.state,
    this.transform, {
    this.selectedArmyId,
    this.selectedProvinceId,
    this.selectedGroupIds = const {},
    this.hoveredArmyIds = const {},
    this.playerId,
    this.memory,
    this.drag,
    this.dark = false,
    this.symbols = UnitSymbolStyle.military,
    this.fire,
    this.floats,
  }) : super(repaint: Listenable.merge([transform, ?fire, ?floats]));

  /// The men killed by guns at range, as numbers rising from their
  /// targets (see FireFloats). Null: none drawn.
  final FireFloats? floats;

  /// How unit symbols are drawn in army boxes (a setting).
  final UnitSymbolStyle symbols;

  /// Runs from 0 to 1 again and again while guns fire: moves the dashes of
  /// fire arcs and the puffs at their targets. Null: drawn still.
  final Animation<double>? fire;

  /// Drawn for a dark theme: light roads and names on a dark ground.
  final bool dark;

  /// Text and icons on the map's ground.
  Color get _ink => dark ? Colors.white : Colors.black87;

  /// Behind names and icons, so roads don't cross them.
  Color get _paper => dark
      ? Colors.black.withValues(alpha: 0.6)
      : Colors.white.withValues(alpha: 0.85);

  /// Armies being dragged: their routes to where they would be dropped,
  /// and a note by the pointer.
  final DragPreview? drag;

  /// The armies of a selected group box: its box is drawn highlighted.
  final Set<String> selectedGroupIds;

  /// The armies under the pointer: their routes are drawn, lighter than the
  /// selected army's.
  final Set<String> hoveredArmyIds;

  /// The player at this screen: their army boxes are placed first.
  final String? playerId;

  /// Where army boxes were last frame (kept by the map widget), and the
  /// labels drawn, for clicks.
  final LabelMemory? memory;

  final GameMap map;

  /// Who owns what, and where the armies are.
  final GameState state;

  /// Zoom and pan, from the gestures.
  final TransformationController transform;

  /// What is selected, drawn highlighted: at most one of the two.
  final String? selectedArmyId;
  final String? selectedProvinceId;

  /// The selection highlight.
  static const _selectionColor = Colors.yellow;

  /// What guns reach: not a player's colour, as roads have theirs.
  static const _reachColor = Colors.amber;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Where everything goes on this widget (km -> pixels), at the
    //    current zoom; symbols grow by s (√zoom).
    final layout = MapLayout.fromMatrix(map, size, transform.value);
    final toScreen = layout.toScreen;
    final s = layout.symbolScale;

    // 2. Roads first, so the cities are drawn on top of them: each stretch
    //    in the colour of who holds it.
    for (final road in map.roads) {
      // A slow road (quality < 1) is drawn lighter and thinner than a normal
      // one.
      final slow = road.quality < 1;
      final neutral = switch ((slow, dark)) {
        (false, false) => Colors.grey.shade700,
        (true, false) => Colors.grey.shade400,
        (false, true) => Colors.grey.shade400,
        (true, true) => Colors.grey.shade700,
      };
      final start = toScreen(road.points.first);
      final path = Path()..moveTo(start.dx, start.dy);
      for (final p in road.points.skip(1)) {
        final o = toScreen(p);
        path.lineTo(o.dx, o.dy);
      }
      final line = path.computeMetrics().firstOrNull;
      if (line == null) continue; // no length: nothing to draw
      final pxPerKm = line.length / road.length;
      var from = 0.0;
      for (final stretch in stretchesOf(state, road)) {
        final to = stretch.toKm * pxPerKm;
        canvas.drawPath(
          line.extractPath(from, to),
          Paint()
            ..color = roadColor(state, stretch.ownerId, neutral)
            ..strokeWidth = (slow ? 1.5 : 3) * s
            ..style = PaintingStyle.stroke,
        );
        from = to;
      }
      if (state.railways[road.id] case final railway?) {
        final otherGauge = _otherGauge(railway);
        for (final (spans, damaged) in [
          (railway.working, false),
          (railway.damaged, true),
        ]) {
          for (final span in spans) {
            _paintTrack(
              canvas,
              line,
              span.fromKm * pxPerKm,
              span.toKm * pxPerKm,
              s,
              damaged: damaged,
              otherGauge: (px) => otherGauge.any(
                (o) => o.fromKm <= px / pxPerKm && px / pxPerKm <= o.toKm,
              ),
            );
          }
        }
      }
    }

    // 2b. After the roads, under the cities: routes, a wide line in the
    //     owner's colour over the road. The hovered armies' first, lighter
    //     and thinner, then the selected army's.
    for (final army in state.armies) {
      if (hoveredArmyIds.contains(army.id) && army.id != selectedArmyId) {
        _drawRoute(canvas, army, toScreen, s, alpha: 0.3, width: 4);
      }
    }
    final selected = state.armies
        .where((a) => a.id == selectedArmyId)
        .firstOrNull;
    // Not when a preview shows its new route instead.
    final previewed = {for (final a in drag?.armies ?? const <Army>[]) a.id};
    if (selected != null && !previewed.contains(selected.id)) {
      _drawRoute(
        canvas,
        selected,
        toScreen,
        s,
        alpha: 0.6,
        width: 6,
        stops: true,
      );
    }
    for (final dragged in drag?.armies ?? const <Army>[]) {
      _drawRoute(
        canvas,
        dragged,
        toScreen,
        s,
        alpha: 0.6,
        width: 6,
        stops: true,
      );
    }

    // 2c. Under the cities too: the range of the selected army's guns, a
    //     disc in its owner's colour, strong at its centre and fading to
    //     nothing at its edge, as the damage does; a thin ring at half
    //     damage. It is the range at their own height: what they do
    //     reach, higher or lower, is marked on the roads and enemies. Hovered armies' discs
    //     are lighter.
    final kmToPx = layout.scale * layout.zoom;
    // While they are being moved, their range goes with them (below).
    final movedGuns = {for (final a in drag?.gunners ?? const <Army>[]) a.id};
    for (final army in state.armies) {
      if (army.guns == 0 || movedGuns.contains(army.id)) continue;
      final selectedOne = army.id == selectedArmyId;
      if (!selectedOne && !hoveredArmyIds.contains(army.id)) continue;
      _drawRange(
        canvas,
        toScreen(positionOf(army, map)),
        gunRangeKm * kmToPx,
        colorOf(state, army.ownerId),
        s,
        alpha: selectedOne ? 0.35 : 0.18,
      );
      if (selectedOne) {
        _drawReached(
          canvas,
          layout,
          positionOf(army, map),
          heightOf(army, map),
          army.ownerId,
          s,
        );
      }
    }

    // While choosing where armies go (a drag, Move to): those with guns
    // show their range where they would stop, one disc per spot; under the
    // pointer while there is nowhere to go there.
    final spots = <(double, double)>{};
    for (final moving in drag?.armies ?? const <Army>[]) {
      if (moving.guns == 0) continue;
      final there = plannedEndOf(moving, state, map);
      final end = positionOf(there, map);
      if (!spots.add((end.x, end.y))) continue;
      _drawRange(
        canvas,
        toScreen(end),
        gunRangeKm * kmToPx,
        colorOf(state, moving.ownerId),
        s,
        alpha: 0.35,
      );
      _drawReached(
        canvas,
        layout,
        end,
        heightOf(there, map),
        moving.ownerId,
        s,
      );
    }
    if (drag case (
      armies: [],
      gunners: [final first, ...],
      :final pointer,
      note: _,
    )) {
      _drawRange(
        canvas,
        pointer,
        gunRangeKm * kmToPx,
        colorOf(state, first.ownerId),
        s,
        alpha: 0.25,
      );
      final at = layout.toKm(pointer);
      _drawReached(
        canvas,
        layout,
        at,
        map.hasHeights ? Land(map).at(at.x, at.y) : 0,
        first.ownerId,
        s,
      );
    }

    // 3. Cities: a circle filled with the owner's colour (it hides the road
    //    ends), the first letter, then the name. An amber ring marks a
    //    capital.
    final capitalRing = Paint()
      ..color = Colors.amber
      ..strokeWidth = 3 * s
      ..style = PaintingStyle.stroke;
    for (final province in map.provinces) {
      final center = toScreen(province.city);
      final radius = layout.radiusOf(province);
      final owner = state.provinces[province.id]?.ownerId;
      canvas.drawCircle(center, radius, Paint()..color = colorOf(state, owner));
      if (province.isCapital) canvas.drawCircle(center, radius, capitalRing);
      if (province.id == selectedProvinceId) {
        // A yellow ring around the selected city.
        canvas.drawCircle(
          center,
          radius + 4 * s,
          Paint()
            ..color = _selectionColor
            ..strokeWidth = 3 * s
            ..style = PaintingStyle.stroke,
        );
      }
      _drawLetter(canvas, province.name[0], center, radius);
      _drawName(canvas, layout, province, center, radius);

      // The garrison: a white box at the top left of the circle, with an
      // owner-coloured border (an army's box at the top right is filled).
      final men = troopCount(state.provinces[province.id]!.garrison);
      if (men > 0) {
        _drawBadge(
          canvas,
          formatMen(men),
          center + const Offset(-1, -1) * radius,
          s,
          fill: Colors.white,
          textColor: Colors.black87,
          border: colorOf(state, owner),
          borderWidth: 1.5 * s,
        );
      }

      // A battle: red crossed swords at the bottom right (the top right
      // holds the armies).
      if (battleIn(state, province.id) != null) {
        paintSwords(canvas, center + const Offset(1, 0.7) * radius, s);
      }

      // Its buildings, a construction, and a rebellion warning (ours
      // only): small icons in a row left of the circle, at its bottom.
      final icons = cityIcons(state, province.id, playerId: playerId);
      var right = center.dx - radius - 2 * s; // the row ends here
      for (final icon in icons.reversed) {
        _drawIcon(
          canvas,
          icon,
          Offset(right - _iconBox * s / 2, center.dy + 0.6 * radius),
          s,
        );
        right -= (_iconBox + 3) * s; // room for a progress ring
      }
    }

    // 4. Armies, on top of everything: a dot on the road (none in a city:
    //    the circle says where), a line, and a box with the men, placed
    //    where it covers nothing (see placeLabels). Dots and lines first,
    //    so no line crosses a box; the first placed is drawn last, on top.
    final labels = placeLabels(
      layout,
      state,
      selectedArmyId: selectedArmyId,
      playerId: playerId,
      memory: memory,
      symbols: symbols,
    ).reversed.toList();
    for (final label in labels) {
      final color = colorOf(state, label.ownerId);
      canvas.drawLine(
        label.lineStart,
        label.box.center,
        Paint()
          ..color = color
          ..strokeWidth = 1.5 * s,
      );
      if (label.armies.first.roadId != null) {
        canvas.drawCircle(
          label.anchor,
          label.anchorRadius,
          Paint()..color = color,
        );
        canvas.drawCircle(
          label.anchor,
          label.anchorRadius,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1 * s,
        );
      }
    }
    // Road battles: red crossed swords on their spot, over the label lines
    // and dots, under the boxes (which keep clear of them).
    for (final b in state.battles) {
      if (b.roadId == null) continue;
      paintSwords(canvas, roadSwordsRect(layout, b).center, s);
    }
    // Guns firing at range: an arc from the guns to their target, its
    // dashes running toward it, thicker and stronger the nearer (the more
    // harm); a puff at the target.
    for (final b in state.barrages) {
      final from = state.armies.where((a) => a.id == b.armyId).firstOrNull;
      final to = _targetSpot(b);
      if (from == null || to == null) continue;
      _drawFire(
        canvas,
        toScreen(positionOf(from, map)),
        toScreen(to),
        colorOf(state, b.ownerId),
        rangeFactor(b.km, range: b.range),
        s,
      );
    }
    for (final label in labels) {
      final selected = label.armies.any(
        (a) => a.id == selectedArmyId || selectedGroupIds.contains(a.id),
      );
      _drawBadge(
        canvas,
        label.text,
        label.box.center,
        s,
        fill: colorOf(state, label.ownerId),
        textColor: Colors.white,
        // The white border keeps the box visible on roads and cities.
        border: selected ? _selectionColor : Colors.white,
        borderWidth: (selected ? 3 : 1.5) * s,
        symbol: (symbols, label.kind),
      );
      // A forced march: a runner on an orange disc, on the box's top left
      // corner (clear of its symbol).
      if (label.armies.any((a) => a.forcedMarch)) {
        final c = label.box.topLeft;
        _drawIcon(canvas, forcedMarchIcon, c, s);
        canvas.drawCircle(
          c,
          _iconBox * s / 2,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1 * s,
        );
      }
      // Dug in on a road: a trench zigzag under the box, darker as it
      // deepens (its deepest army's).
      final dug = label.armies.fold(0.0, (d, a) => math.max(d, a.dugIn));
      if (dug > 0) _drawTrench(canvas, label.box, dug, s);
      // Our guns not on the default (Return fire): firing at will, a red
      // crosshair; holding fire, a grey sign; on the box's top right corner.
      if (label.ownerId == playerId) {
        final gunners = [
          for (final a in label.armies)
            if (a.guns > 0) a,
        ];
        final mark = gunners.any((a) => a.fireMode == FireMode.atWill)
            ? atWillIcon
            : gunners.isNotEmpty &&
                  gunners.every((a) => a.fireMode == FireMode.hold)
            ? holdFireIcon
            : null;
        if (mark != null) {
          final c = label.box.topRight;
          _drawIcon(canvas, mark, c, s);
          canvas.drawCircle(
            c,
            _iconBox * s / 2,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1 * s,
          );
        }
      }
    }

    // Men killed: numbers rising from guns' targets (red) and from battles
    // (one per side, in its colour), over the boxes so they can be read.
    for (final f in floats?.visible ?? const []) {
      _drawFloat(
        canvas,
        '−${formatMen(f.men)}',
        toScreen(f.at),
        f.t,
        s,
        side: f.halo,
        dx: f.dx,
      );
    }

    // 5. On top of everything: the dragged armies' note, by the pointer.
    final preview = drag;
    final note = preview?.note;
    if (preview != null && note != null) {
      _drawNote(canvas, note, preview.pointer);
    }
  }

  /// A trench under [box]: a brown zigzag as wide as the box, just below
  /// it, from faint ([dug] near 0) to dark (fully dug in).
  void _drawTrench(Canvas canvas, Rect box, double dug, double s) {
    final y = box.bottom + 3 * s;
    final teeth = 6;
    final step = box.width / teeth;
    final path = Path()..moveTo(box.left, y);
    for (var i = 1; i <= teeth; i++) {
      path.lineTo(box.left + i * step, y + (i.isOdd ? 3 : 0) * s);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.brown.shade700.withValues(alpha: 0.3 + 0.7 * dug)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * s
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Where [barrage]'s target is: the army fired at, or the city whose
  /// garrison is; null if the army is gone.
  Point? _targetSpot(Barrage barrage) {
    final id = barrage.targetArmyId;
    if (id == null) return map.province(barrage.provinceId).city;
    final army = state.armies.where((a) => a.id == id).firstOrNull;
    return army == null ? null : positionOf(army, map);
  }

  /// A range disc of [radius] pixels around [c] in [color]: [alpha] at the
  /// centre, fading evenly to nothing at the edge (as the damage falls),
  /// with a thin ring at half the range and a fainter one at its edge.
  void _drawRange(
    Canvas canvas,
    Offset c,
    double radius,
    Color color,
    double s, {
    required double alpha,
  }) {
    final disc = Rect.fromCircle(center: c, radius: radius);
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ],
        ).createShader(disc),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 * s;
    canvas.drawCircle(
      c,
      radius / 2,
      ring..color = color.withValues(alpha: alpha * 1.5),
    );
    canvas.drawCircle(c, radius, ring..color = color.withValues(alpha: alpha));
  }

  /// What [ownerId]'s guns really reach from [from], [height] metres high:
  /// the roads in amber as far as they do, stronger the more harm; and a
  /// ring around each enemy in range: a city (its garrison, or an army
  /// in it), or an army's spot.
  void _drawReached(
    Canvas canvas,
    MapLayout layout,
    Point from,
    double height,
    String ownerId,
    double s,
  ) {
    for (final road in map.roads) {
      for (final span in reachOn(road, from, height)) {
        final parts = math.max(1, (span.length / 0.5).ceil());
        Point at(double part) => pointOnRoad(
          road,
          road.provinceA,
          span.fromKm + span.length * part / parts,
        );
        for (var i = 0; i < parts; i++) {
          final km = span.fromKm + span.length * (i + 0.5) / parts;
          final harm = rangeFactor(
            from.distanceTo(at(i + 0.5)),
            range: gunRangeAt(height - heightAt(road, km)),
          );
          canvas.drawLine(
            layout.toScreen(at(i.toDouble())),
            layout.toScreen(at(i + 1.0)),
            Paint()
              ..color = _reachColor.withValues(alpha: 0.25 + 0.5 * harm)
              ..strokeWidth = 9 * s,
          );
        }
      }
    }
    final ring = Paint()
      ..color = _reachColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * s;
    final armies = {for (final a in state.armies) a.id: a};
    final rings = <(Offset, double)>{};
    for (final t in targetsFrom(state, map, from, ownerId, height: height)) {
      final target = armies[t.armyId];
      if (target != null && target.roadId != null) {
        rings.add((layout.toScreen(positionOf(target, map)), 9 * s));
      } else {
        final city = map.province(t.provinceId);
        rings.add((layout.toScreen(city.city), layout.radiusOf(city) + 5 * s));
      }
    }
    for (final (center, radius) in rings) {
      canvas.drawCircle(center, radius, ring);
    }
  }

  /// Fire from [from] to [to] in [color], at [strength] (0 to 1: the share
  /// of full damage): a dashed arc bowed upward whose dashes run toward the
  /// target as [fire] goes by, and a puff growing and fading at the target.
  void _drawFire(
    Canvas canvas,
    Offset from,
    Offset to,
    Color color,
    double strength,
    double s,
  ) {
    final d = to - from;
    if (d.distance < 1) return;
    // The arc bows by a quarter of its length, upward on screen.
    var normal = Offset(-d.dy, d.dx) / d.distance;
    if (normal.dy > 0) normal = -normal;
    final control = from + d / 2 + normal * d.distance * 0.25;
    final arc = Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo(control.dx, control.dy, to.dx, to.dy);
    final phase = fire?.value ?? 0;
    final dash = 6 * s;
    final period = dash + 5 * s;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (1.5 + 2.5 * strength) * s
      ..color = color.withValues(alpha: 0.5 + 0.5 * strength);
    for (final metric in arc.computeMetrics()) {
      for (var at = phase * period - period; at < metric.length; at += period) {
        final start = math.max(0.0, at);
        final end = math.min(metric.length, at + dash);
        if (end > start) canvas.drawPath(metric.extractPath(start, end), paint);
      }
    }
    // The puff: a burst at the target, twice per turn of [fire].
    final burst = (phase * 2) % 1;
    final size = (3 + 5 * strength) * s;
    canvas.drawCircle(
      to,
      size * (0.4 + burst),
      Paint()..color = Colors.orange.withValues(alpha: 0.8 * (1 - burst)),
    );
    canvas.drawCircle(
      to,
      size * 0.35,
      Paint()..color = Colors.deepOrange.withValues(alpha: 0.9),
    );
  }

  /// [text] (men killed) in bold, rising from [at] and fading as [t] goes
  /// from 0 to 1: red with a white halo (guns at range), or white with a
  /// halo of [side]'s colour (a battle side), shifted [dx] numbers' widths
  /// sideways so a battle's sides stand apart.
  void _drawFloat(
    Canvas canvas,
    String text,
    Offset at,
    double t,
    double s, {
    Color? side,
    double dx = 0,
  }) {
    final alpha = t < 0.6 ? 1.0 : 1 - (t - 0.6) / 0.4; // fades at the end
    TextPainter paint(Paint? halo) => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 12 * s,
          fontWeight: FontWeight.bold,
          foreground: halo,
          color: halo != null
              ? null
              : (side == null ? Colors.red.shade700 : Colors.white).withValues(
                  alpha: alpha,
                ),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final halo = paint(
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = (side == null ? 3 : 4) * s
        ..color = (side ?? Colors.white).withValues(alpha: alpha * 0.9),
    );
    final fill = paint(null);
    // From just above the spot, up some 28 px; a battle's sides apart.
    final topLeft =
        at +
        Offset(
          -fill.width / 2 + dx * (fill.width + 8 * s),
          -fill.height - (8 + 28 * t) * s,
        );
    halo.paint(canvas, topLeft);
    fill.paint(canvas, topLeft);
  }

  /// [note] in a dark box, just above and right of [pointer].
  void _drawNote(Canvas canvas, String note, Offset pointer) {
    final text = TextPainter(
      text: TextSpan(
        text: note,
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final topLeft = pointer + Offset(14, -14 - text.height);
    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        topLeft.dx - 6,
        topLeft.dy - 3,
        text.width + 12,
        text.height + 6,
      ),
      const Radius.circular(4),
    );
    canvas.drawRRect(box, Paint()..color = Colors.black87);
    text.paint(canvas, topLeft);
  }

  /// [army]'s planned route if it is moving: a line [width] × s wide in its
  /// owner's colour, at [alpha] opacity, from where it is through its stops
  /// to where it goes. With [stops], each stop before the last is marked
  /// with a dot.
  void _drawRoute(
    Canvas canvas,
    Army army,
    Offset Function(Point) toScreen,
    double s, {
    required double alpha,
    required double width,
    bool stops = false,
  }) {
    if (!army.moving) return;
    _drawRouteLine(canvas, army, toScreen, s, alpha: alpha, width: width);
    if (!stops) return;
    final legs = legsOf(army, state, map);
    final color = colorOf(state, army.ownerId);
    for (final leg in legs.take(legs.length - 1)) {
      final c = toScreen(positionOf(atRouteEnd(leg, map), map));
      canvas.drawCircle(c, 3.5 * s, Paint()..color = _paper);
      canvas.drawCircle(
        c,
        3.5 * s,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * s,
      );
    }
  }

  void _drawRouteLine(
    Canvas canvas,
    Army army,
    Offset Function(Point) toScreen,
    double s, {
    required double alpha,
    required double width,
  }) {
    final points = plannedRouteOf(army, state, map).map(toScreen).toList();
    final route = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      route.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      route,
      Paint()
        ..color = colorOf(state, army.ownerId).withValues(alpha: alpha)
        ..strokeWidth = width * s
        ..strokeCap = StrokeCap.round
        // Smooth corners at the bends.
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
  }

  /// A city icon's box, in pixels at zoom 1.
  static const _iconBox = 11.0;

  /// [icon]: a white glyph on a disc of its colour centred on [c]; while
  /// being built, a ring around it fills with its progress.
  void _drawIcon(Canvas canvas, CityIcon icon, Offset c, double s) {
    final r = _iconBox * s / 2;
    canvas.drawCircle(c, r, Paint()..color = icon.color);
    if (icon.progress case final done?) {
      final ring = Rect.fromCircle(center: c, radius: r + 1.5 * s);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * s;
      canvas.drawArc(ring, 0, 2 * math.pi, false, stroke..color = _paper);
      canvas.drawArc(
        ring,
        -math.pi / 2, // from the top, clockwise
        2 * math.pi * done,
        false,
        stroke..color = icon.color,
      );
    }
    final glyph = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.icon.codePoint),
        style: TextStyle(
          fontFamily: icon.icon.fontFamily,
          package: icon.icon.fontPackage,
          fontSize: (_iconBox - 3) * s,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    glyph.paint(canvas, c - Offset(glyph.width / 2, glyph.height / 2));
    // Its level: a small number at the top right, outlined to stand out.
    if (icon.level case final level?) {
      final at = c + Offset(r * 0.8, -r * 1.1);
      for (final outline in [true, false]) {
        final digit = TextPainter(
          text: TextSpan(
            text: '$level',
            style: TextStyle(
              fontSize: 8 * s,
              fontWeight: FontWeight.bold,
              foreground: outline
                  ? (Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = 2 * s
                      ..color = Colors.white)
                  : (Paint()..color = icon.color),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        digit.paint(canvas, at - Offset(digit.width / 2, digit.height / 2));
      }
    }
  }

  /// A small rounded box with [label] in it, centred on [center]; for an
  /// army, its unit [symbol] (style and kind) before the text.
  void _drawBadge(
    Canvas canvas,
    String label,
    Offset center,
    double s, {
    required Color fill,
    required Color textColor,
    required Color border,
    required double borderWidth,
    (UnitSymbolStyle, UnitKind)? symbol,
  }) {
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: textColor,
          fontSize: 10 * s,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // The size army boxes are placed with (see placeLabels).
    final room = symbol == null ? 0.0 : symbolWidth(symbol.$1, symbol.$2);
    final size = badgeSize(label, s, symbol: room);
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: size.width, height: size.height),
      Radius.circular(3 * s),
    );
    canvas.drawRRect(box, Paint()..color = fill);
    canvas.drawRRect(
      box,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );
    // The symbol at the left, the text centred in the room after it.
    if (symbol != null) {
      final left = box.outerRect.left + 4 * s;
      paintUnitSymbol(
        canvas,
        symbol.$1,
        symbol.$2,
        Offset(left, center.dy),
        s,
        textColor,
      );
    }
    final shift = Offset(room * s / 2, 0);
    text.paint(
      canvas,
      center + shift - Offset(text.width / 2, text.height / 2),
    );
  }

  /// One letter, centred in the city's circle.
  void _drawLetter(Canvas canvas, String letter, Offset center, double radius) {
    final text = TextPainter(
      text: TextSpan(
        text: letter,
        style: TextStyle(
          color: Colors.white,
          fontSize: radius, // the letter grows with the circle
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
  }

  /// The province's name (and height), centred under its city's circle.
  void _drawName(
    Canvas canvas,
    MapLayout layout,
    MapProvince province,
    Offset center,
    double radius,
  ) {
    final label = cityNameText(layout, province, color: _ink);

    final topLeft = center + Offset(-label.width / 2, radius + 4);
    // A light rounded box behind the name, so roads don't cross the text.
    // The same box army boxes keep clear of (see cityNameRect).
    final box = RRect.fromRectAndRadius(
      cityNameRect(layout, province),
      const Radius.circular(3),
    );
    canvas.drawRRect(box, Paint()..color = _paper);
    label.paint(canvas, topLeft);
  }

  /// The track of [railway] that isn't of the player's gauge.
  List<KmSpan> _otherGauge(Railway railway) {
    final player = state.players.where((p) => p.id == playerId).firstOrNull;
    return player == null ? const [] : trackNotOf(railway, player.gauge);
  }

  /// A railway along a road's [line], from [from] to [to] pixels: its
  /// sleepers, across the road (so its holder's colour still shows), purple
  /// where it is of [otherGauge] than the player's. [damaged]: small red
  /// crosses, further apart, with purple sleepers between them there.
  void _paintTrack(
    Canvas canvas,
    PathMetric line,
    double from,
    double to,
    double s, {
    required bool damaged,
    required bool Function(double px) otherGauge,
  }) {
    Paint stroke(Color color) => Paint()
      ..color = color
      ..strokeWidth = 1.5 * s
      ..style = PaintingStyle.stroke;
    final own = stroke(_ink);
    final other = stroke(
      dark ? Colors.purpleAccent.shade100 : Colors.purple.shade600,
    );
    final broken = stroke(Colors.red.shade700);

    void sleeper(double px, Paint paint) {
      final at = line.getTangentForOffset(px);
      if (at == null) return;
      final across = Offset(-at.vector.dy, at.vector.dx) * (4 * s);
      canvas.drawLine(at.position - across, at.position + across, paint);
    }

    // At the same spots along the road whatever the span, so they don't
    // slide as track is laid.
    final gap = (damaged ? 10 : 6) * s;
    for (var i = (from / gap).ceil(); i * gap <= to; i++) {
      final px = i * gap;
      if (!damaged) {
        sleeper(px, otherGauge(px) ? other : own);
        continue;
      }
      final at = line.getTangentForOffset(px);
      if (at == null) break;
      final along = at.vector * (3 * s);
      final across = Offset(-at.vector.dy, at.vector.dx) * (3 * s);
      final (a, b) = (along + across, along - across);
      canvas.drawLine(at.position - a, at.position + a, broken);
      canvas.drawLine(at.position - b, at.position + b, broken);
      final between = px + gap / 2;
      if (between <= to && otherGauge(between)) sleeper(between, other);
    }
  }

  @override
  bool shouldRepaint(MapPainter oldDelegate) =>
      oldDelegate.map != map ||
      oldDelegate.state != state ||
      oldDelegate.transform != transform ||
      oldDelegate.selectedArmyId != selectedArmyId ||
      oldDelegate.selectedProvinceId != selectedProvinceId ||
      !setEquals(oldDelegate.selectedGroupIds, selectedGroupIds) ||
      !setEquals(oldDelegate.hoveredArmyIds, hoveredArmyIds) ||
      oldDelegate.playerId != playerId ||
      oldDelegate.drag != drag ||
      oldDelegate.dark != dark ||
      oldDelegate.symbols != symbols ||
      oldDelegate.fire != fire ||
      oldDelegate.floats != floats;
}

/// One small icon by a city: what it shows, on which colour, for the
/// building being built its progress (0 to 1; null: none), and for a
/// building with levels its level (null: none shown).
typedef CityIcon = ({IconData icon, Color color, double? progress, int? level});

/// The mark on the box of an army on a forced march.
final CityIcon forcedMarchIcon = (
  icon: Icons.directions_run,
  color: Colors.orange.shade800,
  progress: null,
  level: null,
);

/// The mark on the box of our army whose guns fire at will.
final CityIcon atWillIcon = (
  icon: Icons.gps_fixed,
  color: Colors.red.shade700,
  progress: null,
  level: null,
);

/// The mark on the box of our army whose guns hold their fire.
final CityIcon holdFireIcon = (
  icon: Icons.block,
  color: Colors.grey.shade600,
  progress: null,
  level: null,
);

/// The icons drawn by [provinceId]'s city, left to right: its buildings
/// (green working, grey damaged, orange with a ring while being built or
/// repaired, with their level; queued or missing ones are left to the
/// panel), and an orange
/// warning if it may rebel against [playerId].
List<CityIcon> cityIcons(
  GameState state,
  String provinceId, {
  String? playerId,
}) {
  final p = state.provinces[provinceId]!;
  return [
    for (final b in Building.values)
      if (buildingStatus(state, provinceId, b) case final status
          when status == BuildingStatus.built ||
              status == BuildingStatus.damaged ||
              status == BuildingStatus.unpaid ||
              status == BuildingStatus.building)
        (
          icon: buildingIcons[b]!,
          color: statusColors[status]!,
          progress: status == BuildingStatus.building
              ? constructionProgress(state, provinceId)
              : null,
          level: maxLevel[b]! > 1 && p.levelOf(b) > 0 ? p.levelOf(b) : null,
        ),
    if (playerId != null &&
        p.ownerId == playerId &&
        rebelChance(state, provinceId) > 0)
      (
        icon: Icons.warning,
        color: Colors.deepOrange,
        progress: null,
        level: null,
      ),
  ];
}

/// Armies being dragged: [armies] as they would be after the order their
/// drop gives (empty: no order there), [gunners] those with guns, as they
/// are now, [pointer] where the pointer is, and [note] what to show by it
/// (null: nothing).
typedef DragPreview = ({
  List<Army> armies,
  List<Army> gunners,
  Offset pointer,
  String? note,
});
