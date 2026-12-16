/// One "snap": the page the user stopped on, plus the OCR'd page text.
/// The photo itself is never stored (see SPEC: no photos kept).
class Session {
  final int? id;
  final int bookId;
  final int page;
  final String pageText; // OCR output, trimmed; input for Day 2 recaps
  final String? note;
  final DateTime createdAt;

  const Session({
    this.id,
    required this.bookId,
    required this.page,
    required this.pageText,
    this.note,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'book_id': bookId,
        'page': page,
        'page_text': pageText,
        'note': note,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory Session.fromMap(Map<String, Object?> m) => Session(
        id: m['id'] as int,
        bookId: m['book_id'] as int,
        page: m['page'] as int,
        pageText: m['page_text'] as String,
        note: m['note'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}
