import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/book_lookup_service.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/book_cover.dart';
import '../widgets/empty_state.dart';

/// What the search screen hands back: a picked match, or "enter manually".
class TitleSearchChoice {
  final BookInfo? info; // null = user chose manual entry
  const TitleSearchChoice.picked(BookInfo this.info);
  const TitleSearchChoice.manual() : info = null;
}

/// Search Open Library by title (or title + author). Pops a
/// [TitleSearchChoice], or null if the user just went back.
class TitleSearchScreen extends StatefulWidget {
  final String initialQuery;
  const TitleSearchScreen({super.key, this.initialQuery = ''});

  @override
  State<TitleSearchScreen> createState() => _TitleSearchScreenState();
}

class _TitleSearchScreenState extends State<TitleSearchScreen> {
  final _lookup = BookLookupService();
  late final TextEditingController _query;
  Timer? _debounce;

  bool _loading = false;
  SearchResult? _result;
  // Each search gets a number; replies to older searches are ignored, so a
  // slow early request can't overwrite newer results.
  int _searchId = 0;

  @override
  void initState() {
    super.initState();
    _query = TextEditingController(text: widget.initialQuery);
    if (widget.initialQuery.trim().isNotEmpty) _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  /// Search shortly after typing stops (not on every keystroke: Open
  /// Library is a free service and each request takes ~1s).
  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      if (_query.text.trim().length >= 3) _search();
    });
  }

  Future<void> _search() async {
    _debounce?.cancel();
    final q = _query.text.trim();
    if (q.isEmpty) return;
    final id = ++_searchId;
    setState(() => _loading = true);
    final result = await _lookup.searchByTitle(q);
    if (!mounted || id != _searchId) return;
    setState(() {
      _loading = false;
      _result = result;
    });
  }

  void _pick(BookInfo info) =>
      Navigator.of(context).pop(TitleSearchChoice.picked(info));

  void _manual() => Navigator.of(context).pop(const TitleSearchChoice.manual());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _query,
          autofocus: widget.initialQuery.isEmpty,
          textInputAction: TextInputAction.search,
          textCapitalization: TextCapitalization.sentences,
          // Bare text in the app bar: switch off the theme's boxed field.
          decoration: const InputDecoration(
            hintText: 'Book title (and author)',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: EdgeInsets.zero,
          ),
          onChanged: _onChanged,
          onSubmitted: (_) => _search(),
        ),
        actions: [
          IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search),
            onPressed: _search,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_loading) const LinearProgressIndicator(),
          Expanded(child: _body(context)),
          // Manual entry is always one tap away: the final fallback.
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                Space.sm,
                Space.lg,
                Space.lg,
              ),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _manual,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text("Can't find it? Enter manually"),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final result = _result;
    if (result == null) {
      return const EmptyState(
        icon: Icons.search,
        title: 'Search by title',
        message: 'Type the title, e.g. "dorian gray". Adding the author helps.',
      );
    }
    switch (result.status) {
      case LookupStatus.offline:
        return const EmptyState(
          icon: Icons.wifi_off,
          title: 'No internet connection',
          message: 'You can still enter the book manually.',
        );
      case LookupStatus.notFound:
        return const EmptyState(
          icon: Icons.search_off,
          title: 'No matches',
          message: 'Try fewer words, or enter the book manually.',
        );
      case LookupStatus.found:
        return ListView.separated(
          itemCount: result.hits.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final hit = result.hits[i];
            final details = [
              ?hit.info.author,
              if (hit.year != null) '${hit.year}',
            ].join(' · ');
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: Space.lg,
                vertical: Space.xs,
              ),
              leading: BookCover(
                coverUrl: hit.info.coverUrl,
                title: hit.info.title ?? '',
                width: 40,
              ),
              title: Text(
                hit.info.title ?? '',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: EditorialText.of(context).bookTitle,
              ),
              subtitle: details.isEmpty ? null : Text(details),
              onTap: () => _pick(hit.info),
            );
          },
        );
    }
  }
}
