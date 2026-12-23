import 'dart:io';
import 'dart:math';

import 'package:anythink_client/anythink_client.dart';

/// Checks the package against a real project that is set up as the README says.
///
/// It registers two throwaway users, which stay in the project, and deletes the
/// notes it makes.
///
///     dart run tool/live_check.dart PROJECT_ID API_URL
Future<void> main(List<String> args) async {
  final projectId = int.parse(args[0]);
  final baseUrl = Uri.parse(args[1]);
  final random = Random.secure();
  final run = DateTime.now().millisecondsSinceEpoch;
  var failures = 0;

  void check(String name, bool passed, [Object? detail]) {
    if (!passed) failures++;
    print(
      '${passed ? 'ok  ' : 'FAIL'} $name${passed || detail == null ? '' : ': $detail'}',
    );
  }

  Future<AnythinkClient> signUp(String name) async {
    final client = AnythinkClient(projectId: projectId, baseUrl: baseUrl);
    final email = 'live-check-$name-$run@example.com';
    final password =
        'Aa1!${List.generate(20, (_) => random.nextInt(36).toRadixString(36)).join()}';
    await client.auth.register(
      firstName: 'Live',
      lastName: 'Check',
      email: email,
      password: password,
    );
    await client.auth.signIn(email: email, password: password);
    return client;
  }

  AnythinkEntity<Map<String, Object?>> notes(AnythinkClient client) =>
      client.entity('notes', fromJson: (json) => json);

  final a = await signUp('a');
  final b = await signUp('b');
  final made = <int>[];
  try {
    final me = await a.auth.currentUser();
    check('current user', me.email.contains('live-check-a'));
    check('permissions', me.can('notes:create'), me.permissions);

    for (final title in ['Milk and eggs', 'Milk only', 'Tea & "toast" چائے']) {
      final note = await notes(
        a,
      ).create({'title': title, 'body': 'x', 'pinned': false});
      made.add(note['id']! as int);
    }
    check('create', made.length == 3);

    await notes(a).update(made.first, {'pinned': true});
    final updated = await notes(a).get(made.first);
    check(
      'update changes one field',
      updated['pinned'] == true && updated['title'] == 'Milk and eggs',
      updated,
    );
    check(
      'updated_at is a date',
      DateTime.tryParse('${updated['updated_at']}') != null,
      updated['updated_at'],
    );

    final page = await notes(
      a,
    ).list(pageSize: 2, sortBy: 'updated_at', descending: true);
    check(
      'paging',
      page.items.length == 2 && page.totalItems == 3 && page.hasNextPage,
    );
    check('newest first', page.items.first['id'] == made.first, page.items);
    check('all pages', (await notes(a).all(pageSize: 2).toList()).length == 3);

    Future<List<Object?>> titles(List<Filter> where) async => [
      for (final note in (await notes(a).list(where: where)).items)
        note['title'],
    ];
    var found = await titles([Filter.contains('title', 'MILK')]);
    check('contains ignores case', found.length == 2, found);
    found = await titles([Filter.contains('title', '& "toast" چائے')]);
    check('symbols and Urdu in a filter', found.length == 1, found);
    found = await titles([Filter.equals('pinned', true)]);
    check('boolean filter', found.length == 1, found);

    check('user B sees no notes', (await notes(b).list()).totalItems == 0);
    for (final (name, action) in <(String, Future<Object?> Function())>[
      ('read', () => notes(b).get(made.first)),
      ('change', () => notes(b).update(made.first, {'title': 'Taken'})),
    ]) {
      try {
        await action();
        check('user B cannot $name a note of user A', false, 'it was allowed');
      } on AnythinkApiException catch (error) {
        check(
          'user B cannot $name a note of user A',
          error.isNotFound || error.isForbidden,
          error.statusCode,
        );
      }
    }
    // The API answers 204 here, so look at the note itself.
    await notes(b).delete(made.first);
    check(
      'the note of user A is unchanged',
      (await notes(a).get(made.first))['title'] == 'Milk and eggs',
    );

    // A broken access token must lead to one refresh and a working request.
    final before = a.auth.session!;
    await a.auth.setSession(
      AnythinkSession(
        accessToken: 'broken',
        refreshToken: before.refreshToken,
        expiresAt: before.expiresAt,
      ),
    );
    final results = await Future.wait([
      for (var i = 0; i < 5; i++) notes(a).list(),
    ]);
    check(
      'five requests recover from a bad token',
      results.every((result) => result.totalItems == 3),
    );
    check(
      'the refresh token was replaced',
      a.auth.session!.refreshToken != before.refreshToken,
    );

    try {
      await a.auth.signIn(email: 'nobody-$run@example.com', password: 'x');
      check('wrong sign-in is refused', false);
    } on AnythinkApiException catch (error) {
      check('wrong sign-in is refused', error.isUnauthorized, error);
      print('     message: ${error.message}');
    }
    try {
      await a.auth.register(
        firstName: 'x',
        lastName: 'x',
        email: 'weak-$run@example.com',
        password: 'short',
      );
      check('weak password is refused', false);
    } on AnythinkApiException catch (error) {
      check(
        'weak password is refused by field',
        error.fieldErrors.isNotEmpty,
        error,
      );
    }
  } finally {
    for (final id in made) {
      await notes(a).delete(id);
    }
  }
  check('delete', (await notes(a).list()).totalItems == 0);

  final last = a.auth.session!;
  await a.auth.signOut();
  await a.auth.setSession(last);
  try {
    await a.auth.refresh();
    check('sign-out revokes the refresh token', false);
  } on AnythinkSessionExpiredException {
    check('sign-out revokes the refresh token', true);
  }

  await b.auth.signOut();
  await a.close();
  await b.close();
  print(failures == 0 ? 'All checks passed.' : '$failures checks failed.');
  exitCode = failures == 0 ? 0 : 1;
}
