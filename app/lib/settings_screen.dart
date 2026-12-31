import 'package:engine/engine.dart' show mostBombardKm;
import 'package:material_ui/material_ui.dart';

import 'about.dart';
import 'game/clock_bar.dart' show speedLabel, speedMeaning;
import 'map/unit_symbols.dart';
import 'online/account.dart';
import 'online/account_screen.dart';
import 'settings.dart';

/// What can be asked of the game open under the settings page.
enum GameFileAction { save, load }

/// Opens the settings page. With an [account] (this build plays online, and
/// no match is open), it also has the account's section. With [gameFiles]
/// (over a game that can be saved), it has Save and Load: picking one
/// closes the page and returns it, for the game to do.
Future<GameFileAction?> showSettings(
  BuildContext context, {
  OnlineAccount? account,
  bool gameFiles = false,
}) => Navigator.of(context).push(
  MaterialPageRoute<GameFileAction>(
    builder: (_) => SettingsScreen(account: account, gameFiles: gameFiles),
  ),
);

/// The gear that opens the settings, for an AppBar.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.settings_outlined),
    tooltip: 'Settings',
    onPressed: onPressed,
  );
}

/// Every setting in one place. Each applies at once and is kept between
/// runs (see settings.dart).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.account, this.gameFiles = false});

  final OnlineAccount? account;

  /// Whether it has Save and Load (see [showSettings]).
  final bool gameFiles;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<void> _signIn(OnlineAccount account, {required bool create}) async {
    await showAccountScreen(context, account, create: create);
    if (mounted) setState(() {});
  }

  Future<void> _signOut(OnlineAccount account) async {
    try {
      await account.signOut();
    } on Object catch (e) {
      _note("Couldn't sign out: $e");
    }
    if (mounted) setState(() {});
  }

  Future<void> _reset() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset the settings?'),
        content: const Text(
          'Every setting on this page goes back to how it was at first. '
          'Your games and your account stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    resetSettings();
    _note('Settings reset');
  }

  void _note(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListenableBuilder(
            listenable: Listenable.merge([
              themeMode,
              movingWelcome,
              unitSymbols,
              newsOnMap,
              startSpeed,
              bombardKm,
              panelOpen,
            ]),
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.gameFiles)
                  SettingsSection('This game', [
                    ListTile(
                      leading: const Icon(Icons.save_outlined),
                      title: const Text('Save'),
                      subtitle: const Text('Ctrl+S in the game'),
                      onTap: () =>
                          Navigator.of(context).pop(GameFileAction.save),
                    ),
                    ListTile(
                      leading: const Icon(Icons.folder_open_outlined),
                      title: const Text('Load a save'),
                      subtitle: const Text('Ctrl+O in the game'),
                      onTap: () =>
                          Navigator.of(context).pop(GameFileAction.load),
                    ),
                  ]),
                SettingsSection('Look', [
                  SettingsChoice<ThemeMode>(
                    title: 'Theme',
                    value: themeMode.value,
                    options: const {
                      ThemeMode.system: 'System',
                      ThemeMode.light: 'Light',
                      ThemeMode.dark: 'Dark',
                    },
                    onPicked: (m) => themeMode.value = m,
                  ),
                  SwitchListTile(
                    title: const Text('Moving map on the welcome page'),
                    subtitle: const Text('Off: the map stands still'),
                    value: movingWelcome.value,
                    onChanged: (on) => movingWelcome.value = on,
                  ),
                ]),
                SettingsSection('Map', [
                  ListTile(
                    title: const Text('Unit symbols'),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 4),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final style in UnitSymbolStyle.values)
                            _SymbolsCard(
                              style: style,
                              picked: style == unitSymbols.value,
                              onTap: () => unitSymbols.value = style,
                            ),
                        ],
                      ),
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('News on the map'),
                    subtitle: const Text(
                      'Battles, captures and buildings as small cards at the '
                      'top. They are always in the Events tab.',
                    ),
                    value: newsOnMap.value,
                    onChanged: (on) => newsOnMap.value = on,
                  ),
                  SwitchListTile(
                    title: const Text('Side panel'),
                    subtitle: const Text('P shows or hides it in a game'),
                    value: panelOpen.value,
                    onChanged: (on) => panelOpen.value = on,
                  ),
                ]),
                SettingsSection('Game', [
                  SettingsChoice<int>(
                    title: 'Pace of a new game',
                    note:
                        'First proposed when you make one. '
                        '${speedLabel(startSpeed.value.toDouble())}: '
                        '${speedMeaning(startSpeed.value.toDouble())}.',
                    value: startSpeed.value,
                    options: {for (final s in startSpeeds) s: '$s×'},
                    onPicked: (s) => startSpeed.value = s,
                  ),
                  ListTile(
                    title: const Text('Bombard from'),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'The distance first proposed; then your last one.',
                        ),
                        Slider(
                          value: bombardKm.value.clamp(0, mostBombardKm),
                          max: mostBombardKm,
                          divisions: (mostBombardKm * 2)
                              .round(), // by half km, as in the popup
                          label: '${bombardKm.value.toStringAsFixed(1)} km',
                          onChanged: (km) => bombardKm.value = km,
                        ),
                      ],
                    ),
                    trailing: Text('${bombardKm.value.toStringAsFixed(1)} km'),
                  ),
                ]),
                if (widget.account case final account?)
                  SettingsSection('Account', _account(account)),
                SettingsSection('About', [
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('Licence and source code'),
                    subtitle: const Text('Free and open source, AGPL-3.0'),
                    onTap: () => showAbout(context),
                  ),
                ]),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Reset the settings'),
                    onPressed: _reset,
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _account(OnlineAccount account) => [
    if (account.email case final email?)
      ListTile(
        leading: const Icon(Icons.account_circle),
        title: Text(email),
        subtitle: const Text('Signed in'),
        trailing: OutlinedButton(
          onPressed: () => _signOut(account),
          child: const Text('Sign out'),
        ),
      )
    else ...[
      ListTile(
        leading: const Icon(Icons.login),
        title: const Text('Sign in'),
        onTap: () => _signIn(account, create: false),
      ),
      ListTile(
        leading: const Icon(Icons.person_add_outlined),
        title: const Text('Create an account'),
        subtitle: const Text('With an invite code'),
        onTap: () => _signIn(account, create: true),
      ),
    ],
  ];
}

