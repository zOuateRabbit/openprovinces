import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import 'details.dart' show formatMen;
import 'map_layout.dart';
import 'unit_symbols.dart';

/// One army box on the map: an army, or a group of one player's armies too
/// close together to get a box each, joined to where they are by a line.
class ArmyLabel {
  ArmyLabel({
    required this.armies,
    required this.key,
    required this.anchor,
    required this.anchorRadius,
    required this.box,
    required this.text,
    this.kind = UnitKind.infantry,
  });

  /// One army, or a group: all of one owner, the first one placed first.
  final List<Army> armies;

  /// Identifies the label from one frame to the next: its armies' ids.
  final String key;

  /// Where the armies are: the dot on a road, or their city's centre.
  final Offset anchor;

  /// The dot's radius on a road, the city circle's radius in a city: the
  /// line to the box starts at that distance from [anchor].
  final double anchorRadius;

  /// Where the box is drawn, in pixels.
  final Rect box;

  /// What the box says: "10k", or "3 · 25k" for a group.
  final String text;

  /// What its armies are made of: the symbol drawn before [text].
  final UnitKind kind;

  String get ownerId => armies.first.ownerId;
  bool get isGroup => armies.length > 1;
  int get men => armies.fold(0, (n, a) => n + troopCount(a.units));

  /// Where the line to the box starts: the edge of the dot or of the city
  /// circle, on the side of the box.
  Offset get lineStart {
    final toBox = box.center - anchor;
    if (toBox.distance == 0) return anchor;
    return anchor + toBox / toBox.distance * anchorRadius;
  }
}

/// The slot each label had in the last frame, so boxes stay where they are
/// while that spot is free, instead of jumping around as armies move.
class LabelMemory {
  final _slots = <String, int>{};

  /// The labels placed last (the ones on screen), for clicks and hovering.
  List<ArmyLabel> labels = const [];
}

/// The label under [pos]: its box, or its dot on a road (a little wider
/// than drawn, to be easy to hit). The first placed wins (they are drawn
/// last, on top).
ArmyLabel? labelAt(List<ArmyLabel> labels, Offset pos, double symbolScale) {
  for (final label in labels) {
    if (label.box.inflate(2).contains(pos)) return label;
    final onRoad = label.armies.first.roadId != null;
    final dotReach = (armyDotRadius + 3) * symbolScale;
    if (onRoad && (label.anchor - pos).distance <= dotReach) return label;
  }
  return null;
}

/// Radius of an army's dot on a road, before symbolScale.
const armyDotRadius = 3.0;

/// One owner's dots closer than this (pixels, before symbolScale) share a
/// box.
const groupDistance = 12.0;

/// Slot directions around the anchor, tried in this order: the corners
/// first (top right as before), then the sides.
const _directions = [
  Offset(1, -1),
  Offset(-1, -1),
  Offset(1, 1),
  Offset(-1, 1),
  Offset(1, 0),
  Offset(-1, 0),
  Offset(0, -1),
  Offset(0, 1),
];

/// Gap (pixels, before symbolScale) between the anchor and a box, and
/// between two boxes of the same direction.
const _gap = 4.0;

/// Rings of slots: every direction next to the anchor, then every
/// direction one box further out, and so on.
const _rings = 3;

const _slotCount = 8 * _rings; // 8 = _directions.length

