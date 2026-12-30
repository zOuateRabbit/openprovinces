import 'package:material_ui/material_ui.dart';

import 'forum.dart';

/// Makes sure the player has a name to write under, asking for one the
/// first time; false if they gave up. Throws if the server can't be asked.
Future<bool> ensureForumName(BuildContext context, Forum forum) async {
  if (await forum.name() != null) return true;
  if (!context.mounted) return false;
  return await showDialog<bool>(
        context: context,
        builder: (_) => _NameDialog(forum: forum),
      ) ??
      false;
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.forum});

  final Forum forum;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _name = TextEditingController();
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await widget.forum.chooseName(_name.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) setState(() => _problem = explainForumProblem(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Your name on the forum'),
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Everyone can read the forum, without an account too. They see '
            'this name, never your email. You choose it once: it '
            "can't be changed yet.",
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 20,
            decoration: InputDecoration(
              labelText: 'Name',
              border: const OutlineInputBorder(),
              errorText: _problem,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _choose(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _choose,
        child: const Text('Use this name'),
      ),
    ],
  );
}
