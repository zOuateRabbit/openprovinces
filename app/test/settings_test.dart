import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:openprovinces/settings.dart';

void main() {
  test('a saved theme mode is read back by its name', () {
    for (final m in ThemeMode.values) {
      expect(themeModeNamed(m.name), m);
    }
  });

  test('nothing saved, or something unknown: as the system', () {
    expect(themeModeNamed(null), ThemeMode.system);
    expect(themeModeNamed('purple'), ThemeMode.system);
  });
}
