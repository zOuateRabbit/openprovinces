import 'package:material_ui/material_ui.dart';

import 'forum.dart';
import 'forum_name.dart';

/// A topic just started.
typedef StartedTopic = ({int id, String title});

/// The page to start a topic: its category, title and first post. Closes
/// with the [StartedTopic]; if it is refused, what was typed stays.
class NewTopicScreen extends StatefulWidget {
  const NewTopicScreen({super.key, required this.forum, this.category});

  final Forum forum;

  /// The category picked at first.
  final ForumCategory? category;

  @override
  State<NewTopicScreen> createState() => _NewTopicScreenState();
}

class _NewTopicScreenState extends State<NewTopicScreen> {
  late var _category = widget.category ?? ForumCategory.talk;
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final title = _title.text.trim();
    try {
      if (!await ensureForumName(context, widget.forum)) return;
      final id = await widget.forum.start(_category, title, _body.text.trim());
      if (mounted) Navigator.of(context).pop((id: id, title: title));
    } on Object catch (e) {
      if (mounted) setState(() => _problem = explainForumProblem(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New topic')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in ForumCategory.values)
                      ChoiceChip(
                        label: Text(c.label),
                        selected: c == _category,
                        onSelected: (_) => setState(() => _category = c),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _title,
                  autofocus: true,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    border: OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                  validator: (text) =>
                      text!.trim().length < 3 ? 'At least 3 characters' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _body,
                  minLines: 6,
                  maxLines: 16,
                  maxLength: 5000,
                  decoration: const InputDecoration(
                    labelText: 'Your message',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                  validator: (text) =>
                      text!.trim().isEmpty ? 'Write something' : null,
                ),
                if (_problem case final problem?)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      problem,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  icon: const Icon(Icons.send),
                  label: const Text('Post it'),
                  onPressed: _busy ? null : _start,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