/// A box for every army in [state], placed so that no two overlap, nor
/// cover a city, its name, its garrison or its battle swords, when there is
/// room. The selected army is placed first, then [playerId]'s, then the
/// biggest. Pass the same [memory] every frame to keep boxes still. Each
/// box has room for its unit symbol, drawn in [symbols].
List<ArmyLabel> placeLabels(
  MapLayout layout,
  GameState state, {
  String? selectedArmyId,
  String? playerId,
  LabelMemory? memory,
  UnitSymbolStyle symbols = UnitSymbolStyle.military,
}) {
  final s = layout.symbolScale;

  // 1. Groups: each army joins the first group of its owner whose anchor is
  //    close enough, or starts a new one.
  final groups = <_Group>[];
  for (final army in state.armies) {
    final (anchor, radius) = _anchorOf(layout, army);
    final group = groups
        .where(
          (g) =>
              g.ownerId == army.ownerId &&
              (g.anchor - anchor).distance < groupDistance * s,
        )
        .firstOrNull;
    if (group != null) {
      group.armies.add(army);
    } else {
      groups.add(_Group([army], anchor, radius));
    }
  }

  // 2. Who is placed first: the selection, then ours, then the biggest
  //    (ties: list order, so the result never varies).
  int rank(_Group g) => g.armies.any((a) => a.id == selectedArmyId)
      ? 0
      : g.ownerId == playerId
      ? 1
      : 2;
  final order = [for (var i = 0; i < groups.length; i++) i]
    ..sort((a, b) {
      final byRank = rank(groups[a]).compareTo(rank(groups[b]));
      if (byRank != 0) return byRank;
      final byMen = groups[b].men.compareTo(groups[a].men);
      return byMen != 0 ? byMen : a.compareTo(b);
    });

  // 3. Each box takes its last slot if still free, else the first free
  //    one; if none is free, its last slot (or the first) anyway. Free:
  //    covering nothing, and wholly on screen (not cut by the map's edge).
  final taken = obstacles(layout, state);
  final slots = <String, int>{};
  final labels = <ArmyLabel>[];
  for (final i in order) {
    final g = groups[i];
    // "10k", "2 · 18k", after the symbol of what they are made of.
    final text = g.armies.length == 1
        ? formatMen(g.men)
        : '${g.armies.length} · ${formatMen(g.men)}';
    final kind = kindOf(g.armies);
    final size = badgeSize(text, s, symbol: symbolWidth(symbols, kind));
    Rect boxIn(int slot) => _boxAt(g.anchor, g.anchorRadius, size, slot, s);

    final previous = memory?._slots[g.key];
    final slot = [?previous, for (var k = 0; k < _slotCount; k++) k].firstWhere(
      (k) => layout.shows(boxIn(k)) && !taken.any((o) => o.hits(boxIn(k))),
      orElse: () => previous ?? 0,
    );
    final box = boxIn(slot);
    taken.add(Obstacle.rect(box));
    slots[g.key] = slot;
    labels.add(
      ArmyLabel(
        armies: g.armies,
        key: g.key,
        anchor: g.anchor,
        anchorRadius: g.anchorRadius,
        box: box,
        text: text,
        kind: kind,
      ),
    );
  }

  // Only the labels of this frame are remembered.
  if (memory != null) {
    memory._slots
      ..clear()
      ..addAll(slots);
    memory.labels = labels;
  }
  return labels;
}

/// What army boxes must not cover: every city's circle and name, and its
/// garrison badge and battle swords when it has them.
List<Obstacle> obstacles(MapLayout layout, GameState state) {
  return [
    for (final p in layout.map.provinces) ...[
      Obstacle.circle(layout.toScreen(p.city), layout.radiusOf(p)),
      Obstacle.rect(cityNameRect(layout, p)),
      if (troopCount(state.provinces[p.id]!.garrison) > 0)
        Obstacle.rect(garrisonRect(layout, p, state)),
      if (battleIn(state, p.id) != null) Obstacle.rect(swordsRect(layout, p)),
    ],
    for (final b in state.battles)
      if (b.roadId != null) Obstacle.rect(roadSwordsRect(layout, b)),
  ];
}

/// Something army boxes must not cover: a rectangle, or a city's circle
/// (tested as a circle: a box at its diagonal touches its bounding square,
/// not the circle).
class Obstacle {
  Obstacle.rect(Rect this.rect) : center = null, radius = 0;
  Obstacle.circle(Offset this.center, this.radius) : rect = null;

  final Rect? rect;
  final Offset? center;
  final double radius;

  /// Whether [box] overlaps this obstacle.
  bool hits(Rect box) {
    final c = center;
    if (c == null) return rect!.overlaps(box);
    // The point of the box nearest to the centre, inside the circle?
    final nearest = Offset(
      c.dx.clamp(box.left, box.right),
      c.dy.clamp(box.top, box.bottom),
    );
    return (nearest - c).distance < radius;
  }
}

