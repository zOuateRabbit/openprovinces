import 'package:material_ui/material_ui.dart';

import 'online/online_config.dart';
import 'settings.dart';
import 'welcome/welcome_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized(); // plugins need it before runApp
  await loadSettings(); // theme and panel as last time
  await startOnline(); // if this build can play online
  runApp(const OpenProvincesApp());
}

/// The colour the app's colours are made from: a muted olive, like an old
/// staff map.
const seedColor = Color(0xFF5D6B3A);

class OpenProvincesApp extends StatelessWidget {
  const OpenProvincesApp({super.key, this.home = const WelcomeScreen()});

  /// The first screen (a test gives one that keeps no files).
  final Widget home;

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
      home: home,
    ),
  );
}
