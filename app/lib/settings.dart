import 'package:engine/engine.dart' show defaultSpeed;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'map/unit_symbols.dart';

/// The player's settings, kept between runs: each a notifier the app
/// listens to; [loadSettings] reads them at start and saves each change.

/// Light, dark, or as the system is: chosen with the AppBar's button.
final themeMode = ValueNotifier(ThemeMode.system);

/// Whether the side panel shows (hidden: the map has the whole width).
final panelOpen = ValueNotifier(true);

/// How army boxes show what an army is made of: chosen in the AppBar's
/// menu. (Every style is free for now.)
final unitSymbols = ValueNotifier(UnitSymbolStyle.military);

/// The distance, in km, the Bombard popup starts at: the one chosen last
/// (6 km, half damage, at first).
final bombardKm = ValueNotifier(6.0);

/// The speeds a new game on this device can have (1: real time).
const startSpeeds = [1, 24, 240, 1440];

/// The speed first proposed for a new game, one of [startSpeeds].
final startSpeed = ValueNotifier(defaultSpeed);

/// Whether the player's news shows as small cards on the map (it is in the
/// Events tab anyway).
final newsOnMap = ValueNotifier(true);

/// Whether the map behind the welcome page moves.
final movingWelcome = ValueNotifier(true);

/// Puts every setting back as it is at first.
void resetSettings() {
  themeMode.value = ThemeMode.system;
  panelOpen.value = true;
  unitSymbols.value = UnitSymbolStyle.military;
  bombardKm.value = 6.0;
  startSpeed.value = defaultSpeed;
  newsOnMap.value = true;
  movingWelcome.value = true;
}

const _themeKey = 'themeMode';
const _panelKey = 'panelOpen';
const _symbolsKey = 'unitSymbols';
const _bombardKey = 'bombardKm';
const _speedKey = 'startPace';
const _oldSpeedKey = 'startSpeed'; // its 1 was 24 times real time
const _newsKey = 'newsOnMap';
const _movingKey = 'movingWelcome';

/// Reads the saved settings into the notifiers, then saves every change.
Future<void> loadSettings() async {
  final saved = SharedPreferencesAsync();
  themeMode.value = themeModeNamed(await saved.getString(_themeKey));
  panelOpen.value = await saved.getBool(_panelKey) ?? true;
  unitSymbols.value = unitSymbolStyleNamed(await saved.getString(_symbolsKey));
  bombardKm.value = await saved.getDouble(_bombardKey) ?? 6.0;
  bombardKm.addListener(() => saved.setDouble(_bombardKey, bombardKm.value));
  themeMode.addListener(() => saved.setString(_themeKey, themeMode.value.name));
  panelOpen.addListener(() => saved.setBool(_panelKey, panelOpen.value));
  unitSymbols.addListener(
    () => saved.setString(_symbolsKey, unitSymbols.value.name),
  );
  startSpeed.value = startSpeedOf(
    await saved.getInt(_speedKey),
    old: await saved.getInt(_oldSpeedKey),
  );
  newsOnMap.value = await saved.getBool(_newsKey) ?? true;
  movingWelcome.value = await saved.getBool(_movingKey) ?? true;
  startSpeed.addListener(() => saved.setInt(_speedKey, startSpeed.value));
  newsOnMap.addListener(() => saved.setBool(_newsKey, newsOnMap.value));
  movingWelcome.addListener(
    () => saved.setBool(_movingKey, movingWelcome.value),
  );
}

/// The start speed saved as [speed], or else by an older version as [old],
/// in 24ths; the default if none, or not on offer (any more).
int startSpeedOf(int? speed, {int? old}) {
  final saved = speed ?? (old == null ? null : 24 * old);
  return startSpeeds.contains(saved) ? saved! : defaultSpeed;
}

/// The theme mode saved as [name] ("light", "dark", "system"); as the
/// system if none or unknown.
ThemeMode themeModeNamed(String? name) => ThemeMode.values.firstWhere(
  (m) => m.name == name,
  orElse: () => ThemeMode.system,
);

/// The next theme mode for the AppBar's button: system, light, dark, and
/// round again.
ThemeMode nextThemeMode(ThemeMode m) => switch (m) {
  ThemeMode.system => ThemeMode.light,
  ThemeMode.light => ThemeMode.dark,
  ThemeMode.dark => ThemeMode.system,
};
