import 'package:material_ui/material_ui.dart';

import 'map/map_screen.dart';

void main() {
  runApp(const OpenProvincesApp());
}

/// Light, dark, or as the system is: chosen with the AppBar's button.
/// Later: kept between runs.
final themeMode = ValueNotifier(ThemeMode.system);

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
