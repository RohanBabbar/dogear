import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../services/library_changed.dart';
import '../data/book_repository.dart';
import '../models/book.dart';
import '../widgets/book_cover.dart';
import 'book_detail_screen.dart';
import 'scanner_screen.dart';
import '../widgets/book_progress.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/empty_state.dart';

/// List of the user's books, most recently read first.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _books = BookRepository();
  List<Book>? _list; // null = still loading

  @override
  void initState() {
    super.initState();
    _load();
    // Reload whenever data changes anywhere (e.g. a snap saved from a book
    // that was opened via the widget, not from this list).
    LibraryChanged.version.addListener(_load);
  }

  @override
  void dispose() {
    LibraryChanged.version.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final list = await _books.getAll();
    if (!mounted) return; // screen may have closed while we awaited
    setState(() => _list = list);
  }

  Future<void> _addBook() async {
    // Scanner → (lookup) → confirm screen. Whatever happened, reload when
    // the user comes back; cheap with a handful of books.
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const ScannerScreen()));
    await _load();
  }

  Future<void> _openBook(Book book) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => BookDetailScreen(bookId: book.id!)),
    );
    await _load(); // progress may have changed
  }

  /// Debug builds only: fill the list so the home screen can be checked
  /// before "Add book" exists.
  Future<void> _addSampleBooks() async {
    final now = DateTime.now();
    final samples = [
      Book(
        isbn: '9780141439518',
        title: 'Pride and Prejudice',
        author: 'Jane Austen',
        coverUrl: 'https://books.google.com/books/content?id=s1gVAAAAYAAJ&printsec=frontcover&img=1&zoom=1',
        totalPages: 480,
        currentPage: 142,
        addedAt: now,
      ),
      Book(
        title: 'A book with no cover and a rather long title',
        author: 'Unknown Author',
        totalPages: 300,
        currentPage: 12,
        addedAt: now.subtract(const Duration(days: 1)),
      ),
      Book(
        title: 'Finished Example',
        author: 'Someone',
        totalPages: 200,
        currentPage: 200,
        status: BookStatus.finished,
        addedAt: now.subtract(const Duration(days: 2)),
      ),
    ];
    for (final b in samples) {
      try {
        await _books.insert(b);
      } on DuplicateIsbnException {
        // Already added on a previous tap; ignore.
      }
    }
    await LibraryChanged.notify();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      appBar: AppBar(title: const Text('PageSnap')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addBook,
        icon: const Icon(Icons.add),
        label: const Text('Add book'),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : list.isEmpty
          ? _emptyState(context)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                // Bottom padding so the FAB never covers the last book.
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.sm,
                  Space.lg,
                  96, // FAB height + margins
                ),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: Space.md),
                itemBuilder: (context, i) =>
                    _BookTile(book: list[i], onTap: () => _openBook(list[i])),
              ),
            ),
    );
  }

  Widget _emptyState(BuildContext context) {
    return EmptyState(
      icon: Icons.menu_book_outlined,
      title: 'No books yet',
      message:
          'Tap "Add book" and scan the barcode on the back of the book '
          "you're reading.",
      action: kDebugMode
          ? OutlinedButton(
              onPressed: _addSampleBooks,
              child: const Text('Debug: add sample books'),
            )
          : null,
    );
  }
}

class _BookTile extends StatelessWidget {
  final Book book;
  final VoidCallback onTap;
  const _BookTile({required this.book, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final editorial = EditorialText.of(context);
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Row(
            children: [
              BookCover(
                coverUrl: book.coverUrl,
                title: book.title,
                bookId: book.id,
              ),
              const SizedBox(width: Space.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title,
                      style: editorial.bookTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      book.author,
                      style: editorial.byline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: Space.md),
                    BookProgress(book: book),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
