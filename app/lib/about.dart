import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where the game's source code is. The AGPL asks for this offer to
/// everyone who plays it over a network, so it must stay in the app.
final sourceCode = Uri.parse('https://github.com/zOuateRabbit/OpenProvinces');

/// What the app is: its licence, its source code, and (View licenses)
/// those of the packages it uses.
void showAbout(BuildContext context) => showAboutDialog(
  context: context,
  applicationName: 'OpenProvinces',
  children: [
    const Text(
      'A free, open-source grand strategy game, under the GNU Affero '
      'General Public License v3.0: you may use, study, change and share it.',
    ),
    const SizedBox(height: 12),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        icon: const Icon(Icons.code),
        label: const Text('Source code'),
        onPressed: () => launchUrl(sourceCode),
      ),
    ),
  ],
);
