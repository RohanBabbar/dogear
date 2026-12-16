/// AI recap for a book (filled in on Day 2). Only the latest one per book is
/// kept, so bookId is the primary key and saving replaces the old row.
class Recap {
  final int bookId;
  final String recapText;
  final String question;
  final String answer;
  final DateTime createdAt;

  const Recap({
    required this.bookId,
    required this.recapText,
    required this.question,
    required this.answer,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        'book_id': bookId,
        'recap_text': recapText,
        'question': question,
        'answer': answer,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory Recap.fromMap(Map<String, Object?> m) => Recap(
        bookId: m['book_id'] as int,
        recapText: m['recap_text'] as String,
        question: m['question'] as String,
        answer: m['answer'] as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}