/// A title, then its settings in a card.
class SettingsSection extends StatelessWidget {
  const SettingsSection(this.title, this.children, {super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

/// A setting with a few [options]: a row of buttons under its title.
class SettingsChoice<T> extends StatelessWidget {
  const SettingsChoice({
    super.key,
    required this.title,
    required this.value,
    required this.options,
    required this.onPicked,
    this.note,
  });

  final String title;
  final String? note;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onPicked;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (note case final note?) Text(note),
        const SizedBox(height: 8),
        SegmentedButton<T>(
          segments: [
            for (final MapEntry(:key, :value) in options.entries)
              ButtonSegment(value: key, label: Text(value)),
          ],
          selected: {value},
          showSelectedIcon: false,
          onSelectionChanged: (picked) => onPicked(picked.single),
        ),
        const SizedBox(height: 4),
      ],
    ),
  );
}

/// A style of unit symbols, shown on two army boxes: men, and men with
/// guns.
class _SymbolsCard extends StatelessWidget {
  const _SymbolsCard({
    required this.style,
    required this.picked,
    required this.onTap,
  });

  final UnitSymbolStyle style;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: picked,
      child: Material(
        color: picked ? scheme.secondaryContainer : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: picked ? scheme.primary : scheme.outlineVariant,
            width: picked ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                CustomPaint(
                  size: const Size(140, 30),
                  painter: _SymbolsPainter(style),
                ),
                const SizedBox(height: 8),
                Text(style.label),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SymbolsPainter extends CustomPainter {
  const _SymbolsPainter(this.style);

  final UnitSymbolStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    const scale = 1.8;
    var left = 0.0;
    for (final kind in UnitKind.values) {
      final width = symbolWidth(style, kind) * scale + 12;
      final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(left + (size.width / 2 - width) / 2, 1, width, 28),
        const Radius.circular(5),
      );
      canvas.drawRRect(box, Paint()..color = Colors.blue);
      paintUnitSymbol(
        canvas,
        style,
        kind,
        Offset(box.left + 7, box.center.dy),
        scale,
        Colors.white,
      );
      left += size.width / 2;
    }
  }

  @override
  bool shouldRepaint(_SymbolsPainter old) => old.style != style;
}
