import 'dart:async';

import 'package:anythink_client/anythink_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/note.dart';
import '../data/providers.dart';
import 'note_editor_screen.dart';
import 'run_action.dart';

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _search(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => ref.read(searchProvider.notifier).set(value),
    );
  }

  void _open([Note? note]) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => NoteEditorScreen(note: note)));

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notesControllerProvider);
    final search = ref.watch(searchProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notes'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(clientProvider).auth.signOut(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _open,
        icon: const Icon(Icons.add),
        label: const Text('New note'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: _search,
              decoration: const InputDecoration(
                hintText: 'Search titles',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: switch (state) {
              // Loaded notes stay on screen while the list reloads.
              AsyncValue(value: final value?, hasError: false) =>
                value.notes.isEmpty
                    ? _Message(
                        search.isEmpty
                            ? 'No notes yet. Write your first one.'
                            : 'No titles match "$search".',
                      )
                    : _NotesList(state: value, onOpen: _open),
              AsyncError(:final error) => _Message(
                error is AnythinkException
                    ? error.message
                    : 'Something went wrong.',
                onRetry: () => ref.invalidate(notesControllerProvider),
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
        ],
      ),
    );
  }
}

class _NotesList extends ConsumerWidget {
  const _NotesList({required this.state, required this.onOpen});

  final NotesState state;
  final void Function(Note note) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(notesControllerProvider.notifier);
    return RefreshIndicator(
      onRefresh: () =>
          runAction(context, () => ref.refresh(notesControllerProvider.future)),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.extentAfter < 300 && state.hasMore) {
            unawaited(runAction(context, controller.loadMore));
          }
          return false;
        },
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: state.notes.length + (state.hasMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == state.notes.length) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final note = state.notes[index];
            return ListTile(
              key: ValueKey(note.id),
              title: Text(
                note.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: note.body.isEmpty
                  ? null
                  : Text(
                      note.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
              trailing: IconButton(
                tooltip: note.pinned ? 'Unpin' : 'Pin',
                icon: Icon(
                  note.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                ),
                onPressed: () =>
                    runAction(context, () => controller.togglePin(note)),
              ),
              onTap: () => onOpen(note),
            );
          },
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          Text(text, textAlign: TextAlign.center),
          if (onRetry != null)
            OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}
