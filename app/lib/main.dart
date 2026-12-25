import 'package:material_ui/material_ui.dart';

import 'map/map_screen.dart';

void main() {
  runApp(const OpenProvincesApp());
}

class OpenProvincesApp extends StatelessWidget {
  const OpenProvincesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OpenProvinces',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      ),
      home: Scaffold(
        appBar: AppBar(title: const Text('OpenProvinces')),
        body: const MapScreen(),
      ),
    );
  }
}
