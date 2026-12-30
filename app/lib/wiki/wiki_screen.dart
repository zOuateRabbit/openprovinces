import 'package:material_ui/material_ui.dart';

import 'wiki_articles.dart';

/// Opens the wiki, at the article [id].
Future<void> showWiki(BuildContext context, {String id = howToPlayId}) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => WikiScreen(first: id)));

/// The wiki: the list of its articles with a search, and the one picked.
/// Side by side in a window; one after the other on a phone.
class WikiScreen extends StatefulWidget {
  const WikiScreen({super.key, this.first = howToPlayId});

  final String first;

  @override
  State<WikiScreen> createState() => _WikiScreenState();
}

class _WikiScreenState extends State<WikiScreen> {
  late String _id = widget.first;

  /// On a phone: the list shows, not the article.
  bool _onList = false;
  final _search = TextEditingController();

  /// Narrower than this, the list and the article don't fit side by side.
  static const _twoPanes = 760.0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _show(String id) => setState(() {
    _id = id;
    _onList = false;
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= _twoPanes;
      final article = _Article(
        // A new article starts from its top.
        key: ValueKey(_id),
        article: wikiArticle(_id),
        onOpen: _show,
      );
      return Scaffold(
        appBar: AppBar(
          title: const Text('Wiki'),
          actions: [
            if (!wide)
              TextButton.icon(
                icon: Icon(_onList ? Icons.article_outlined : Icons.list),
                label: Text(_onList ? 'Article' : 'All articles'),
                onPressed: () => setState(() => _onList = !_onList),
              ),
            const SizedBox(width: 8),
          ],
        ),
        body: wide
            ? Row(
                children: [
                  SizedBox(width: 300, child: _list()),
                  const VerticalDivider(width: 1),
                  Expanded(child: article),
                ],
              )
            : _onList
            ? _list()
            : article,
      );
    },
  );

  Widget _list() {
    final search = _search.text.trim();
    final found = [
      for (final a in wikiArticles)
        if (search.isEmpty || a.matches(search)) a,
    ];
    // A Material of its own, for the tiles' ink.
    return Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search the wiki',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: search.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'Clear',
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
          Expanded(
            child: found.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No article has these words.'),
                  )
                : ListView(
                    children: [
                      for (final a in found)
                        ListTile(
                          leading: Icon(a.icon),
                          title: Text(a.title),
                          subtitle: Text(a.summary),
                          selected: a.id == _id,
                          onTap: () => _show(a.id),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Article extends StatelessWidget {
  const _Article({super.key, required this.article, required this.onOpen});

  final WikiArticle article;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SelectionArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      article.icon,
                      size: 32,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        article.title,
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  article.summary,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                for (final block in article.blocks) _block(theme, block),
                if (article.seeAlso.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('See also', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final other in article.seeAlso.map(wikiArticle))
                        ActionChip(
                          avatar: Icon(other.icon),
                          label: Text(other.title),
                          onPressed: () => onOpen(other.id),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _block(ThemeData theme, WikiBlock block) {
    final body = theme.textTheme.bodyLarge?.copyWith(height: 1.5);
    final scheme = theme.colorScheme;
    return switch (block) {
      WikiTitle(:final text) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Text(text, style: theme.textTheme.titleLarge),
      ),
      WikiText(:final text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(text, style: body),
      ),
      WikiList(:final points) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          children: [
            for (final point in points)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 9, 12, 0),
                      child: Icon(Icons.circle, size: 6, color: scheme.primary),
                    ),
                    Expanded(child: Text(point, style: body)),
                  ],
                ),
              ),
          ],
        ),
      ),
      WikiNote(:final text) => Container(
        margin: const EdgeInsets.only(bottom: 12, top: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.lightbulb_outline,
              size: 20,
              color: scheme.onSecondaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: scheme.onSecondaryContainer),
              ),
            ),
          ],
        ),
      ),
      WikiTable(:final head, :final rows) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder(
            horizontalInside: BorderSide(color: scheme.outlineVariant),
            bottom: BorderSide(color: scheme.outlineVariant),
          ),
          children: [
            TableRow(
              decoration: BoxDecoration(color: scheme.surfaceContainerHigh),
              children: [
                for (final cell in head)
                  _cell(Text(cell, style: theme.textTheme.titleSmall)),
              ],
            ),
            for (final row in rows)
              TableRow(children: [for (final cell in row) _cell(Text(cell))]),
          ],
        ),
      ),
    };
  }

  static Widget _cell(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: child,
  );
}
