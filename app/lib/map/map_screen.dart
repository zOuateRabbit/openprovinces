import 'dart:async' show StreamSubscription;

import 'package:engine/engine.dart';
import 'package:flutter/services.dart' // not in material_ui
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../game/bombard_dialog.dart';
import '../game/clock_bar.dart';
import '../game/load_dialog.dart';
import '../game/local_games.dart';
import '../game/open_game.dart';
import '../game/save_files.dart';
import '../game/event_toasts.dart';
import '../game/game_controller.dart';
import '../game/history_sheet.dart';
import '../game/points_window.dart';
import '../game/resource_bar.dart';
import '../game/side_panel.dart';
import '../game/victory_window.dart';
import '../settings.dart' show bombardKm, newsOnMap, panelOpen;
import '../settings_screen.dart';
import 'map_view.dart';

/// The game screen: shows and runs the game [open] (a local one paused:
/// the player looks first, then presses play). Leaving it (Home, or back)
/// keeps a local game as it is in [games].
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.open, required this.games});

  final OpenGame open;

  /// Where this device's games are kept: files ([SaveStore]) can also be
  /// saved to and loaded.
  final LocalGames games;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with TickerProviderStateMixin {
  // TickerProviderStateMixin gives `this` as the controller's vsync (one
  // ticker per game: a loaded game gets a new controller).
  late GameController _game;

  /// The game shown, as it was opened: which one it is, and its map.
  late SavedGame _opened;

  /// The state last opened or kept: if it is still the game's, nothing
  /// happened since.
  late GameState _kept;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _show(widget.open);
  }

  /// [open] becomes the game shown.
  void _show(OpenGame open) {
    final game = GameController(
      map: open.map,
      playerId: open.game.playerId,
      state: open.game.state,
      vsync: this,
      paused: true, // online, the server has the clock: never paused
      backend: open.backend,
    );
    _notices?.cancel();
    _notices = game.notices.listen(_note); // e.g. an order refused online
    game.addListener(_askBombardDistance);
    if (game.backend.canSave) game.onStoryMidnight = _autosave;
    _game = game;
    _opened = open.game;
    _kept = open.game.state;
    _victoryShown = false;
    game.addListener(_onVictory);
    _onVictory(); // opened once over
  }

  /// Whether the victory window has opened for the game shown.
  bool _victoryShown = false;

  /// Opens the victory window once the match is over, by itself only once.
  void _onVictory() {
    if (_victoryShown || _game.state.victory == null) return;
    _victoryShown = true;
    // Not in the middle of a build.
    WidgetsBinding.instance.addPostFrameCallback((_) => _showVictory());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// The victory window, then what was chosen there.
  Future<void> _showVictory() async {
    if (!mounted || _leaving || _game.state.victory == null) return;
    final choice = await showVictory(context, _game);
    if (!mounted) return;
    switch (choice) {
      case AfterVictory.history:
        _openHistory();
      case AfterVictory.home:
        await _leave();
      case null: // looking around
    }
  }

  StreamSubscription<String>? _notices; // the shown game's notices

  /// Whether the game is played on this device, not online.
  bool get _isLocal => _game.backend.controlsTime;

  /// The game shown, as it is now.
  SavedGame get _now => (
    gameId: _opened.gameId,
    state: _game.state,
    playerId: _opened.playerId,
    mapAsset: _opened.mapAsset,
  );

  /// Keeps a local game as it is now, to go on with later; not one where
  /// nothing happened since it was opened or kept. (Online, the server
  /// keeps the match.)
  Future<void> _keep() async {
    final now = _now;
    if (!_isLocal || identical(now.state, _kept)) return;
    await widget.games.keep(now);
    _kept = now.state;
  }

  /// At every story midnight.
  Future<void> _autosave() async {
    try {
      await _keep();
    } on Object catch (e) {
      _note("Couldn't save: $e");
    }
  }

  bool _leaving = false;

  /// Goes back to the home screen: a local game stops, and is kept. If it
  /// can't be, asks whether to leave anyway.
  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    if (!_game.paused) _game.togglePause();
    try {
      await _keep();
    } on Object catch (e) {
      if (!mounted) return;
      if (!await _askLeaveUnsaved(e)) {
        _leaving = false;
        return;
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<bool> _askLeaveUnsaved(Object problem) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text("The game couldn't be saved"),
          content: Text(
            'Leaving now loses what happened since the last save.\n\n$problem',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Leave anyway'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Stay'),
            ),
          ],
        ),
      ) ??
      false;

  /// The saves folder, for a local game; null online and in a browser.
  SaveStore? get _files => switch (widget.games) {
    final SaveStore store when _game.backend.canSave => store,
    _ => null,
  };

  /// Saves the game to a new file. A note says where, or what went wrong.
  Future<void> _save() async {
    try {
      final file = await _files?.save(_now);
      if (file != null) _note('Saved: ${file.uri.pathSegments.last}');
    } on Object catch (e) {
      _note("Couldn't save: $e");
    }
  }

  /// Asks which save to load, then plays it (paused) in place of the game
  /// shown, which is kept first.
  Future<void> _load() async {
    final store = _files;
    if (store == null || ModalRoute.of(context)?.isCurrent != true) return;
    try {
      final entry = await showLoadDialog(context, store);
      if (entry == null) return;
      final saved = await store.load(entry.file);
      await _keep(); // loaded by mistake, nothing is lost
      final open = await openLocalGame(saved, store);
      if (!mounted || _leaving) return;
      final old = _game
        ..removeListener(_askBombardDistance)
        ..removeListener(_onVictory);
      setState(() => _show(open));
      // Once its widgets are gone (the next frame), not while they listen.
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      _note('Loaded: ${formatStoryTime(saved.state.gameTime)}');
    } on Object catch (e) {
      _note("Couldn't load: $e");
    }
  }

  /// A short note at the bottom of the screen.
  void _note(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _notices?.cancel();
    _game.removeListener(_askBombardDistance);
    _game.removeListener(_onVictory);
    _game.dispose();
    super.dispose();
  }

  bool _askingBombard = false; // the popup is open

  /// Once a target to bombard is picked, asks from how far (starting at
  /// the last distance chosen), then gives the order, or cancels it.
  Future<void> _askBombardDistance() async {
    final game = _game;
    final target = game.pendingBombard;
    if (target == null || _askingBombard) return;
    _askingBombard = true;
    final km = await showBombardDialog(
      context,
      targetName: game.bombardTargetName(target),
      gunners: game.selectedGunners,
      initialKm: bombardKm.value,
      nowKm: game.bombardDistance(target),
      maxKm: game.farthestBombardOf(target),
      spotOf: game.bombardSpotOf(target),
      cover: game.bombardCover(target),
      shells: shellsOutlook(
        game.state,
        game.map,
        game.playerId,
        game.selectedGunners,
      ),
    );
    _askingBombard = false;
    if (!mounted) return;
    if (km == null) return game.cancelBombard();
    bombardKm.value = km; // the next popup starts there
    game.bombardSelected(km);
  }

  /// How long the panel takes to slide open or shut.
  static const panelSlide = Duration(milliseconds: 250);

  /// Hides or shows the side panel (kept between runs: see settings).
  void _togglePanel() => setState(() => panelOpen.value = !panelOpen.value);

  bool _inSettings = false;

  /// Opens the settings over the game: a local one waits meanwhile, and the
  /// game's keys do nothing. Save and Load are in there too.
  Future<void> _openSettings() async {
    if (_inSettings || _leaving) return;
    final game = _game;
    final wasRunning = _isLocal && !game.paused;
    if (wasRunning) game.togglePause();
    _inSettings = true;
    final action = await showSettings(context, gameFiles: _files != null);
    _inSettings = false;
    if (!mounted) return;
    if (action == GameFileAction.save) await _save();
    if (action == GameFileAction.load) await _load();
    // Not a game just loaded: that one starts paused.
    if (!mounted || !identical(game, _game)) return;
    if (wasRunning && game.paused) game.togglePause();
    setState(() {}); // e.g. the panel shown or hidden there
  }

  /// Opens the History (unless a sheet is already open over the map).
  void _openHistory() {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    showHistory(context, _game);
  }

  /// The game's keys, wherever the keyboard focus is: Space pauses or
  /// plays, 1 to 5 pick a speed, S stops the selected army, M chooses
  /// where it goes (Move to), F forces its march (or not), Escape ends that (or Add stop), else clears
  /// the selection, P hides or shows the panel, H opens the History,
  /// Ctrl+S saves, Ctrl+O loads (where there are files; a browser keeps
  /// its own). While typing in a text field, keys are only text. (Home,
  /// for the camera, is in MapView.)
  bool _onKey(KeyEvent e) {
    final game = _game;
    if (e is! KeyDownEvent || _typing || _leaving || _inSettings) return false;
    final key = e.logicalKey;
    if (HardwareKeyboard.instance.isControlPressed) {
      if (_files == null) return false;
      if (key == LogicalKeyboardKey.keyS) {
        _save();
      } else if (key == LogicalKeyboardKey.keyO) {
        _load();
      } else {
        return false;
      }
      return true;
    }
    final speeds = {
      LogicalKeyboardKey.digit1: 0,
      LogicalKeyboardKey.digit2: 1,
      LogicalKeyboardKey.digit3: 2,
      LogicalKeyboardKey.digit4: 3,
      LogicalKeyboardKey.digit5: 4,
    };
    if (key == LogicalKeyboardKey.space) {
      game.togglePause();
    } else if (speeds[key] case final i?) {
      game.speed = GameController.speeds[i];
    } else if (key == LogicalKeyboardKey.keyS) {
      game.stopSelected();
    } else if (key == LogicalKeyboardKey.keyM) {
      game.toggleChoosingMove();
    } else if (key == LogicalKeyboardKey.keyG) {
      game.toggleChoosingGather();
    } else if (key == LogicalKeyboardKey.keyF) {
      game.toggleForcedMarch();
    } else if (key == LogicalKeyboardKey.escape) {
      game.escape();
    } else if (key == LogicalKeyboardKey.keyP) {
      _togglePanel();
    } else if (key == LogicalKeyboardKey.keyH) {
      _openHistory();
    } else {
      return false; // not ours: let others have it
    }
    return true;
  }

  /// Whether the keyboard focus is in a text field (e.g. to sign in).
  bool get _typing =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  @override
  Widget build(BuildContext context) {
    final g = _game;
    final screen = Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.home_outlined),
          tooltip: 'Home',
          onPressed: _leave,
        ),
        title: const Text('OpenProvinces'),
        actions: [
          ClockBar(game: g, onVictory: _showVictory),
          PointsButton(game: g),
          IconButton(
            icon: const Icon(Icons.timeline),
            tooltip: 'History (H)',
            onPressed: _openHistory,
          ),
          // Save, Load, unit symbols, theme and licence are in there.
          SettingsButton(onPressed: _openSettings),
          const SizedBox(width: 8),
        ],
      ),
      // Keyed by the game: a loaded game starts its widgets afresh.
      body: Column(
        key: ObjectKey(g),
        children: [
          Expanded(
            child: Row(
              children: [
                // The map takes the rest, and moves on every frame.
                Expanded(
                  child: Stack(
                    children: [
                      ListenableBuilder(
                        listenable: Listenable.merge([g, g.frame]),
                        builder: (context, _) => MapView(game: g),
                      ),
                      // Who is about to win, then news, at the top of the
                      // map.
                      Positioned(
                        top: 8,
                        left: 56,
                        right: 56, // clear of the panel button
                        child: Column(
                          children: [
                            ListenableBuilder(
                              listenable: g,
                              builder: (context, _) =>
                                  VictoryCountdown(game: g),
                            ),
                            ValueListenableBuilder(
                              valueListenable: newsOnMap,
                              builder: (context, on, _) => on
                                  ? EventToasts(game: g)
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                      // While choosing where an army goes: what to do.
                      Positioned(
                        bottom: 16,
                        left: 56,
                        right: 56,
                        child: Center(
                          child: ListenableBuilder(
                            listenable: g,
                            builder: (context, _) => _ChoosingBanner(game: g),
                          ),
                        ),
                      ),
                      // Hides or shows the side panel (also the P key).
                      Positioned(
                        top: 8,
                        right: 8,
                        child: IconButton.filledTonal(
                          icon: Icon(
                            panelOpen.value
                                ? Icons.chevron_right
                                : Icons.chevron_left,
                          ),
                          tooltip: panelOpen.value
                              ? 'Hide the panel (P)'
                              : 'Show the panel (P)',
                          onPressed: _togglePanel,
                        ),
                      ),
                    ],
                  ),
                ),
                // The rest: at once on actions, else once a second. It
                // slides shut to give the map the whole width, keeping
                // its state (tab, sliders) for when it comes back.
                AnimatedContainer(
                  duration: panelSlide,
                  curve: Curves.easeInOut,
                  width: panelOpen.value ? SidePanel.width : 0,
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: SidePanel.width,
                      maxWidth: SidePanel.width,
                      child: ListenableBuilder(
                        listenable: g,
                        builder: (context, _) => SidePanel(game: g),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ListenableBuilder(
            listenable: g,
            builder: (context, _) => ResourceBar(game: g), // the stocks
          ),
        ],
      ),
    );
    // Any other way back (a browser's or a phone's button) also goes
    // through _leave.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave();
      },
      child: screen,
    );
  }
}

/// While choosing where the selected army (or group) goes, a note at the
/// bottom of the map: "Click where 1st Army should go · Esc to cancel",
/// or, adding stops, "Click cities or road spots to add stops · Esc when
/// done". Nothing otherwise.
class _ChoosingBanner extends StatelessWidget {
  const _ChoosingBanner({required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) {
    final who =
        game.selectedArmy?.name ?? '${game.selectedGroup.length} armies';
    final text = game.circling
        ? 'Draw around the armies to select · Esc to cancel'
        : game.choosingMove
        ? 'Click where $who should go · Esc to cancel'
        : game.choosingGather
        ? 'Click where $who should gather and merge · Esc to cancel'
        : game.addingStop
        ? 'Click cities or road spots to add stops · Esc when done'
        : game.choosingBombard
        ? 'Click the enemy army or city $who should bombard · Esc to cancel'
        : null;
    if (text == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.inverseSurface,
      borderRadius: BorderRadius.circular(8),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.ads_click, size: 18, color: scheme.onInverseSurface),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                text,
                style: TextStyle(color: scheme.onInverseSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
