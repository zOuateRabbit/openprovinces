import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The player's settings, kept between runs: each a notifier the app
/// listens to; [loadSettings] reads them at start and saves each change.

/// Light, dark, or as the system is: chosen with the AppBar's button.
final themeMode = ValueNotifier(ThemeMode.system);

/// Whether the side panel shows (hidden: the map has the whole width).
final panelOpen = ValueNotifier(true);

const _themeKey = 'themeMode';
const _panelKey = 'panelOpen';

/// Reads the saved settings into the notifiers, then saves every change.
Future<void> loadSettings() async {
  final saved = SharedPreferencesAsync();
  themeMode.value = themeModeNamed(await saved.getString(_themeKey));
  panelOpen.value = await saved.getBool(_panelKey) ?? true;
  themeMode.addListener(() => saved.setString(_themeKey, themeMode.value.name));
  panelOpen.addListener(() => saved.setBool(_panelKey, panelOpen.value));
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
