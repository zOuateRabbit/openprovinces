import 'package:material_ui/material_ui.dart';

import '../online/account.dart';
import '../online/account_screen.dart';
import 'forum.dart';
import 'forum_name.dart';

/// A topic: its posts, the oldest first, and a reply under them.
class TopicScreen extends StatefulWidget {
  const TopicScreen({
    super.key,
    required this.account,
    required this.id,
    required this.title,
    this.locked = false,
  });

  /// Whose forum it is; signed out, one reads without replying.
  final OnlineAccount account;
  final int id;
  final String title;

  /// Closed: nobody replies any more.
  final bool locked;

  @override
  State<TopicScreen> createState() => _TopicScreenState();
}

class _TopicScreenState extends State<TopicScreen> {
  Forum get _forum => widget.account.forum;

  List<ForumPost>? _posts; // null: not there yet
  bool _more = false; // there are more after these
  String? _problem; // reading
  String? _refused; // replying
  bool _busy = false;
  final _reply = TextEditingController();

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  /// Asks for the posts after those shown; [afresh]: for them all again (as
  /// many as shown), e.g. after deleting one.
  Future<void> _ask({bool afresh = false}) async {
    final shown = _posts?.length ?? 0;
    try {
      var posts = afresh ? <ForumPost>[] : [...?_posts];
      List<ForumPost> got;
      do {
        got = await _forum.posts(widget.id, skip: posts.length);
        posts = [...posts, ...got];
      } while (got.length == forumPage && posts.length < shown);
      if (!mounted) return;
      setState(() {
        _posts = posts;
        _more = got.length == forumPage;
        _problem = null;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _problem = explainForumProblem(e));
    }
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (_busy || text.isEmpty) return;
    setState(() {
      _busy = true;
      _refused = null;
    });
    try {
      if (!await ensureForumName(context, _forum)) return;
      await _forum.reply(widget.id, text);
      _reply.clear();
      // Up to the new one, at the end.
      do {
        await _ask();
      } while (mounted && _more && _problem == null);
    } on Object catch (e) {
      if (mounted) setState(() => _refused = explainForumProblem(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Signs in, then asks again: some posts may be ours.
  Future<void> _signIn() async {
    if (await showAccountScreen(context, widget.account, create: false) &&
        mounted) {
      setState(() {});
      await _ask(afresh: true);
    }
  }

  Future<void> _delete(ForumPost post) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this post?'),
        content: const Text('Its words are gone for everyone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await _forum.delete(post.id);
      await _ask(afresh: true);
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(explainForumProblem(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final posts = _posts;
    final error = TextStyle(color: theme.colorScheme.error);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_problem case final problem?) Text(problem, style: error),
              if (posts == null && _problem == null)
                const Center(child: CircularProgressIndicator()),
              for (final post in posts ?? const <ForumPost>[])
                _PostCard(
                  post,
                  onDelete: post.mine && !post.deleted
                      ? () => _delete(post)
                      : null,
                ),
              if (posts != null && _more)
                Center(
                  child: TextButton(
                    onPressed: _ask,
                    child: const Text('Show more'),
                  ),
                ),
              const SizedBox(height: 8),
              if (widget.locked)
                const Text('This topic is closed: no more replies.')
              else if (widget.account.email == null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    onPressed: _signIn,
                    child: const Text('Sign in to reply'),
                  ),
                )
              else if (posts != null) ...[
                TextField(
                  controller: _reply,
                  minLines: 3,
                  maxLines: 10,
                  maxLength: 5000,
                  decoration: InputDecoration(
                    labelText: 'Your reply',
                    alignLabelWithHint: true,
                    border: const OutlineInputBorder(),
                    errorText: _refused,
                    errorMaxLines: 3,
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.send),
                    label: const Text('Reply'),
                    onPressed: _busy ? null : _send,
                  ),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard(this.post, {required this.onDelete});

  final ForumPost post;

  /// Null: not ours to delete.
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final author = post.author ?? 'Somebody';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    child: Text(author.characters.first.toUpperCase()),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: author,
                        style: theme.textTheme.titleSmall,
                        children: [
                          TextSpan(
                            text:
                                '  ${formatAgo(post.createdAt, DateTime.now())}',
                            style: quiet,
                          ),
                        ],
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onDelete != null)
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20),
                      tooltip: 'Delete my post',
                      onPressed: onDelete,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: post.deleted
                  ? Text('Deleted by its author', style: quiet)
                  : SelectableText(post.body),
            ),
          ],
        ),
      ),
    );
  }
}
