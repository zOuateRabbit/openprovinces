import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'map/map_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized(); // plugins need it before runApp
  // The theme chosen last time, saved again at each change.
  final settings = SharedPreferencesAsync();
  themeMode.value = themeModeNamed(await settings.getString(_themeKey));
  themeMode.addListener(
    () => settings.setString(_themeKey, themeMode.value.name),
  );
  runApp(const OpenProvincesApp());
}

/// Light, dark, or as the system is: chosen with the AppBar's button, and
/// kept between runs (see main).
final themeMode = ValueNotifier(ThemeMode.system);

/// Where the theme choice is saved.
const _themeKey = 'themeMode';

/// The theme mode saved as [name] ("light", "dark", "system"); as the
/// system if none or unknown.
ThemeMode themeModeNamed(String? name) => ThemeMode.values.firstWhere(
  (m) => m.name == name,
  orElse: () => ThemeMode.system,
);

/// The colour the app's colours are made from: a muted olive, like an old
/// staff map.
const seedColor = Color(0xFF5D6B3A);

class OpenProvincesApp extends StatelessWidget {
  const OpenProvincesApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: themeMode,
    builder: (context, mode, _) => MaterialApp(
      title: 'OpenProvinces',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seedColor)),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.dark,
        ),
      ),
      themeMode: mode,
      home: const MapScreen(),
    ),
  );
}

/// The next theme mode for the AppBar's button: system, light, dark, and
/// round again.
ThemeMode nextThemeMode(ThemeMode m) => switch (m) {
  ThemeMode.system => ThemeMode.light,
  ThemeMode.light => ThemeMode.dark,
  ThemeMode.dark => ThemeMode.system,
};
