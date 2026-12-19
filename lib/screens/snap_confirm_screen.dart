import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/library_changed.dart';
import '../data/session_repository.dart';
import '../models/book.dart';
import '../models/session.dart';
import '../services/ocr_service.dart';
import '../services/page_number_detector.dart';
import '../services/temp_image.dart';

/// Runs OCR on a page photo, pre-fills the detected page number, lets the
/// user add a note, and saves the session. Pops `true` when saved.
class SnapConfirmScreen extends StatefulWidget {
  final Book book;
  final String imagePath;

  const SnapConfirmScreen({
    super.key,
    required this.book,
    required this.imagePath,
  });

  @override
  State<SnapConfirmScreen> createState() => _SnapConfirmScreenState();
}

class _SnapConfirmScreenState extends State<SnapConfirmScreen> {
  final _ocr = OcrService();
  final _formKey = GlobalKey<FormState>();
  final _page = TextEditingController();
  final _note = TextEditingController();
  final _pageFocus = FocusNode();

  bool _reading = true;
  bool _saving = false;
  String? _ocrError;
  OcrResult? _result;
  PageDetection? _detection;

  Book get _book => widget.book;

  @override
  void initState() {
    super.initState();
    _runOcr();
  }

  @override
  void dispose() {
    _ocr.close();
    _page.dispose();
    _note.dispose();
    _pageFocus.dispose();
    super.dispose();
  }

  Future<void> _runOcr() async {
    try {
      final result = await _ocr.read(widget.imagePath);
      final detection = PageNumberDetector.detect(
        result.lines,
        lastPage: _book.currentPage,
        totalPages: _book.totalPages,
      );
      _result = result;
      _detection = detection;
      if (detection.page != null) _page.text = '${detection.page}';
    } catch (e) {
      _ocrError = "Couldn't read the page. Enter the page number below.";
      debugPrint('OCR failed: $e');
    } finally {
      // The photo is only needed for OCR. Delete it now (not just on save)
      // so it's also gone if the user backs out. We never keep photos.
      deletePickedImage(widget.imagePath);
    }
    if (!mounted) return;
    setState(() => _reading = false);
    // Nothing plausible → empty field, focused, keyboard up.
    if (_page.text.isEmpty) _pageFocus.requestFocus();
  }

  String? _validatePage(String? v) {
    final n = int.tryParse(v?.trim() ?? '');
    if (n == null || n < 1) return 'Enter the page number';
    if (n > _book.totalPages) {
      return 'This book has ${_book.totalPages} pages';
    }
    return null;
  }

  /// Gentle hint, not an error: going back is allowed (re-reading).
  String? get _pageHint {
    final n = int.tryParse(_page.text.trim());
    if (n != null && n < _book.currentPage) {
      return 'Lower than last time (p. ${_book.currentPage}). '
          "That's fine if you went back.";
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final note = _note.text.trim();
    await SessionRepository().insertAndUpdateProgress(
      Session(
        bookId: _book.id!,
        page: int.parse(_page.text.trim()),
        // Only the saved page's text: on a two-page spread, the column with
        // the page number (see PageColumns).
        pageText: _result?.pageTextFor(int.parse(_page.text.trim())) ?? '',
        note: note.isEmpty ? null : note,
        createdAt: DateTime.now(),
      ),
    );
    unawaited(LibraryChanged.notify()); // widget update runs in background
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Save progress')),
      body: _reading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Reading the page…'),
                ],
              ),
            )
          : _form(context),
    );
  }

  Widget _form(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final detected = _detection?.page != null;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(_book.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          if (_ocrError != null || !detected)
            Card(
              color: scheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _ocrError ??
                      "Couldn't spot the page number. Please type it in.",
                  style: TextStyle(color: scheme.onSecondaryContainer),
                ),
              ),
            ),
          if (_ocrError != null || !detected) const SizedBox(height: 16),
          TextFormField(
            controller: _page,
            focusNode: _pageFocus,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: Theme.of(context).textTheme.headlineMedium,
            decoration: InputDecoration(
              labelText: 'Page',
              suffixText: '/ ${_book.totalPages}',
              border: const OutlineInputBorder(),
              helperText:
                  _pageHint ??
                  (detected ? 'Detected from the photo. Edit if wrong.' : null),
              helperMaxLines: 2,
            ),
            validator: _validatePage,
            onChanged: (_) => setState(() {}), // refresh the hint
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _note,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              hintText: 'e.g. the twist was…',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.sentences,
            maxLines: 3,
            minLines: 1,
            maxLength: 280,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Save'),
            ),
          ),
          // Debug builds only (compiled out of release): shows what OCR saw
          // so detection failures can be reported precisely.
          if (kDebugMode) ...[
            const SizedBox(height: 24),
            _DebugOcrPanel(result: _result, detection: _detection, book: _book),
          ],
        ],
      ),
    );
  }
}

class _DebugOcrPanel extends StatelessWidget {
  final OcrResult? result;
  final PageDetection? detection;
  final Book book;

  const _DebugOcrPanel({
    required this.result,
    required this.detection,
    required this.book,
  });

  @override
  Widget build(BuildContext context) {
    final mono = Theme.of(context).textTheme.bodySmall
        ?.copyWith(fontFamily: 'monospace');
    final candidates = detection?.candidates ?? [];
    return Card(
      child: ExpansionTile(
        title: const Text('Debug: OCR details'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            'lastPage=${book.currentPage}  totalPages=${book.totalPages}\n'
            'picked=${detection?.page ?? "none"}\n'
            'candidates (${candidates.length}):\n'
            '${candidates.isEmpty ? "  none" : candidates.map((c) => "  $c").join("\n")}\n'
            '\nOCR lines (${result?.lines.length ?? 0}, top→bottom, [x y-y]):\n'
            '${result?.lines.map((l) => "  [x${l.left.round()} y${l.top.round()}-${l.bottom.round()}] ${l.text}").join("\n") ?? "  (OCR failed)"}',
            style: mono,
          ),
        ],
      ),
    );
  }
}
