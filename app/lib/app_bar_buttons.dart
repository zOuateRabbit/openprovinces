import 'package:material_ui/material_ui.dart';

import 'about.dart';
import 'settings.dart' show nextThemeMode, themeMode;

/// Light, dark, or as the system is: on every screen's AppBar.
class ThemeButton extends StatelessWidget {
  const ThemeButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: themeMode,
    builder: (context, mode, _) => IconButton(
      icon: Icon(switch (mode) {
        ThemeMode.system => Icons.brightness_auto,
        ThemeMode.light => Icons.light_mode,
        ThemeMode.dark => Icons.dark_mode,
      }),
      tooltip: switch (mode) {
        ThemeMode.system => 'Theme: as the system',
        ThemeMode.light => 'Theme: light',
        ThemeMode.dark => 'Theme: dark',
      },
      onPressed: () => themeMode.value = nextThemeMode(mode),
    ),
  );
}

/// The licence and the source code: on every screen's AppBar.
class AboutButton extends StatelessWidget {
  const AboutButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.info_outline),
    tooltip: 'About, source code',
    onPressed: () => showAbout(context),
  );
}
