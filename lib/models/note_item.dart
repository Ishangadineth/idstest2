enum NoteType { text, audio }

class NoteItem {
  final String id;
  final NoteType type;
  final String content;
  final String? audioPath;
  final DateTime createdAt;

  NoteItem({
    required this.id,
    required this.type,
    required this.content,
    this.audioPath,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'type': type.index,
      'content': content,
      'audioPath': audioPath,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory NoteItem.fromMap(Map<String, dynamic> map) {
    return NoteItem(
      id: map['id'],
      type: NoteType.values[map['type']],
      content: map['content'],
      audioPath: map['audioPath'],
      createdAt: DateTime.parse(map['createdAt']),
    );
  }
}
