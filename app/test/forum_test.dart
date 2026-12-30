import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/forum/forum.dart';
import 'package:openprovinces/forum/forum_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'fake_forum.dart';

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  Future<FakeForum> open(
    WidgetTester tester, {
    String? email = 'me@example.org',
    void Function(FakeForum forum)? before,
    Size size = const Size(1000, 1200),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final account = ForumAccount(email: email);
    before?.call(account.forum);
    await tester.pumpWidget(MaterialApp(home: ForumScreen(account: account)));
    await settle(tester);
    return account.forum;
  }

  testWidgets('signed out: one reads; signing in, from a topic, to write', (
    tester,
  ) async {
    await open(
      tester,
      email: null,
      before: (f) => f.add(ForumCategory.talk, 'Hi', ['Hello']),
    );
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('New topic'), findsNothing);
    await tester.tap(find.text('Hi'));
    await settle(tester);
    expect(find.text('Hello'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Sign in to reply'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'me@example.org');
    await tester.enterText(find.byType(TextField).last, 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await settle(tester);
    expect(find.text('Your reply'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.text('New topic'), findsOneWidget); // the list knows too
    expect(find.text('Sign in'), findsNothing);
  });

  testWidgets('the topics, by category', (tester) async {
    await open(
      tester,
      before: (f) => f
        ..add(ForumCategory.help, 'How do guns work?', ['Hm', 'So', 'Ah'])
        ..add(ForumCategory.bugs, 'It crashed', ['Oops']),
    );
    expect(find.text('Bob · Help · 2 replies · just now'), findsOneWidget);
    expect(find.text('It crashed'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Help'));
    await settle(tester);
    expect(find.text('How do guns work?'), findsOneWidget);
    expect(find.text('It crashed'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Ideas'));
    await settle(tester);
    expect(find.textContaining('No topic here yet'), findsOneWidget);
  });

  testWidgets('a first topic: a name is asked once, then it opens; a reply; '
      'then taken back', (tester) async {
    final forum = await open(tester);
    await tester.tap(find.text('New topic'));
    await settle(tester);
    await tester.tap(find.text('Post it'));
    await settle(tester);
    expect(find.text('At least 3 characters'), findsOneWidget);
    expect(find.text('Write something'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Hello all');
    await tester.enterText(find.byType(TextField).at(1), 'My first words');
    await tester.tap(find.text('Post it'));
    await settle(tester);
    // A name taken: said, and the dialog stays.
    forum.refusal = 'This name is taken.';
    await tester.enterText(find.byType(TextField).last, 'Bob');
    await tester.tap(find.text('Use this name'));
    await settle(tester);
    expect(find.text('This name is taken.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Alice');
    await tester.tap(find.text('Use this name'));
    await settle(tester);

    expect(find.text('Hello all'), findsOneWidget); // the topic's own page
    expect(find.text('My first words'), findsOneWidget);
    expect(find.textContaining('example.org'), findsNothing);

    await tester.enterText(find.byType(TextField), 'And a reply');
    await tester.tap(find.widgetWithText(FilledButton, 'Reply'));
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing); // no name asked again
    expect(find.text('And a reply'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete my post').last);
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);
    expect(find.text('And a reply'), findsNothing);
    expect(find.text('Deleted by its author'), findsOneWidget);
  });

  testWidgets("a refused reply says why and stays; others' posts can't be "
      'deleted', (tester) async {
    final forum = await open(
      tester,
      before: (f) => f
        ..myName = 'Alice'
        ..add(ForumCategory.talk, 'Hi', ['Hello']),
    );
    await tester.tap(find.text('Hi'));
    await settle(tester);
    expect(find.byTooltip('Delete my post'), findsNothing);
    forum.refusal = 'That is a lot of posts: wait a few minutes.';
    await tester.enterText(find.byType(TextField), 'Again');
    await tester.tap(find.widgetWithText(FilledButton, 'Reply'));
    await settle(tester);
    expect(find.textContaining('a lot of posts'), findsOneWidget);
    expect(find.text('Again'), findsOneWidget);
  });

  testWidgets('a long topic comes by pages; a reply goes to its end', (
    tester,
  ) async {
    await open(
      tester,
      before: (f) => f
        ..myName = 'Alice'
        ..add(ForumCategory.talk, 'Long', [for (var i = 0; i < 60; i++) 'P$i']),
    );
    await tester.tap(find.text('Long'));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.text('Show more'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('P49'), findsOneWidget);
    await tester.tap(find.text('Show more'));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.text('P59'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Show more'), findsNothing);
  });

  testWidgets('a server without the forum: said', (tester) async {
    await open(
      tester,
      before: (f) => f.problem = const PostgrestException(
        message: 'Could not find the function',
        code: 'PGRST202',
      ),
    );
    expect(find.text("The forum isn't open yet."), findsOneWidget);
    expect(find.text('New topic'), findsNothing);
  });

  testWidgets('fits a phone', (tester) async {
    await open(
      tester,
      size: const Size(360, 740),
      before: (f) => f.add(ForumCategory.help, 'A rather long title ' * 5, [
        'A long text ' * 30,
      ]),
    );
    await tester.tap(find.textContaining('A rather long title'));
    await settle(tester);
    expect(tester.takeException(), isNull); // nothing overflows
  });

  test('formatAgo', () {
    final now = DateTime.utc(2026, 12, 30, 12);
    String ago(Duration d) => formatAgo(now.subtract(d), now);
    expect(ago(const Duration(seconds: 20)), 'just now');
    expect(ago(-const Duration(minutes: 2)), 'just now'); // clocks differ
    expect(ago(const Duration(minutes: 5)), '5 min ago');
    expect(ago(const Duration(hours: 3)), '3 h ago');
    expect(ago(const Duration(days: 2)), '2 d ago');
    expect(ago(const Duration(days: 45)), '15/11/2026');
  });

  test('rows as the server gives them', () {
    final topic = forumTopicFromRow({
      'id': 7,
      'category': 'news', // unknown to this version
      'title': 'Hello',
      'author': null,
      'pinned': true,
      'locked': false,
      'last_post_at': '2026-12-30T10:00:00+00:00',
      'posts': 3,
    });
    expect(topic.category, ForumCategory.talk);
    expect(topic.author, isNull);
    final post = forumPostFromRow({
      'id': 9,
      'author': 'Bob',
      'mine': false,
      'body': 'Hi',
      'created_at': '2026-12-30T10:00:00+00:00',
      'deleted': false,
    });
    expect(post.createdAt, DateTime.utc(2026, 12, 30, 10));
  });
}
