import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/wiki/wiki_articles.dart';
import 'package:openprovinces/wiki/wiki_screen.dart';

void main() {
  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: WikiScreen()));
    await tester.pump();
  }

  test('every link leads to an article, every table is whole', () {
    expect({for (final a in wikiArticles) a.id}.length, wikiArticles.length);
    for (final a in wikiArticles) {
      expect(a.seeAlso, isNot(contains(a.id)));
      a.seeAlso.forEach(wikiArticle); // throws if there is none
      for (final table in a.blocks.whereType<WikiTable>()) {
        for (final row in table.rows) {
          expect(row.length, table.head.length, reason: a.id);
        }
      }
    }
  });

  test('its figures are written well', () {
    final words = [
      for (final a in wikiArticles) ...a.blocks.expand((b) => b.words),
    ].join('\n');
    expect(words, contains('25 km a story day')); // not "25.0" or "25.00"
    expect(words, contains('×1.25'));
    expect(words, contains('5k money, 20k materials')); // the fortress
    expect(words, contains('12 hours')); // a gun
    expect(words, isNot(contains('.0 ')));
    // Only what the app's own font has: a browser would fetch the rest
    // from Google.
    expect(RegExp(r'[^\x00-\xFF–—’“”…−]').allMatches(words), isEmpty);
  });

  testWidgets('a window: the list beside the article, search, links', (
    tester,
  ) async {
    await open(tester, const Size(1200, 900));
    expect(find.text('Your first moves'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'fortress');
    await tester.pump();
    expect(find.text('Time and speed'), findsNothing);
    await tester.tap(find.text('Cities and buildings').first);
    await tester.pump();
    expect(find.text('Upkeep and damage'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zeppelin');
    await tester.pump();
    expect(find.text('No article has these words.'), findsOneWidget);

    final link = find.widgetWithText(ActionChip, 'Resources');
    await tester.ensureVisible(link);
    await tester.pump();
    await tester.tap(link);
    await tester.pump();
    expect(find.text('Money, food and materials'), findsWidgets);
  });

  testWidgets('a phone: every article fits, the list on its own', (
    tester,
  ) async {
    await open(tester, const Size(360, 740));
    for (final a in wikiArticles) {
      await tester.tap(find.text('All articles'));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text(a.title),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text(a.title));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: a.id); // no overflow
      expect(find.text(a.summary), findsOneWidget);
    }
  });
}
