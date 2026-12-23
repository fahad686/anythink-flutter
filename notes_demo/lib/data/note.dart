import 'package:flutter/foundation.dart';

@immutable
class Note {
  const Note({
    required this.id,
    required this.title,
    required this.body,
    required this.pinned,
    required this.updatedAt,
  });

  factory Note.fromJson(Map<String, Object?> json) => Note(
    id: (json['id']! as num).toInt(),
    title: json['title'] as String? ?? '',
    body: json['body'] as String? ?? '',
    pinned: json['pinned'] as bool? ?? false,
    updatedAt: DateTime.parse(json['updated_at']! as String),
  );

  final int id;
  final String title;
  final String body;
  final bool pinned;
  final DateTime updatedAt;
}
