import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../about.dart';
import '../app_bar_buttons.dart';
import '../forum/forum_screen.dart';
import '../game/clock_bar.dart' show formatStoryTime;
import '../game/local_games.dart';
import '../game/open_game.dart';
import '../home/home_screen.dart';
import '../home/new_game_screen.dart';
import '../home/play_game.dart';
import '../map/player_colors.dart' show playerName;
import '../online/account.dart';
import '../settings.dart';
import '../settings_screen.dart';
import '../wiki/wiki_screen.dart';
import 'game_mark.dart';
import 'staff_map.dart';

/// The first page: the game's name over a moving staff map, and where to
/// go from there.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    this.openGames = standardGames,
    this.openAccount = standardAccount,
  });

  final Future<LocalGames> Function() openGames;
  final OnlineAccount? Function() openAccount;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  late final OnlineAccount? _account = widget.openAccount();

  LocalGames? _games; // null until found
  String? _noFiles; // why the saves folder can't be used, if so
  LocalGame? _last; // the game played last on this device
  bool _opening = false; // a game is being opened, or open

  @override
  void initState() {
    super.initState();
    _findGames();
  }

  Future<void> _findGames() async {
    LocalGames games;
    String? problem;
    try {
      games = await widget.openGames();
    } on Object catch (e) {
      games = MemoryGames();
      problem = '$e';
    }
    if (!mounted) return;
    setState(() {
      _games = games;
      _noFiles = problem;
    });
    await _findLast();
  }

  /// Which game Continue goes on with.
  Future<void> _findLast() async {
    LocalGame? last;
    try {
      last = (await _games?.games())?.firstOrNull;
    } on Object {
      // No Continue then; the games page says what is wrong.
    }
    if (mounted) setState(() => _last = last);
  }

  Future<void> _play(
    Future<OpenGame> Function(LocalGames games) prepare,
  ) async {
    final games = _games;
    if (games == null || _opening) return;
    setState(() => _opening = true);
    await playGame(context, games, prepare);
    if (!mounted) return;
    setState(() => _opening = false);
    await _findLast();
  }

  /// Asks how the new game should be, then plays it.
  Future<void> _newGame() async {
    final setup = await showNewGame(context);
    if (setup == null || !mounted) return;
    await _play((games) => newTestGame(games, setup));
  }

  Future<void> _showGames() async {
    final games = _games;
    if (games == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HomeScreen(
          // The same games: a browser's are only in memory.
          openGames: () async => games,
          openAccount: () => _account,
          noFiles: _noFiles,
        ),
      ),
    );
    await _findLast();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final page = scheme.surface;
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 800;
          return Stack(
            fit: StackFit.expand,
            children: [
              ValueListenableBuilder(
                valueListenable: movingWelcome,
                builder: (context, moving, _) => StaffMap(
                  moving: moving && !MediaQuery.disableAnimationsOf(context),
                ),
              ),
              // The map fades out behind the words.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: wide
                      ? LinearGradient(
                          colors: [
                            page,
                            page.withValues(alpha: 0.92),
                            page.withValues(alpha: 0),
                          ],
                          stops: [0, 380 / box.maxWidth, 640 / box.maxWidth],
                        )
                      : LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            page.withValues(alpha: 0.8),
                            page.withValues(alpha: 0.93),
                          ],
                        ),
                ),
              ),
              SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: wide ? 56 : 24,
                      vertical: 24,
                    ),
                    child: Align(
                      alignment: wide ? Alignment.centerLeft : Alignment.center,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: _menu(context),
                      ),
                    ),
                  ),
                ),
              ),
              const Positioned(
                top: 8,
                right: 8,
                child: SafeArea(
                  child: Row(children: [ThemeButton(), AboutButton()]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _menu(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final ready = _games != null && !_opening;
    final last = _last;
    final account = _account;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Align(alignment: Alignment.centerLeft, child: GameMark(size: 64)),
        const SizedBox(height: 16),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'OpenProvinces',
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Lead a nation through 1914: march your armies, take cities, and '
          'keep your people fed.',
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 28),
        if (last != null) ...[
          _MainButton(
            icon: Icons.play_arrow,
            title: 'Continue',
            note:
                '${playerName(last.game.state, last.game.playerId)} · '
                '${formatStoryTime(last.game.state.gameTime)}',
            filled: true,
            onPressed: ready
                ? () => _play((games) => openLocalGame(last.game, games))
                : null,
          ),
          const SizedBox(height: 12),
        ],
        _MainButton(
          icon: Icons.add,
          title: 'New game',
          note: 'Against a bot, on this device',
          filled: last == null,
          onPressed: ready ? _newGame : null,
        ),
        const SizedBox(height: 12),
        _MainButton(
          icon: Icons.public,
          title: 'My games',
          note: account == null
              ? 'All the games on this device'
              : 'Online matches, and the games on this device',
          filled: false,
          onPressed: ready ? _showGames : null,
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _SmallButton(
              Icons.school_outlined,
              'How to play',
              () => showWiki(context),
            ),
            _SmallButton(
              Icons.menu_book_outlined,
              'Wiki',
              () => showWiki(context, id: 'moving'),
            ),
            if (account != null)
              _SmallButton(
                Icons.forum_outlined,
                'Forum',
                () => showForum(context, account),
              ),
            _SmallButton(
              Icons.settings_outlined,
              'Settings',
              () => showSettings(context, account: account),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (_games case final games?)
          if (notKeptNote(games, _noFiles) case final note?)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(note, style: quiet),
            ),
        Row(
          children: [
            Flexible(
              child: Text('Free and open source, AGPL-3.0', style: quiet),
            ),
            TextButton(
              onPressed: () => launchUrl(sourceCode),
              child: const Text('Source code'),
            ),
          ],
        ),
      ],
    );
  }
}

/// One of the big buttons: what it does, and a word about it.
class _MainButton extends StatelessWidget {
  const _MainButton({
    required this.icon,
    required this.title,
    required this.note,
    required this.filled,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String note;
  final bool filled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
    final child = Row(
      children: [
        Icon(icon, size: 26),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 17)),
              Text(
                note,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return filled
        ? FilledButton(style: style, onPressed: onPressed, child: child)
        : FilledButton.tonal(style: style, onPressed: onPressed, child: child);
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton(this.icon, this.label, this.onPressed);

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 150, // two side by side, on a phone too
    child: TextButton.icon(
      style: TextButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
      icon: Icon(icon, size: 20),
      label: Text(label),
      onPressed: onPressed,
    ),
  );
}
