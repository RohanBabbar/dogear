/// Reading status. Stored in SQLite as its name ('reading' / 'finished').
enum BookStatus { reading, finished }

/// A physical book the user is reading. Immutable: use [copyWith] to change.
class Book {
  final int? id; // null until inserted into the database
  final String? isbn; // null for manually entered books without a barcode
  final String title;
  final String author;
  final String? coverUrl;
  final int totalPages;
  final int currentPage;
  final BookStatus status;
  final DateTime addedAt;

  const Book({
    this.id,
    this.isbn,
    required this.title,
    required this.author,
    this.coverUrl,
    required this.totalPages,
    this.currentPage = 0,
    this.status = BookStatus.reading,
    required this.addedAt,
  });

  /// 0.0–1.0, safe against totalPages = 0 and currentPage > totalPages.
  /// A finished book is always full, even if the last snap was before the
  /// end (people rarely snap the final page).
  double get progress {
    if (status == BookStatus.finished) return 1;
    return totalPages <= 0 ? 0 : (currentPage / totalPages).clamp(0.0, 1.0);
  }

  Book copyWith({
    int? id,
    String? isbn,
    String? title,
    String? author,
    String? coverUrl,
    int? totalPages,
    int? currentPage,
    BookStatus? status,
  }) {
    return Book(
      id: id ?? this.id,
      isbn: isbn ?? this.isbn,
      title: title ?? this.title,
      author: author ?? this.author,
      coverUrl: coverUrl ?? this.coverUrl,
      totalPages: totalPages ?? this.totalPages,
      currentPage: currentPage ?? this.currentPage,
      status: status ?? this.status,
      addedAt: addedAt,
    );
  }

  /// Column names match the `books` table in app_database.dart.
  /// Dates are stored as milliseconds since epoch (SQLite has no date type).
  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'isbn': isbn,
    'title': title,
    'author': author,
    'cover_url': coverUrl,
    'total_pages': totalPages,
    'current_page': currentPage,
    'status': status.name,
    'added_at': addedAt.millisecondsSinceEpoch,
  };

  factory Book.fromMap(Map<String, Object?> m) => Book(
    id: m['id'] as int,
    isbn: m['isbn'] as String?,
    title: m['title'] as String,
    author: m['author'] as String,
    coverUrl: m['cover_url'] as String?,
    totalPages: m['total_pages'] as int,
    currentPage: m['current_page'] as int,
    status: BookStatus.values.byName(m['status'] as String),
    addedAt: DateTime.fromMillisecondsSinceEpoch(m['added_at'] as int),
  );
}
