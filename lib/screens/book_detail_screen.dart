import 'dart:async';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/book_repository.dart';
import '../data/session_repository.dart';
import '../models/book.dart';
import '../models/session.dart';
import '../services/cover_cache.dart';
import '../services/library_changed.dart';
import '../widgets/book_cover.dart';
import '../widgets/book_progress.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/empty_state.dart';
import '../widgets/left_off_card.dart';
import '../widgets/section_header.dart';
import 'snap_confirm_screen.dart';

enum _MenuAction { toggleFinished, editPages, delete }

/// One book: cover, progress, "Snap page", recap placeholder (Day 2),
/// session history, and the finish / edit pages / delete actions.
class BookDetailScreen extends StatefulWidget {
  final int bookId;
  const BookDetailScreen({super.key, required this.bookId});

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  final _books = BookRepository();
  final _sessions = SessionRepository();
  Book? _book;
  bool _loaded = false; // distinguishes "loading" from "book was deleted"
  List<Session> _history = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = await _books.getById(widget.bookId);
    final history = await _sessions.forBook(widget.bookId);
    if (!mounted) return;
    setState(() {
      _book = book;
      _loaded = true;
      _history = history;
    });
  }

  Future<void> _snap(ImageSource source) async {
    final book = _book;
    if (book == null) return;
    final XFile? photo;
    try {
      // No maxWidth/maxHeight: resizing makes image_picker keep an extra
      // full-size copy (see temp_image.dart). ML Kit downsizes internally.
      photo = await ImagePicker().pickImage(source: source);
    } catch (e) {
      _showMessage("Couldn't open the camera. Try \"Pick from gallery\".");
      return;
    }
    if (photo == null || !mounted) return; // cancelled
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SnapConfirmScreen(book: book, imagePath: photo!.path),
      ),
    );
    if (saved == true) {
      await _load();
      _showMessage('Progress saved');
    }
  }

  Future<void> _onMenu(_MenuAction action) async {
    switch (action) {
      case _MenuAction.toggleFinished:
        await _toggleFinished();
      case _MenuAction.editPages:
        await _editPageCount();
      case _MenuAction.delete:
        await _deleteBook();
    }
  }

  Future<void> _toggleFinished() async {
    final book = _book!;
    final finishing = book.status == BookStatus.reading;
    // currentPage is left alone: "un-finishing" then returns you to where
    // you really were, and history stays truthful.
    await _books.update(
      book.copyWith(
        status: finishing ? BookStatus.finished : BookStatus.reading,
      ),
    );
    unawaited(LibraryChanged.notify());
    await _load();
    _showMessage(finishing ? 'Marked as finished' : 'Back to reading');
  }

  Future<void> _editPageCount() async {
    final book = _book!;
    final newTotal = await showDialog<int>(
      context: context,
      builder: (_) => _PageCountDialog(book: book),
    );
    if (newTotal == null || newTotal == book.totalPages) return;
    await _books.update(book.copyWith(totalPages: newTotal));
    unawaited(LibraryChanged.notify());
    await _load();
    _showMessage('Page count updated');
  }

  Future<void> _deleteBook() async {
    final book = _book!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete book?'),
        content: Text(
          '"${book.title}" and its ${_history.length} saved '
          '${_history.length == 1 ? 'session' : 'sessions'} will be removed. '
          'This can\'t be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _books.delete(book.id!); // sessions + recap go too (CASCADE)
    await CoverCache.delete(book.id!);
    unawaited(LibraryChanged.notify());
    if (!mounted) return;
    // Home awaits this screen and reloads, so the book disappears there.
    Navigator.of(context).pop();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final editorial = EditorialText.of(context);
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (book != null)
            PopupMenuButton<_MenuAction>(
              onSelected: _onMenu,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _MenuAction.toggleFinished,
                  child: Text(
                    book.status == BookStatus.reading
                        ? 'Mark as finished'
                        : 'Mark as reading',
                  ),
                ),
                const PopupMenuItem(
                  value: _MenuAction.editPages,
                  child: Text('Edit page count'),
                ),
                const PopupMenuItem(
                  value: _MenuAction.delete,
                  child: Text('Delete book'),
                ),
              ],
            ),
        ],
      ),
      body: book == null
          // A widget tap can point at a book deleted since.
          ? (_loaded
                ? const EmptyState(
                    icon: Icons.menu_book_outlined,
                    title: 'This book is no longer in your library.',
                  )
                : const Center(child: CircularProgressIndicator()))
          : ListView(
              padding: const EdgeInsets.all(Space.lg),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BookCover(
                      coverUrl: book.coverUrl,
                      title: book.title,
                      width: 90,
                      bookId: book.id,
                    ),
                    const SizedBox(width: Space.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(book.title, style: editorial.bookTitleLarge),
                          if (book.author.isNotEmpty) ...[
                            const SizedBox(height: Space.xs),
                            Text(book.author, style: editorial.byline),
                          ],
                          const SizedBox(height: Space.lg),
                          BookProgress(book: book),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.xl),
                FilledButton.icon(
                  style: AppTheme.prominentButton(context),
                  onPressed: () => _snap(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Snap page'),
                ),
                const SizedBox(height: Space.sm),
                OutlinedButton.icon(
                  onPressed: () => _snap(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Pick from gallery'),
                ),
                const SizedBox(height: Space.xl),
                LeftOffCard(latest: _history.isEmpty ? null : _history.first),
                const SizedBox(height: Space.xl),
                const SectionHeader('History'),
                if (_history.isEmpty)
                  const EmptyState(
                    compact: true,
                    icon: Icons.history,
                    title: 'No pages snapped yet.',
                  )
                else
                  for (final s in _history) _SessionTile(session: s),
              ],
            ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  final Session session;
  const _SessionTile({required this.session});

  @override
  Widget build(BuildContext context) {
    final note = session.note;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        child: Text(
          '${session.page}',
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
      title: Text('Page ${session.page}'),
      subtitle: Text(
        note == null || note.isEmpty
            ? _formatDate(session.createdAt)
            : '${_formatDate(session.createdAt)}\n$note',
      ),
      isThreeLine: note != null && note.isNotEmpty,
    );
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "Today 14:05" / "Yesterday 09:30" / "3 Dec 2026, 21:10".
/// Hand-rolled to avoid pulling in the `intl` package for one line.
String _formatDate(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final time =
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  final daysAgo = today.difference(day).inDays;
  if (daysAgo == 0) return 'Today $time';
  if (daysAgo == 1) return 'Yesterday $time';
  return '${d.day} ${_months[d.month - 1]} ${d.year}, $time';
}

/// Asks for a new total page count. Pops the int, or null on cancel.
class _PageCountDialog extends StatefulWidget {
  final Book book;
  const _PageCountDialog({required this.book});

  @override
  State<_PageCountDialog> createState() => _PageCountDialogState();
}

class _PageCountDialogState extends State<_PageCountDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controller = TextEditingController(
    text: '${widget.book.totalPages}',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, int.parse(_controller.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.book.currentPage;
    return AlertDialog(
      title: const Text('Edit page count'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Total pages',
            helperText: 'The last numbered page of your copy',
          ),
          onFieldSubmitted: (_) => _save(),
          validator: (v) {
            final n = int.tryParse(v?.trim() ?? '');
            if (n == null || n < 1) return 'Enter a number above 0';
            if (n > 9999) return 'That seems too many pages';
            // Below the saved page would push progress past 100%.
            if (n < current) return "You're already on page $current";
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
