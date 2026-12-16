import 'package:sqflite/sqflite.dart';

import '../models/book.dart';
import 'app_database.dart';

/// Thrown when inserting a book whose ISBN is already in the library.
class DuplicateIsbnException implements Exception {
  final String isbn;
  DuplicateIsbnException(this.isbn);
  @override
  String toString() => 'This book (ISBN $isbn) is already in your library.';
}

/// All SQL for the books table.
class BookRepository {
  final Database _db;
  BookRepository([Database? db]) : _db = db ?? AppDatabase.instance;

  /// Reading books first, then by most recent activity (last snap, or the
  /// date added if never snapped). Keeps the book you're on at the top.
  Future<List<Book>> getAll() async {
    final rows = await _db.rawQuery('''
      SELECT b.* FROM books b
      ORDER BY
        CASE b.status WHEN 'reading' THEN 0 ELSE 1 END,
        COALESCE(
          (SELECT MAX(s.created_at) FROM sessions s WHERE s.book_id = b.id),
          b.added_at
        ) DESC''');
    return rows.map(Book.fromMap).toList();
  }

  Future<Book?> getById(int id) async {
    final rows = await _db.query(
      'books',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Book.fromMap(rows.first);
  }

  Future<bool> isbnExists(String isbn) async {
    final rows = await _db.query(
      'books',
      columns: ['id'],
      where: 'isbn = ?',
      whereArgs: [isbn],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Returns the book with its new id. Throws [DuplicateIsbnException] if
  /// the ISBN is already stored (the UNIQUE constraint is the real guard;
  /// the pre-check just gives a friendly error).
  Future<Book> insert(Book book) async {
    final isbn = book.isbn;
    if (isbn != null && await isbnExists(isbn)) {
      throw DuplicateIsbnException(isbn);
    }
    final id = await _db.insert('books', book.toMap());
    return book.copyWith(id: id);
  }

  Future<void> update(Book book) async {
    await _db.update(
      'books',
      book.toMap(),
      where: 'id = ?',
      whereArgs: [book.id],
    );
  }

  /// Sessions and recap are removed too (ON DELETE CASCADE).
  Future<void> delete(int id) async {
    await _db.delete('books', where: 'id = ?', whereArgs: [id]);
  }
}
