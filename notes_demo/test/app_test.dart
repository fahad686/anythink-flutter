import 'package:anythink_client/anythink_client.dart';
import 'package:anythink_client/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes_demo/data/providers.dart';
import 'package:notes_demo/ui/app.dart';

void main() {
  late FakeAnythinkServer server;
  late AnythinkClient client;

  setUp(() async {
    server = FakeAnythinkServer();
    client = AnythinkClient(projectId: 1, httpClient: server.client);
    await client.auth.register(
      firstName: 'Ada',
      lastName: 'Lovelace',
      email: 'ada@example.com',
      password: 'Str0ng!pass',
    );
  });

  Future<void> start(WidgetTester tester, {bool signedIn = true}) async {
    if (signedIn) {
      await client.auth.signIn(
        email: 'ada@example.com',
        password: 'Str0ng!pass',
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: const NotesApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> addNote(String title) => client
      .entity('notes', fromJson: (json) => json)
      .create({'title': title, 'body': '', 'pinned': false});

  testWidgets('a wrong password shows the message from the API', (
    tester,
  ) async {
    await start(tester, signedIn: false);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'ada@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'wrong',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Invalid email or password'), findsOneWidget);
  });

  testWidgets('register, write a note, edit it and delete it', (tester) async {
    await start(tester, signedIn: false);
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    for (final (label, value) in [
      ('First name', 'Grace'),
      ('Last name', 'Hopper'),
      ('Email', 'grace@example.com'),
      ('Password', 'Str0ng!pass'),
    ]) {
      await tester.enterText(find.widgetWithText(TextFormField, label), value);
    }
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet. Write your first one.'), findsOneWidget);

    await tester.tap(find.text('New note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Milk');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Milk'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Milk'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Milk'), 'Oat milk');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Oat milk'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Oat milk'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('pinned notes move to the top', (tester) async {
    await start(tester);
    await addNote('Older');
    await addNote('Newer');
    await tester.pumpWidget(const SizedBox());
    await start(tester);
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Older'),
        matching: find.byTooltip('Pin'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Unpin'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Older')).dy,
      lessThan(tester.getTopLeft(find.text('Newer')).dy),
    );
  });

  testWidgets('search narrows the list, also with a comma', (tester) async {
    await client.auth.signIn(email: 'ada@example.com', password: 'Str0ng!pass');
    await addNote('Milk and eggs');
    await addNote('Milk only');
    await start(tester);
    await tester.enterText(find.byType(TextField), 'milk, eggs');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Milk and eggs'), findsOneWidget);
    expect(find.text('Milk only'), findsNothing);
  });

  testWidgets('scrolling loads every page', (tester) async {
    await client.auth.signIn(email: 'ada@example.com', password: 'Str0ng!pass');
    for (var i = 1; i <= 60; i++) {
      await addNote('Note $i');
    }
    await start(tester);
    await tester.scrollUntilVisible(
      find.text('Note 1'),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 60,
    );
    expect(find.text('Note 1'), findsOneWidget);
  });

  testWidgets('a failed save keeps the text and says why', (tester) async {
    await start(tester);
    await tester.tap(find.text('New note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Draft');
    server.offline = true;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Could not reach Anythink.'), findsOneWidget);
    expect(find.text('Draft'), findsOneWidget);
  });

  testWidgets('a session that cannot be renewed returns to sign-in', (
    tester,
  ) async {
    await start(tester);
    server
      ..expireAccessTokens()
      ..revokeRefreshTokens();
    await tester.tap(find.text('New note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Late');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });
}
