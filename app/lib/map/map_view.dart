import 'dart:math' as math;

import 'package:engine/engine.dart';
import 'package:flutter/gestures.dart' // not in material_ui
    show PointerScrollEvent, kDoubleTapTimeout;
import 'package:flutter/scheduler.dart' show Ticker; // not in material_ui
import 'package:flutter/services.dart' // not in material_ui
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../game/game_controller.dart';
import '../game/resource_bar.dart' show shellsNote, shellsOutlook;
import 'army_drag.dart';
import 'army_labels.dart';
import 'circle_drag.dart';
import 'details.dart'
    show coverNote, destinationName, formatDuration, formatMen;
import 'fire_floats.dart';
import 'hover_card.dart';
import 'land.dart';
import 'map_layout.dart';
import 'map_painter.dart';
import 'player_colors.dart' show playerName;
import '../settings.dart' show unitSymbols;

/// Shows a game in the graph view, filling the space it's given.
/// Hovering an army, a city or a road shows its details in the side panel;
/// clicking selects, and gives orders to the selected army.
class MapView extends StatefulWidget {
  const MapView({super.key, required this.game});

  /// The running game: map, state, selection and orders.
  final GameController game;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> with TickerProviderStateMixin {
  /// Zoom and pan: InteractiveViewer writes them, the painter reads them.
  final _transform = TransformationController();

  /// Moves the fire arcs' dashes and puffs: runs, again and again, only
  /// while guns fire and the game isn't paused (see [_animateFire]).
  late final AnimationController _fire = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  /// Starts or stops [_fire] to match the game, and starts [_floatTicker]
  /// when men may be falling (it stops itself).
  void _animateFire() {
    final game = widget.game;
    final firing = game.state.barrages.isNotEmpty && !game.paused;
    if (firing && !_fire.isAnimating) {
      _fire.repeat();
    } else if (!firing && _fire.isAnimating) {
      _fire.stop();
    }
    if (_killing && !_floatTicker.isActive) _floatTicker.start();
  }

  /// Whether men may be falling: guns firing or battles going on, and the
  /// game running.
  bool get _killing {
    final state = widget.game.state;
    return !widget.game.paused &&
        (state.barrages.isNotEmpty || state.battles.isNotEmpty);
  }

  /// The men killed by guns at range and in battles, as numbers rising
  /// from where they fell.
  final _floats = FireFloats();

  /// Real time for [_floats]: what earlier runs of [_floatTicker] counted,
  /// plus the current run's elapsed time.
  Duration _floatTime = Duration.zero, _floatRun = Duration.zero;

  /// Runs every frame while men may be falling or numbers are in the air
  /// (even when paused, so they finish rising), then stops.
  late final Ticker _floatTicker = createTicker((elapsed) {
    _floatRun = elapsed;
    final game = widget.game;
    _floats.tick(game.state, game.map, _floatTime + elapsed);
    if (!_killing && !_floats.isNotEmpty) {
      _floatTicker.stop();
      _floatTime += _floatRun; // the next run goes on from here
      _floatRun = Duration.zero;
    }
  });

  /// Where army boxes were last frame, and the labels on screen: the
  /// painter writes it, clicks and hovering read it.
  final _labels = LabelMemory();

  /// Drives camera glides (see [_glideTo]).
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: glideTime,
  )..addListener(() => _transform.value = _glideTween!.evaluate(_glideCurve));
  late final _glideCurve = CurvedAnimation(
    parent: _glide,
    curve: Curves.easeInOut,
  );
  Matrix4Tween? _glideTween;

  /// How long a camera glide takes.
  static const glideTime = Duration(milliseconds: 400);

  /// Moves the camera smoothly from where it is to [target] (a zoom/pan
  /// matrix, as InteractiveViewer keeps it).
  void _glideTo(Matrix4 target, {Duration duration = glideTime}) {
    _glideTween = Matrix4Tween(begin: _transform.value.clone(), end: target);
    _glide.duration = duration;
    _glide.forward(from: 0);
  }

