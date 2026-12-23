import 'package:anythink_client/anythink_client.dart';

typedef Note = ({int id, String title});

Future<void> main() async {
  final client = AnythinkClient(projectId: 12345678);
  final notes = client.entity<Note>(
    'notes',
    fromJson: (json) =>
        (id: json['id']! as int, title: json['title']! as String),
  );

  try {
    await client.auth.signIn(email: 'ada@example.com', password: 'Str0ng!pass');
    final note = await notes.create({'title': 'Buy milk'});
    await notes.update(note.id, {'title': 'Buy oat milk'});

    final page = await notes.list(
      where: [Filter.contains('title', 'milk')],
      sortBy: 'updated_at',
      descending: true,
    );
    for (final note in page.items) {
      print('${note.id}: ${note.title}');
    }
  } on AnythinkException catch (error) {
    print(error.message);
  } finally {
    await client.close();
  }
}
