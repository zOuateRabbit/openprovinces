import 'package:material_ui/material_ui.dart';

import 'clock_bar.dart' show formatStoryTime;
import 'save_files.dart';

/// Asks which save of [store] to load: the saves newest first, each with
/// its story time and when it was saved (the autosave marked). Returns the
/// one picked, or null if cancelled.
Future<SaveEntry?> showLoadDialog(BuildContext context, SaveStore store) =>
    showDialog<SaveEntry>(
      context: context,
      builder: (context) => LoadDialog(saves: store.list()),
    );

/// The Load popup (see [showLoadDialog]).
class LoadDialog extends StatelessWidget {
  const LoadDialog({super.key, required this.saves});

  final Future<List<SaveEntry>> saves;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Load a game'),
    content: SizedBox(
      width: 420,
      child: FutureBuilder(
        future: saves,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text("Can't read the saves: ${snapshot.error}");
          }
          final list = snapshot.data;
          if (list == null) {
            return const SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (list.isEmpty) return const Text('No saved games yet.');
          return ListView(
            shrinkWrap: true,
            children: [
              for (final s in list)
                ListTile(
                  leading: Icon(s.autosave ? Icons.history : Icons.save),
                  title: Text(formatStoryTime(s.storyTime)),
                  subtitle: Text(
                    '${s.autosave ? 'Autosave' : 'Saved'} '
                    '${formatSavedAt(s.savedAt)}',
                  ),
                  onTap: () => Navigator.pop(context, s),
                ),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
    ],
  );
}

/// When a save was made, in real (local) time: "29/12/2026 10:42".
String formatSavedAt(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year} '
      '${two(t.hour)}:${two(t.minute)}';
}