  /// How long the glide of one mouse-wheel step takes: short, so the map
  /// follows the wheel closely.
  static const wheelGlideTime = Duration(milliseconds: 150);

  /// Set by a wheel step, so the interaction InteractiveViewer starts for
  /// the same event doesn't stop the glide the step began.
  bool _wheeling = false;

  /// How much the wheel zooms: ×e for each this many pixels of scroll, as
  /// InteractiveViewer did (a mouse notch sends 20 per line scrolled).
  static const wheelScale = 200.0;

  /// The mouse wheel turned by [dy] pixels (up: negative, zooms in) with
  /// the pointer at [pos]: a short glide to the new zoom, around [pos].
  /// Steps that come before the last glide ends add to where it goes.
  void _wheel(Size size, Offset pos, double dy) {
    final gliding = _glide.isAnimating && _glideTween != null;
    final from = gliding ? _glideTween!.end! : _transform.value;
    final zoom = from.getMaxScaleOnAxis();
    final t = from.getTranslation();
    final pan = Offset(t.x, t.y);
    final wanted = zoom * math.exp(-dy / wheelScale);
    final factor = wanted.clamp(1.0, maxZoom) / zoom;
    if (factor == 1) return; // at the limit already
    _glideTo(
      _camera(size, zoom * factor, pos - (pos - pan) * factor),
      duration: wheelGlideTime,
    );
  }

  /// Back to the whole map.
  void _home() => _glideTo(Matrix4.identity());

  /// The most InteractiveViewer lets you zoom in (1 = the whole map).
  static const maxZoom = 8.0;

  /// The camera matrix for [zoom] and [pan], with the pan kept so the map
  /// still fills the view (as InteractiveViewer keeps it).
  Matrix4 _camera(Size size, double zoom, Offset pan) {
    final z = zoom.clamp(1.0, maxZoom);
    final x = pan.dx.clamp(size.width * (1 - z), 0.0);
    final y = pan.dy.clamp(size.height * (1 - z), 0.0);
    return Matrix4.diagonal3Values(z, z, 1)..setTranslationRaw(x, y, 0);
  }

  /// Zooms in ×2 (up to [maxZoom]) around [pos], which stays put.
  void _zoomInAt(Size size, Offset pos) {
    final layout = _layout(size);
    final factor = (layout.zoom * 2).clamp(1.0, maxZoom) / layout.zoom;
    _glideTo(
      _camera(size, layout.zoom * factor, pos - (pos - layout.pan) * factor),
    );
  }

  /// Zoom used when a list asks to look at something while the whole map
  /// shows (see [_lookAt]).
  static const lookZoom = 3.0;

  /// The map's size at the last build: for requests from outside it.
  Size? _size;

  /// A list asked to look at a spot: glide there if it isn't in view,
  /// keeping the zoom; from the whole map, zoom in to [lookZoom].
  void _lookAt() {
    final spot = widget.game.lookTarget;
    final size = _size;
    if (spot == null || size == null) return;
    final layout = _layout(size);
    final zoomed = layout.zoom > 1.01;
    final onScreen = layout.toScreen(spot);
    final inner = (Offset.zero & size).deflate(size.shortestSide * 0.1);
    if (zoomed && inner.contains(onScreen)) return; // already in view
    final zoom = zoomed ? layout.zoom : lookZoom;
    // Where the spot is at zoom 1, then the pan that puts it in the middle.
    final base = MapLayout(widget.game.map, size).toScreen(spot);
    _glideTo(_camera(size, zoom, size.center(Offset.zero) - base * zoom));
  }

