import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Opens the single SQLite database file and creates the schema.
///
/// One shared connection for the whole app (opened once in main()).
/// Repositories receive it and hold all the SQL.
class AppDatabase {
  AppDatabase._();

  static const _fileName = 'pagesnap.db';
  // Bump this and add an onUpgrade step whenever the schema changes.
  static const _version = 1;

  static Database? _db;

  static Database get instance {
    final db = _db;
    if (db == null) {
      throw StateError('AppDatabase.open() must be called in main() first');
    }
    return db;
  }

  static Future<void> open() async {
    if (_db != null) return;
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, _fileName),
      version: _version,
      // SQLite ignores FOREIGN KEY / ON DELETE CASCADE unless this pragma is
      // on for every connection. Needed so deleting a book removes its
      // sessions and recap.
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createSchema,
    );
    await _ensureDeviceId(_db!);
  }

  static Future<void> _createSchema(Database db, int version) async {
    // isbn is UNIQUE so the same barcode can't be added twice. SQLite allows
    // many NULLs in a UNIQUE column, so manual books without ISBN are fine.
    await db.execute('''
      CREATE TABLE books (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        isbn TEXT UNIQUE,
        title TEXT NOT NULL,
        author TEXT NOT NULL,
        cover_url TEXT,
        total_pages INTEGER NOT NULL,
        current_page INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'reading',
        added_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        book_id INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        page INTEGER NOT NULL,
        page_text TEXT NOT NULL,
        note TEXT,
        created_at INTEGER NOT NULL
      )''');
    await db.execute(
      'CREATE INDEX idx_sessions_book ON sessions(book_id, created_at)',
    );
    // Created now (used on Day 2) so no migration is needed later.
    // book_id is the primary key: only the latest recap per book is kept.
    await db.execute('''
      CREATE TABLE recaps (
        book_id INTEGER PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
        recap_text TEXT NOT NULL,
        question TEXT NOT NULL,
        answer TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )''');
    // Tiny key/value table for app settings like the device id.
    await db.execute('''
      CREATE TABLE app_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )''');
  }

  /// Random id generated on first launch; used only for recap rate limiting
  /// on Day 2. Not tied to the user or hardware.
  static Future<void> _ensureDeviceId(Database db) async {
    await db.insert(
      'app_meta',
      {'key': 'device_id', 'value': const Uuid().v4()},
      // IGNORE = keep the existing id if one was already stored.
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  static Future<String> deviceId() async {
    final rows = await instance.query(
      'app_meta',
      where: 'key = ?',
      whereArgs: ['device_id'],
      limit: 1,
    );
    return rows.first['value'] as String;
  }
}
