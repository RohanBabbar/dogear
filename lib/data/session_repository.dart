import 'package:sqflite/sqflite.dart';

import '../models/session.dart';
import 'app_database.dart';

/// All SQL for the sessions table.
class SessionRepository {
  final Database _db;
  SessionRepository([Database? db]) : _db = db ?? AppDatabase.instance;

  /// Newest first (for the history list).
  Future<List<Session>> forBook(int bookId) async {
    final rows = await _db.query(
      'sessions',
      where: 'book_id = ?',
      whereArgs: [bookId],
      orderBy: 'created_at DESC',
    );
    return rows.map(Session.fromMap).toList();
  }

  /// Saves the session AND moves the book's currentPage to it, in one
  /// transaction so the two can never disagree.
  Future<Session> insertAndUpdateProgress(Session session) async {
    return _db.transaction((txn) async {
      final id = await txn.insert('sessions', session.toMap());
      await txn.update(
        'books',
        {'current_page': session.page},
        where: 'id = ?',
        whereArgs: [session.bookId],
      );
      return Session(
        id: id,
        bookId: session.bookId,
        page: session.page,
        pageText: session.pageText,
        note: session.note,
        createdAt: session.createdAt,
      );
    });
  }
}
