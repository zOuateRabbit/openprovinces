import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game/clock_bar.dart' show speedMeaning;
import '../game/open_game.dart';
import '../game/victory_window.dart' show holdText;
import '../map/map_loader.dart';
import '../map/player_colors.dart' show playerColorAt;
import '../settings.dart' show startSpeed, startSpeeds;
import '../settings_screen.dart' show SettingsChoice, SettingsSection;

/// Asks how the new game should be; null if the player goes back.
Future<NewGameSetup?> showNewGame(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<NewGameSetup>(builder: (_) => const NewGameScreen()));

/// The shares of the provinces that can win a new game, in percent: all
/// well above what a nation starts with.
const victoryShares = [60, 80, 100];

/// The shares of the points that can win a new game, in percent: a nation
/// starts with about 45.
const pointsShares = [60, 70, 80];

/// The choices for a new game on this device: your nation, the pace, the
/// railways' gauges and how to win. Start closes it with them.
class NewGameScreen extends StatefulWidget {
  const NewGameScreen({super.key});

  @override
  State<NewGameScreen> createState() => _NewGameScreenState();
}

class _NewGameScreenState extends State<NewGameScreen> {
  String _playerId = newGameNations.keys.first;
  int _speed = startSpeed.value;
  bool _ownGauges = false;
  RailGauge _gauge = RailGauge.standard;
  bool _allCapitals = true;
  bool _share = false;
  int _percent = 80;
  bool _points = false;
  int _pointsPercent = 70;

  int? _provinces; // how many the map has; null until it is read

  @override
  void initState() {
    super.initState();
    _countProvinces();
  }

  Future<void> _countProvinces() async {
    try {
      final map = await loadMap(newGameMap);
      if (mounted) setState(() => _provinces = map.provinces.length);
    } on Object {
      // Only a note goes without it; Start says what is wrong.
    }
  }

  void _start() => Navigator.of(context).pop(
    NewGameSetup(
      playerId: _playerId,
      speed: _speed,
      gauge: _ownGauges ? _gauge : null,
      victory: VictoryRules(
        allCapitals: _allCapitals,
        provincePercent: _share ? _percent : null,
        pointsPercent: _points ? _pointsPercent : null,
      ),
    ),
  );

  /// "4 of the 5 provinces, held for a story day": what the share means.
  String get _shareNote => switch (_provinces) {
    null => 'Held for $holdText',
    final all =>
      '${(_percent * all / 100).ceil()} of the $all provinces, '
          'held for $holdText',
  };

  @override
  Widget build(BuildContext context) {
    final bot = newGameNations.entries.firstWhere((n) => n.key != _playerId);
    return Scaffold(
      appBar: AppBar(title: const Text('New game')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsSection('Your nation', [_nations(bot.value.name)]),
                SettingsSection('Pace', [_paces()]),
                SettingsSection('Railways', [
                  SettingsChoice<bool>(
                    title: 'Track gauge',
                    note: _ownGauges
                        ? 'Trains only run on their own gauge: captured track '
                              'is converted, or armies change trains.'
                        : 'Captured track can be used once repaired.',
                    value: _ownGauges,
                    options: const {
                      false: 'Same for everyone',
                      true: 'Each nation its own',
                    },
                    onPicked: (own) => setState(() => _ownGauges = own),
                  ),
                  if (_ownGauges)
                    SettingsChoice<RailGauge>(
                      title: 'Your gauge',
                      note: '${bot.value.name} has the other one.',
                      value: _gauge,
                      options: const {
                        RailGauge.standard: 'Standard',
                        RailGauge.wide: 'Wide',
                      },
                      onPicked: (gauge) => setState(() => _gauge = gauge),
                    ),
                ]),
                SettingsSection('How to win', [
                  const ListTile(
                    leading: Icon(Icons.emoji_events_outlined),
                    title: Text('Defeat every enemy'),
                    subtitle: Text(
                      'No city and no army left. This always wins, at once.',
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Hold all capitals'),
                    subtitle: Text('Held for $holdText'),
                    value: _allCapitals,
                    onChanged: (on) => setState(() => _allCapitals = on),
                  ),
                  SwitchListTile(
                    title: const Text('Hold a share of the provinces'),
                    subtitle: Text(_shareNote),
                    value: _share,
                    onChanged: (on) => setState(() => _share = on),
                  ),
                  if (_share)
                    SettingsChoice<int>(
                      title: 'Share of the provinces',
                      value: _percent,
                      options: {for (final s in victoryShares) s: '$s %'},
                      onPicked: (percent) => setState(() => _percent = percent),
                    ),
                  SwitchListTile(
                    title: const Text('Hold a share of the points'),
                    subtitle: Text(
                      'Cities, buildings, men and guns give points. '
                      'Held for $holdText',
                    ),
                    value: _points,
                    onChanged: (on) => setState(() => _points = on),
                  ),
                  if (_points)
                    SettingsChoice<int>(
                      title: 'Share of the points',
                      value: _pointsPercent,
                      options: {for (final s in pointsShares) s: '$s %'},
                      onPicked: (percent) =>
                          setState(() => _pointsPercent = percent),
                    ),
                ]),
              ],
            ),
          ),
        ),
      ),
      // Always in sight, however long the choices.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            heightFactor: 1,
            child: FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start'),
              onPressed: _start,
            ),
          ),
        ),
      ),
    );
  }

  /// The speeds, each with what it means: "24×", "1 story day every hour".
  Widget _paces() => RadioGroup<int>(
    groupValue: _speed,
    onChanged: (speed) => setState(() => _speed = speed!),
    child: Column(
      children: [
        const ListTile(
          subtitle: Text(
            'Time runs while the game is open. You can pause and change the '
            'speed at any time.',
          ),
        ),
        for (final speed in startSpeeds)
          RadioListTile<int>(
            value: speed,
            title: Text(speed == 1 ? '1×, real time' : '$speed×'),
            subtitle: Text(speedMeaning(speed.toDouble())),
          ),
      ],
    ),
  );

  /// The nations, each with its colour on the map.
  Widget _nations(String botName) => RadioGroup<String>(
    groupValue: _playerId,
    onChanged: (id) => setState(() => _playerId = id!),
    child: Column(
      children: [
        for (final (i, MapEntry(key: id, value: nation))
            in newGameNations.entries.indexed)
          RadioListTile<String>(
            value: id,
            title: Text(nation.name),
            subtitle: Text(id == _playerId ? 'You' : 'A bot'),
            secondary: Icon(Icons.circle, color: playerColorAt(i)),
          ),
      ],
    ),
  );
}