  @override
  void initState() {
    super.initState();
    widget.game.lookRequests.addListener(_lookAt);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didUpdateWidget(MapView old) {
    super.didUpdateWidget(old);
    if (old.game != widget.game) {
      old.game.lookRequests.removeListener(_lookAt);
      widget.game.lookRequests.addListener(_lookAt);
    }
  }

  /// When and where the last click was: a second one soon after, close by,
  /// is a double-click.
  final _sinceClick = Stopwatch();
  Offset? _lastClick;

  /// Whether a click at [pos] now makes a double-click with the last one.
  bool _isDoubleClick(Offset pos) {
    final last = _lastClick;
    final isDouble =
        last != null &&
        _sinceClick.isRunning &&
        _sinceClick.elapsed <= kDoubleTapTimeout &&
        (pos - last).distance <= doubleClickSlop;
    _lastClick = isDouble ? null : pos; // a third click starts again
    _sinceClick
      ..reset()
      ..start();
    return isDouble;
  }

  /// How far (pixels) apart two clicks can be and still be a double-click.
  static const doubleClickSlop = 20.0;

  /// The map's keys, wherever the keyboard focus is: Home for the whole
  /// map. (The game's keys are in MapScreen.)
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.home) {
      return false; // not ours: let others have it
    }
    _home();
    return true;
  }

  /// Where the mouse is over the map, for the hover card; null when off.
  Offset? _pointer;

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    widget.game.lookRequests.removeListener(_lookAt);
    _glideCurve.dispose();
    _glide.dispose();
    _fire.dispose();
    _floatTicker.dispose();
    _floats.dispose();
    _transform.dispose(); // controllers must be released
    super.dispose();
  }

  /// What is under [pos]: an Army, a group box's `List<Army>`, a road
  /// Battle (its swords), a MapProvince, a Road, or null. Armies first:
  /// their boxes are drawn on top.
  Object? _hitAt(Size size, Offset pos) {
    final layout = _layout(size);
    final label = labelAt(_labels.labels, pos, layout.symbolScale);
    if (label != null) return label.isGroup ? label.armies : label.armies.first;
    for (final b in widget.game.state.battles) {
      if (b.roadId != null && roadSwordsRect(layout, b).contains(pos)) return b;
    }
    return layout.provinceAt(pos) ?? layout.roadAt(pos);
  }

  /// The side panel shows what the pointer is on (see GameController.hover).
  void _hover(Size size, Offset pos) => widget.game.hover(_hitAt(size, pos));

  /// The layout now: built at each use, so hit testing follows the current
  /// zoom and pan.
  MapLayout _layout(Size size) =>
      MapLayout.fromMatrix(widget.game.map, size, _transform.value);

  void _tap(Size size, Offset pos) {
    // The first click already did its work (select, order): the second
    // only zooms in.
    if (_isDoubleClick(pos)) return _zoomInAt(size, pos);
    final hit = _hitAt(size, pos);
    if (hit is List<Army>) return widget.game.clickOnGroup(hit);
    if (hit is Battle) {
      return widget.game.clickOnBattle(hit, addStop: _shift);
    }
    final spot = hit is Road ? _layout(size).roadSpotAt(pos) : null;
    widget.game.clickOn(
      army: hit is Army ? hit : null,
      province: hit is MapProvince ? hit : null,
      road: spot?.road,
      km: spot?.km,
      addStop: _shift,
    );
  }

  /// Whether Shift is held: a click or a drop then adds a stop.
  bool get _shift => HardwareKeyboard.instance.isShiftPressed;

  /// The armies being dragged (one, or a group box's), and where the
  /// pointer is: null when none.
  ({List<String> armyIds, Offset pointer})? _drag;

  /// The loop being drawn around armies; null when none.
  List<Offset>? _loop;

  /// Whether a press at [pos] starts a loop around armies: in the Select
  /// several mode anywhere, or with Shift held, off our own armies (there,
  /// it drags them to add a stop).
  bool _circlesFrom(Size size, Offset pos) =>
      widget.game.circling || (_shift && _ownArmiesAt(size, pos) == null);

  /// A [loop] was drawn: selects our armies in it. A single point: a click.
  void _circleEnd(Size size, List<Offset> loop) {
    setState(() => _loop = null);
    final game = widget.game;
    if (loop.length == 1) {
      if (game.circling) game.toggleCircling();
      return _tap(size, loop.single);
    }
    game.circle([
      for (final l in labelsInside(loop, _labels.labels, game.playerId))
        ...l.armies,
    ]);
  }

  /// Whether the mouse is over armies it could drag: a grab cursor.
  bool _overOwnArmy = false;

  /// The player's armies under [pos], to drag: a box (one army, or a
  /// group's), or the dot of one on a road. Null if none.
  List<Army>? _ownArmiesAt(Size size, Offset pos) {
    final game = widget.game;
    final s = _layout(size).symbolScale;
    final label = labelAt(_labels.labels, pos, s);
    if (label != null) {
      return label.ownerId == game.playerId ? label.armies : null;
    }
    for (final l in _labels.labels) {
      if (l.isGroup || l.ownerId != game.playerId) continue;
      if (l.armies.single.roadId == null) continue; // in a city: no dot
      if ((l.anchor - pos).distance <= l.anchorRadius + 6) return l.armies;
    }
    return null;
  }

  /// Where a drop at [pos] sends armies: a city, or a spot on a road.
  ({MapProvince? province, RoadSpot? spot}) _dropAt(Size size, Offset pos) {
    final layout = _layout(size);
    final province = layout.provinceAt(pos);
    return (
      province: province,
      spot: province == null ? layout.roadSpotAt(pos) : null,
    );
  }

  /// Dragged [armies] let go at [pos]: a click if they never moved, else a
  /// drop (nothing happens if there is no order there).
  void _dragEnd(
    Size size,
    List<Army> armies,
    Offset pos, {
    required bool moved,
  }) {
    setState(() => _drag = null);
    if (!moved) return _tap(size, pos);
    final (:province, :spot) = _dropAt(size, pos);
    widget.game.dropArmies(
      armies,
      province: province,
      road: spot?.road,
      km: spot?.km,
      addStop: _shift,
    );
  }

  /// What the painter shows of a drag, or of choosing where the selected
  /// army (or group) goes (Move to, Add stop): the routes a drop or a
  /// click under the pointer would give the armies, and where they go and
  /// how long the slowest takes.
  DragPreview? _preview(Size size) {
    final game = widget.game;
    final drag = _drag;
    final pointer = drag?.pointer ?? _pointer;
    final List<Army> armies;
    if (drag != null) {
      armies = [
        for (final a in game.state.armies)
          if (drag.armyIds.contains(a.id)) a,
      ];
    } else if ((game.choosingMove || game.choosingGather || game.addingStop) &&
        pointer != null) {
      final army = game.selectedArmy;
      armies = army != null ? [army] : game.selectedGroup;
    } else {
      return null;
    }
    if (pointer == null) return null;
    final gunners = [
      for (final a in armies)
        if (a.guns > 0) a,
    ];
    final (:province, :spot) = _dropAt(size, pointer);
    final planned = [
      for (final a in game.plannedMoves(
        armies,
        province: province,
        road: spot?.road,
        km: spot?.km,
        addStop: _shift,
      ))
        if (a.moving) a,
    ];
    if (planned.isEmpty) {
      return (armies: const [], gunners: gunners, pointer: pointer, note: null);
    }
    final days = planned
        .map((a) => plannedDaysToArrive(a, game.state, game.map))
        .reduce((a, b) => a > b ? a : b);
    final time = Duration(
      microseconds: (days * Duration.microsecondsPerDay).round(),
    );
    final where = 'To ${destinationName(planned.first, game.map)}';
    final guns = _gunsNote(planned);
    return (
      armies: planned,
      gunners: gunners,
      pointer: pointer,
      note: [
        [
          if (armies.length > 1) '${armies.length} armies',
          where,
          formatDuration(time),
        ].join(' · '),
        if (drag == null && game.choosingGather)
          province != null && game.hostileAt(province)
              ? 'Enemies there: each attacks as it arrives; '
                    'they merge after the battle'
              : 'They merge there into one army',
        ?guns,
      ].join('\n'),
    );
  }

  /// For armies with guns among [planned] (moves not made yet): what their
  /// guns would hit where they stop, the nearest enemy within range and
  /// the men a day they would kill, e.g. "Guns: Midvale 1k at 8.0 km,
  /// ~170/day", "if fired on" when none fires at will, "Guns: holding
  /// fire" when all hold. Null if none has guns.
  String? _gunsNote(List<Army> planned) {
    final game = widget.game;
    final gunners = [
      for (final a in planned)
        if (a.guns > 0) a,
    ];
    if (gunners.isEmpty) return null;
    if (gunners.every((a) => a.fireMode == FireMode.hold)) {
      return 'Guns: holding fire';
    }
    final first = gunners.any((a) => a.fireMode == FireMode.atWill);
    final target = targetsInRange(
      game.state,
      game.map,
      plannedEndOf(gunners.first, game.state, game.map),
    ).firstOrNull;
    if (target == null) return 'Guns: nothing in range';
    final who = target.armyId == null
        ? game.map.province(target.provinceId).name
        : "${playerName(game.state, target.ownerId)}'s army";
    final shells = shellsOutlook(
      game.state,
      game.map,
      gunners.first.ownerId,
      gunners,
    );
    final perDay =
        shells.share *
        gunners.fold(
          0.0,
          (sum, a) =>
              sum +
              rangeDamageAt(
                a.guns,
                a.morale,
                target.km,
                cover: target.cover,
                range: target.range,
              ),
        );
    final shellsText = shellsNote(shells);
    return 'Guns: $who ${formatMen(target.men)} '
        'at ${target.km.toStringAsFixed(1)} km, ~${formatMen(perDay.round())}/day'
        '${first ? '' : ' if fired on'}${coverNote(target.cover, ', ')}'
        '${shellsText.isEmpty ? '' : ', $shellsText'}';
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      _size = size; // for look requests, which come from outside
      final game = widget.game;
      _animateFire();
      // The hovered armies: their routes are drawn too, lighter.
      final hoveredArmyIds = switch (game.hovered) {
        Army a => {a.id},
        List<Army> group => {for (final a in group) a.id},
        _ => const <String>{},
      };
      return _mouse(size, game, hoveredArmyIds);
    },
  );

  /// The map itself, with its pointer handling: hover, drag, click.
  Widget _mouse(Size size, GameController game, Set<String> hoveredArmyIds) =>
      MouseRegion(
        cursor: game.circling || _loop != null
            ? SystemMouseCursors.precise
            : _drag != null
            ? SystemMouseCursors.grabbing
            : _overOwnArmy
            ? SystemMouseCursors.grab
            // Choosing where an army goes (Move to, Add stop) or what it
            // bombards: aim.
            : game.choosingMove ||
                  game.choosingGather ||
                  game.addingStop ||
                  game.choosingBombard
            ? SystemMouseCursors.precise
            : MouseCursor.defer,
        onHover: (e) {
          _hover(size, e.localPosition);
          setState(() => _pointer = e.localPosition); // the card follows
          final over = _ownArmiesAt(size, e.localPosition) != null;
          if (over != _overOwnArmy) setState(() => _overOwnArmy = over);
        },
        onExit: (_) {
          game.hover(null);
          setState(() => _pointer = null);
        },
        // A press on our armies drags them; anywhere else the
        // InteractiveViewer below pans, and a click selects or orders.
        child: RawGestureDetector(
          gestures: {
            ArmyDragRecognizer:
                GestureRecognizerFactoryWithHandlers<ArmyDragRecognizer>(
                  () => ArmyDragRecognizer(
                    armiesAt: (pos) =>
                        game.circling ? null : _ownArmiesAt(_size!, pos),
                  ),
                  (r) {
                    r.onMove = (armies, pos) => setState(
                      () => _drag = (
                        armyIds: [for (final a in armies) a.id],
                        pointer: pos,
                      ),
                    );
                    r.onEnd = (armies, pos, {required moved}) =>
                        _dragEnd(size, armies, pos, moved: moved);
                    r.onCancel = () => setState(() => _drag = null);
                  },
                ),
            // With Shift, or in the Select several mode: a loop around
            // armies.
            CircleDragRecognizer:
                GestureRecognizerFactoryWithHandlers<CircleDragRecognizer>(
                  () => CircleDragRecognizer(
                    startsAt: (pos) => _circlesFrom(_size!, pos),
                  ),
                  (r) {
                    r.onDraw = (loop) => setState(() => _loop = loop);
                    r.onEnd = (loop) => _circleEnd(size, loop);
                    r.onCancel = () => setState(() => _loop = null);
                  },
                ),
          },
          child: GestureDetector(
            onTapUp: (e) => _tap(size, e.localPosition),
            child: Stack(
              children: [
                // The ground: apart, so that it is only painted again when
                // the view moves, not as the match goes on.
                SizedBox.expand(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: LandPainter(
                        game.map,
                        _transform,
                        Theme.of(context).colorScheme,
                      ),
                    ),
                  ),
                ),
                SizedBox.expand(
                  child: ValueListenableBuilder(
                    valueListenable: unitSymbols,
                    builder: (context, symbols, _) => CustomPaint(
                      painter: MapPainter(
                        game.map,
                        game.state,
                        _transform,
                        selectedArmyId: game.selectedArmy?.id,
                        selectedProvinceId: game.selectedProvince?.id,
                        selectedGroupIds: {
                          for (final a in game.selectedGroup) a.id,
                        },
                        hoveredArmyIds: hoveredArmyIds,
                        playerId: game.playerId,
                        memory: _labels,
                        drag: _preview(size),
                        dark: Theme.of(context).brightness == Brightness.dark,
                        symbols: symbols,
                        fire: _fire,
                        floats: _floats,
                      ),
                    ),
                  ),
                ),
                // Draws nothing: it only turns wheel, pinch and drag into the
                // zoom/pan matrix inside _transform.
                InteractiveViewer(
                  transformationController: _transform,
                  minScale: 1,
                  maxScale: 8,
                  // Its own wheel zoom, exp(-dy / scaleFactor), made ×1: the
                  // Listener below zooms smoothly instead.
                  scaleFactor: double.infinity,
                  // Grabbing the map stops a glide, not fight it; but the wheel
                  // also "starts an interaction" here, right after the Listener
                  // began its glide: that one goes on.
                  onInteractionStart: (_) {
                    if (_wheeling) {
                      _wheeling = false;
                    } else {
                      _glide.stop();
                    }
                  },
                  // Inside it, so it gets the wheel before InteractiveViewer.
                  child: Listener(
                    // Hit everywhere: its box is empty, so by default the
                    // wheel would pass through it.
                    behavior: HitTestBehavior.opaque,
                    onPointerSignal: (e) {
                      if (e is! PointerScrollEvent || e.scrollDelta.dy == 0) {
                        return;
                      }
                      _wheeling = true;
                      // The event's position is in the zoomed content: back to
                      // the map view's own pixels.
                      final pos = MatrixUtils.transformPoint(
                        _transform.value,
                        e.localPosition,
                      );
                      _wheel(size, pos, e.scrollDelta.dy);
                    },
                    child: SizedBox.fromSize(size: size),
                  ),
                ),
                // What the pointer is on, next to it (not while dragging
                // or choosing where an army goes: the preview shows its
                // own note).
                Positioned.fill(
                  child: HoverCard(
                    game: game,
                    pointer:
                        _drag == null &&
                            _loop == null &&
                            !game.choosingMove &&
                            !game.choosingGather &&
                            !game.addingStop
                        ? _pointer
                        : null,
                  ),
                ),
                if (_loop case final loop?)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: CirclePainter(
                          loop,
                          Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                // Draw around armies to select them (also Shift+drag).
                Positioned(
                  right: 56,
                  bottom: 8,
                  child: IconButton.filledTonal(
                    icon: const Icon(Icons.gesture),
                    isSelected: game.circling,
                    tooltip: 'Select several: draw around them (Shift+drag)',
                    onPressed: game.toggleCircling,
                  ),
                ),
                // Back to the whole map (also the Home key).
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: IconButton.filledTonal(
                    icon: const Icon(Icons.zoom_out_map),
                    tooltip: 'Whole map (Home)',
                    onPressed: _home,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
