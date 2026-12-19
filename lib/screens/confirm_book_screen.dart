import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/library_changed.dart';
import '../data/book_repository.dart';
import '../models/book.dart';
import '../services/book_lookup_service.dart';
import '../services/isbn.dart';
import '../widgets/book_cover.dart';
import 'title_search_screen.dart';

/// Review/edit book details before saving. Used for both scanned books
/// (pre-filled from the lookup) and manual entry (everything empty).
class ConfirmBookScreen extends StatefulWidget {
  final String? isbn; // null = manual entry without a scan
  final LookupResult? lookup; // null = manual entry

  const ConfirmBookScreen({
    super.key,
    required this.isbn,
    required this.lookup,
  });

  @override
  State<ConfirmBookScreen> createState() => _ConfirmBookScreenState();
}

class _ConfirmBookScreenState extends State<ConfirmBookScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _author;
  late final TextEditingController _pages;
  late final TextEditingController _isbn;
  String? _coverUrl;
  bool _saving = false;
  // Page count came from an online source (lookup or title search), so we
  // ask the user to check it rather than highlighting an empty field.
  late bool _pagesFetched;
  // Fields were filled from a title search after a failed ISBN lookup.
  bool _filledFromSearch = false;

  BookInfo? get _info => widget.lookup?.info;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: _info?.title ?? '');
    _author = TextEditingController(text: _info?.author ?? '');
    _pages = TextEditingController(text: _info?.totalPages?.toString() ?? '');
    _isbn = TextEditingController(text: widget.isbn ?? '');
    _coverUrl = _info?.coverUrl;
    _pagesFetched = _info?.totalPages != null;
  }

  @override
  void dispose() {
    _title.dispose();
    _author.dispose();
    _pages.dispose();
    _isbn.dispose();
    super.dispose();
  }

  /// Explains why fields are empty, if they are.
  String? get _banner {
    if (_filledFromSearch) return null;
    switch (widget.lookup?.status) {
      case LookupStatus.notFound:
        // Say the barcode WAS read, so it doesn't look like a scan failure
        // (common with local reprints that aren't in the book databases).
        return 'Scanned ISBN ${widget.isbn}, but it isn\'t in the online '
            'book databases. Search by title, or enter the details.';
      case LookupStatus.offline:
        return 'No internet connection. Enter the details manually.';
      case LookupStatus.found:
      case null:
        return null;
    }
  }

  /// ISBN not found → search by title; a picked match fills the form but
  /// keeps the scanned ISBN (it's the user's actual edition).
  Future<void> _searchByTitle() async {
    final choice = await Navigator.of(context).push<TitleSearchChoice>(
      MaterialPageRoute(
        builder: (_) => TitleSearchScreen(initialQuery: _title.text.trim()),
      ),
    );
    final info = choice?.info;
    if (info == null || !mounted) return; // back, or chose manual entry
    setState(() {
      _filledFromSearch = true;
      _title.text = info.title ?? _title.text;
      _author.text = info.author ?? _author.text;
      if (info.totalPages != null) {
        _pages.text = '${info.totalPages}';
        _pagesFetched = true;
      }
      _coverUrl = info.coverUrl ?? _coverUrl;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final isbnText = _isbn.text.trim();
    final book = Book(
      isbn: isbnText.isEmpty ? null : Isbn.normalize(isbnText),
      title: _title.text.trim(),
      author: _author.text.trim(),
      coverUrl: _coverUrl,
      totalPages: int.parse(_pages.text.trim()),
      addedAt: DateTime.now(),
    );
    try {
      await BookRepository().insert(book);
      // Also downloads the cover to a local file for the widget.
      unawaited(LibraryChanged.notify());
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on DuplicateIsbnException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final banner = _banner;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.lookup == null ? 'Add book' : 'Confirm book'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (banner != null) ...[
              Card(
                color: scheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        banner,
                        style: TextStyle(color: scheme.onSecondaryContainer),
                      ),
                      if (widget.lookup?.status == LookupStatus.notFound)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _searchByTitle,
                            icon: const Icon(Icons.search),
                            label: const Text('Search by title'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (_coverUrl != null) ...[
              Center(
                child: BookCover(
                  coverUrl: _coverUrl,
                  title: _title.text,
                  width: 110,
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _coverUrl = null),
                  child: const Text('Remove cover'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'Title *',
                border: OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.sentences,
              // Focus title first when nothing was fetched (manual entry).
              autofocus: _info == null,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Title is required' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _author,
              decoration: const InputDecoration(
                labelText: 'Author',
                border: OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 16),
            // Page count drives the progress bar and page detection, and is
            // often missing/wrong online, so it's required and called out.
            TextFormField(
              controller: _pages,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              // Book found but no page count → jump straight here.
              autofocus: _info != null && !_pagesFetched,
              decoration: InputDecoration(
                labelText: 'Total pages *',
                border: const OutlineInputBorder(),
                helperText: _pagesFetched
                    ? 'From the online listing; check the last numbered page '
                          'of your copy'
                    : 'Look up the last numbered page of your copy',
                helperMaxLines: 2,
                // Highlight the field when we couldn't fill it.
                filled: !_pagesFetched,
                fillColor: scheme.tertiaryContainer.withValues(alpha: 0.4),
              ),
              validator: (v) {
                final n = int.tryParse(v?.trim() ?? '');
                if (n == null || n <= 0) return 'Enter the number of pages';
                if (n > 9999) return 'That seems too many pages';
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _isbn,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'ISBN (optional)',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final s = v?.trim() ?? '';
                if (s.isEmpty) return null;
                return Isbn.normalize(s) == null
                    ? "That doesn't look like a valid ISBN"
                    : null;
              },
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Add to my books'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