/// A city's name, with its height in small after it ("Midvale 400 m") on a
/// map that has heights; measured, ready to paint in [color].
TextPainter cityNameText(MapLayout layout, MapProvince p, {Color? color}) {
  final s = layout.symbolScale;
  return TextPainter(
    text: TextSpan(
      text: p.name,
      style: TextStyle(
        color: color,
        fontSize: 12 * s,
        fontWeight: p.isCapital ? FontWeight.bold : FontWeight.normal,
      ),
      children: [
        if (layout.map.hasHeights)
          TextSpan(
            text: ' ${p.height.round()} m',
            style: TextStyle(fontSize: 9 * s, fontWeight: FontWeight.normal),
          ),
      ],
    ),
    textDirection: TextDirection.ltr,
  )..layout();
}

/// The box behind a city's name, under its circle (as the painter draws it).
Rect cityNameRect(MapLayout layout, MapProvince p) {
  final text = cityNameText(layout, p);
  final center = layout.toScreen(p.city);
  final topLeft = center + Offset(-text.width / 2, layout.radiusOf(p) + 4);
  return (topLeft & text.size).inflate(2);
}

/// The garrison badge, centred at the top left of the city's circle.
Rect garrisonRect(MapLayout layout, MapProvince p, GameState state) {
  final men = troopCount(state.provinces[p.id]!.garrison);
  final center =
      layout.toScreen(p.city) + const Offset(-1, -1) * layout.radiusOf(p);
  final size = badgeSize(formatMen(men), layout.symbolScale);
  return Rect.fromCenter(
    center: center,
    width: size.width,
    height: size.height,
  );
}

/// The battle swords, centred at the bottom right of the city's circle.
Rect swordsRect(MapLayout layout, MapProvince p) {
  final center =
      layout.toScreen(p.city) + const Offset(1, 0.7) * layout.radiusOf(p);
  return Rect.fromCircle(center: center, radius: 8 * layout.symbolScale);
}

/// The swords of road battle [battle], centred on its spot.
Rect roadSwordsRect(MapLayout layout, Battle battle) => Rect.fromCircle(
  center: layout.toScreen(battleSpot(battle, layout.map)),
  radius: 8 * layout.symbolScale,
);

/// The size of a badge (army box, garrison) showing [label]: its text at
/// 10 × [s] bold, with 4 × [s] of room left and right, 1 × [s] above and
/// below (as the painter draws it); and for an army box [symbol] × [s]
/// more, for its unit symbol before the text.
Size badgeSize(String label, double s, {double symbol = 0}) {
  final text = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(fontSize: 10 * s, fontWeight: FontWeight.bold),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  return Size(text.width + (8 + symbol) * s, text.height + 2 * s);
}

/// Where [army] is drawn from: its dot on the road, or its city's centre;
/// and the radius its line starts at.
(Offset, double) _anchorOf(MapLayout layout, Army army) {
  final at = layout.toScreen(positionOf(army, layout.map));
  if (army.roadId != null) return (at, armyDotRadius * layout.symbolScale);
  return (at, layout.radiusOf(layout.map.province(army.provinceId)));
}

/// The box of [size] in [slot] around an anchor at [anchor] of [radius]: a
/// gap away from it in that slot's direction, its near edge or corner
/// toward the anchor; in ring 2, one box (and a gap) further out, etc.
Rect _boxAt(Offset anchor, double radius, Size size, int slot, double s) {
  final direction = _directions[slot % _directions.length];
  final ring = slot ~/ _directions.length; // 0 = next to the anchor
  final gap = _gap * s;
  final unit = direction / direction.distance;
  final sign = Offset(direction.dx.sign, direction.dy.sign);
  final center =
      anchor +
      unit * (radius + gap) +
      Offset(sign.dx * size.width / 2, sign.dy * size.height / 2) +
      Offset(
        sign.dx * ring * (size.width + gap),
        sign.dy * ring * (size.height + gap),
      );
  return Rect.fromCenter(
    center: center,
    width: size.width,
    height: size.height,
  );
}

/// Armies sharing a box while being grouped.
class _Group {
  _Group(this.armies, this.anchor, this.anchorRadius);

  final List<Army> armies;
  final Offset anchor;
  final double anchorRadius;

  String get ownerId => armies.first.ownerId;
  int get men => armies.fold(0, (n, a) => n + troopCount(a.units));
  String get key => [for (final a in armies) a.id].join(',');
}
