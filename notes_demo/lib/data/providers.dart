import 'package:anythink_client/anythink_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'note.dart';

/// Set in `main`, and replaced in tests.
final clientProvider = Provider<AnythinkClient>(
  (ref) => throw UnimplementedError('Override clientProvider'),
);

/// Whether someone is signed in. It loads while the stored session is read.
final signedInProvider = StreamProvider<bool>((ref) async* {
  final auth = ref.watch(clientProvider).auth;
  yield await auth.restore() != null;
  yield* auth.changes.map((session) => session != null).distinct();
});

final notesProvider = Provider<AnythinkEntity<Note>>(
  (ref) => ref.watch(clientProvider).entity('notes', fromJson: Note.fromJson),
);

class SearchQuery extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value.trim();
}

final searchProvider = NotifierProvider.autoDispose<SearchQuery, String>(
  SearchQuery.new,
);

/// What the list shows: the notes loaded so far, and whether there are more.
class NotesState {
  const NotesState({
    required this.notes,
    required this.page,
    required this.hasMore,
  });

  final List<Note> notes;
  final int page;
  final bool hasMore;
}

class NotesController extends AsyncNotifier<NotesState> {
  static const _pageSize = 25;
  bool _loadingMore = false;

  @override
  Future<NotesState> build() async {
    final result = await _fetch(ref.watch(searchProvider), 1);
    return NotesState(
      notes: _pinnedFirst(result.items),
      page: 1,
      hasMore: result.hasNextPage,
    );
  }

  /// A filter cannot hold a comma, so this looks for the longest part.
  static String _searchTerm(String search) => search
      .split(',')
      .map((part) => part.trim())
      .reduce((a, b) => b.length > a.length ? b : a);

  Future<AnythinkPage<Note>> _fetch(String search, int page) => ref
      .read(notesProvider)
      .list(
        where: [
          if (_searchTerm(search) case final term when term.isNotEmpty)
            Filter.contains('title', term),
        ],
        page: page,
        pageSize: _pageSize,
        sortBy: 'updated_at',
        descending: true,
      );

  /// Loads the next page. Does nothing while one is loading or at the end.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || _loadingMore) return;
    _loadingMore = true;
    try {
      final search = ref.read(searchProvider);
      final result = await _fetch(search, current.page + 1);
      // Drop the page if the list was reloaded in the meantime.
      if (!ref.mounted || !identical(state.value, current)) return;
      final known = {for (final note in current.notes) note.id};
      state = AsyncData(
        NotesState(
          notes: _pinnedFirst([
            ...current.notes,
            ...result.items.where((note) => !known.contains(note.id)),
          ]),
          page: result.page,
          hasMore: result.hasNextPage,
        ),
      );
    } finally {
      _loadingMore = false;
    }
  }

  Future<void> save({
    int? id,
    required String title,
    required String body,
  }) async {
    final notes = ref.read(notesProvider);
    final values = {'title': title, 'body': body};
    if (id == null) {
      await notes.create({...values, 'pinned': false});
    } else {
      await notes.update(id, values);
    }
    await _reload();
  }

  Future<void> togglePin(Note note) async {
    await ref.read(notesProvider).update(note.id, {'pinned': !note.pinned});
    await _reload();
  }

  Future<void> delete(int id) async {
    await ref.read(notesProvider).delete(id);
    await _reload();
  }

  Future<void> _reload() async {
    if (!ref.mounted) return;
    ref.invalidateSelf();
    await future;
  }

  /// Pinned notes lead within what is loaded. Order is otherwise kept.
  static List<Note> _pinnedFirst(List<Note> notes) => [
    ...notes.where((note) => note.pinned),
    ...notes.where((note) => !note.pinned),
  ];
}

final notesControllerProvider =
    AsyncNotifierProvider.autoDispose<NotesController, NotesState>(
      NotesController.new,
      // The client already retries what is safe to retry.
      retry: (_, _) => null,
    );
