import 'package:material_ui/material_ui.dart';

import '../online/account.dart';
import '../online/account_screen.dart';
import 'forum.dart';
import 'new_topic_screen.dart';
import 'topic_screen.dart';

/// Opens the forum of [account].
Future<void> showForum(BuildContext context, OnlineAccount account) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ForumScreen(account: account)),
    );

/// The forum: its topics, by category or all, and a new one. Signed out,
/// one reads, and it offers to sign in to write.
class ForumScreen extends StatefulWidget {
  const ForumScreen({super.key, required this.account});

  final OnlineAccount account;

  @override
  State<ForumScreen> createState() => _ForumScreenState();
}

class _ForumScreenState extends State<ForumScreen> {
  Forum get _forum => widget.account.forum;
  bool get _signedIn => widget.account.email != null;

  ForumCategory? _category; // null: all
  List<ForumTopic>? _topics; // null: not there yet
  String? _problem;
  bool _more = false; // there may be more after these

  /// Which question the answer is for: a late answer to an older one (another
  /// category picked meanwhile) is dropped.
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  /// Asks for the topics; [more]: those after the ones shown.
  Future<void> _ask({bool more = false}) async {
    final asked = ++_asked;
    final before = more ? _topics ?? const <ForumTopic>[] : <ForumTopic>[];
    try {
      final got = await _forum.topics(_category, skip: before.length);
      if (!mounted || asked != _asked) return;
      final known = {for (final t in before) t.id};
      setState(() {
        // One written in meanwhile moved up: not shown twice.
        _topics = [
          ...before,
          for (final t in got)
            if (!known.contains(t.id)) t,
        ];
        _more = got.length == forumPage;
        _problem = null;
      });
    } on Object catch (e) {
      if (!mounted || asked != _asked) return;
      setState(() => _problem = explainForumProblem(e));
    }
  }

  void _pick(ForumCategory? category) {
    setState(() {
      _category = category;
      _topics = null;
      _problem = null;
    });
    _ask();
  }

  Future<void> _signIn({required bool create}) async {
    await showAccountScreen(context, widget.account, create: create);
    if (mounted) setState(() {});
  }

  Future<void> _open(int id, String title, {bool locked = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TopicScreen(
          account: widget.account,
          id: id,
          title: title,
          locked: locked,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {}); // perhaps signed in there
    _ask();
  }

  Future<void> _start() async {
    final started = await Navigator.of(context).push(
      MaterialPageRoute<StartedTopic>(
        builder: (_) => NewTopicScreen(forum: _forum, category: _category),
      ),
    );
    if (started != null && mounted) await _open(started.id, started.title);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Forum'),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
          onPressed: _ask,
        ),
        const SizedBox(width: 8),
      ],
    ),
    floatingActionButton: _signedIn && _topics != null
        ? FloatingActionButton.extended(
            icon: const Icon(Icons.add),
            label: const Text('New topic'),
            onPressed: _start,
          )
        : null,
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: _list(),
      ),
    ),
  );

  /// Signed out, above the topics: how to write.
  Widget _signedOut() => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('Sign in to ask, answer or share an idea.'),
        FilledButton(
          onPressed: () => _signIn(create: false),
          child: const Text('Sign in'),
        ),
        OutlinedButton(
          onPressed: () => _signIn(create: true),
          child: const Text('Create an account'),
        ),
      ],
    ),
  );

  Widget _list() {
    final topics = _topics;
    return ListView(
      // Room under the last topic for the New topic button.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        if (!_signedIn) _signedOut(),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in [null, ...ForumCategory.values])
              ChoiceChip(
                label: Text(c?.label ?? 'All'),
                selected: c == _category,
                onSelected: (_) => _pick(c),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (_problem case final problem?)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              problem,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          )
        else if (topics == null)
          const Center(child: CircularProgressIndicator())
        else if (topics.isEmpty)
          const Text('No topic here yet.'),
        for (final t in topics ?? const <ForumTopic>[]) _tile(t),
        if (topics != null && _more)
          Center(
            child: TextButton(
              onPressed: () => _ask(more: true),
              child: const Text('Show more'),
            ),
          ),
      ],
    );
  }

  Widget _tile(ForumTopic t) {
    final replies = t.posts > 0 ? t.posts - 1 : 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(switch (t.category) {
          ForumCategory.help => Icons.help_outline,
          ForumCategory.ideas => Icons.lightbulb_outline,
          ForumCategory.bugs => Icons.bug_report_outlined,
          ForumCategory.talk => Icons.chat_bubble_outline,
        }),
        title: Text(t.title),
        subtitle: Text(
          '${t.author ?? 'Somebody'} · ${t.category.label} · '
          '$replies ${replies == 1 ? 'reply' : 'replies'} · '
          '${formatAgo(t.lastPostAt, DateTime.now())}',
        ),
        trailing: t.pinned || t.locked
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (t.pinned)
                    const Tooltip(
                      message: 'Pinned',
                      child: Icon(Icons.push_pin_outlined, size: 20),
                    ),
                  if (t.locked)
                    const Tooltip(
                      message: 'Closed',
                      child: Icon(Icons.lock_outline, size: 20),
                    ),
                ],
              )
            : null,
        onTap: () => _open(t.id, t.title, locked: t.locked),
      ),
    );
  }
}
