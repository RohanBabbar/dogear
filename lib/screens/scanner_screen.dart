import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/book_repository.dart';
import '../services/book_lookup_service.dart';
import '../services/isbn.dart';
import '../services/temp_image.dart';
import '../theme/tokens.dart';
import 'confirm_book_screen.dart';
import 'title_search_screen.dart';

/// Live barcode scanner. On a valid ISBN: duplicate check → online lookup →
/// replaces itself with the confirm screen. Also offers "Pick from gallery"
/// (emulator testing / photo taken earlier) and "Enter manually".
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  // Book barcodes are EAN-13; limiting formats makes detection faster and
  // avoids reacting to QR codes etc.
  final _controller = MobileScannerController(formats: [BarcodeFormat.ean13]);
  final _books = BookRepository();
  final _lookup = BookLookupService();

  // The camera reports the same barcode many times per second; while one
  // is being handled, ignore the rest.
  bool _busy = false;
  String? _status; // shown over the camera while busy
  String? _lastRejected; // don't re-show the same "duplicate" message

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_busy) return;
    for (final b in capture.barcodes) {
      final isbn = Isbn.normalize(b.rawValue ?? '');
      if (isbn != null && isbn != _lastRejected) {
        _handleIsbn(isbn);
        return;
      }
    }
  }

  Future<void> _handleIsbn(String isbn) async {
    setState(() {
      _busy = true;
      _status = 'Checking your library…';
    });

    // Check locally first: no point calling the network for a duplicate.
    if (await _books.isbnExists(isbn)) {
      _lastRejected = isbn;
      _showMessage('This book is already in your library.');
      setState(() {
        _busy = false;
        _status = null;
      });
      return;
    }

    setState(() => _status = 'Looking up book…');
    await _controller.stop(); // free the camera while we wait
    final result = await _lookup.lookup(isbn);
    await _openConfirm(isbn, result);
  }

  /// Opens the confirm screen, then closes the scanner once it's done.
  ///
  /// Not pushReplacement: that would complete Home's `await push(...)` as
  /// soon as the confirm screen opens, so Home would reload *before* the
  /// book is saved. Waiting here keeps "Home reloads after save" true, and
  /// Back from confirm still lands on Home (the scanner pops right after).
  Future<void> _openConfirm(String? isbn, LookupResult? result) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConfirmBookScreen(isbn: isbn, lookup: result),
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickFromGallery() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return; // user cancelled
    try {
      final capture = await _controller.analyzeImage(
        picked.path,
        formats: [BarcodeFormat.ean13],
      );
      final isbns = (capture?.barcodes ?? [])
          .map((b) => Isbn.normalize(b.rawValue ?? ''))
          .whereType<String>();
      if (isbns.isEmpty) {
        _showMessage('No book barcode found in that photo.');
        return;
      }
      _lastRejected = null; // a deliberate pick should always be handled
      await _handleIsbn(isbns.first);
    } finally {
      // image_picker hands us a temporary copy; the gallery original is
      // untouched. Delete the copy: we never keep photos.
      deletePickedImage(picked.path);
    }
  }

  /// Title search → confirm screen pre-filled (no ISBN: a title matches
  /// many editions, and a wrong ISBN would break the duplicate check).
  Future<void> _searchByTitle() async {
    await _controller.stop(); // free the camera while searching
    if (!mounted) return;
    final choice = await Navigator.of(context).push<TitleSearchChoice>(
      MaterialPageRoute(builder: (_) => const TitleSearchScreen()),
    );
    if (choice == null) {
      // Back from search: return to scanning.
      if (mounted) await _controller.start();
      return;
    }
    final info = choice.info;
    await _openConfirm(
      null,
      info == null ? null : LookupResult(LookupStatus.found, info),
    );
  }

  Future<void> _enterManually() async {
    await _controller.stop(); // free the camera while the form is open
    await _openConfirm(null, null);
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    // Two buttons share a row: the theme's 24 dp side padding would wrap
    // "Pick from gallery" onto two lines.
    final halfWidth = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Add book')),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: _onDetect,
                  errorBuilder: (context, error) => _cameraError(error),
                ),
                // Simple target frame so users know where to aim.
                Center(
                  child: Container(
                    width: 280,
                    height: 150,
                    decoration: BoxDecoration(
                      // White over a live camera image, in both themes.
                      border: Border.all(color: Colors.white, width: 3),
                      borderRadius: Radii.controlBorder,
                    ),
                  ),
                ),
                if (_status != null)
                  Container(
                    color: Colors.black54,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: Space.lg),
                        Text(
                          _status!,
                          style: textTheme.bodyLarge?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Container(
            color: scheme.surface,
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              Space.lg,
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Text(
                    'Point the camera at the barcode on the back cover.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: _busy ? null : _searchByTitle,
                      icon: const Icon(Icons.search),
                      label: const Text('Search by title'),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: halfWidth,
                          onPressed: _busy ? null : _pickFromGallery,
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Pick from gallery'),
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: halfWidth,
                          onPressed: _busy ? null : _enterManually,
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Enter manually'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cameraError(MobileScannerException error) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.all(Space.xl),
      alignment: Alignment.center,
      child: Text(
        denied
            ? 'Camera permission is off. Allow it in Settings, or use '
                  '"Pick from gallery" / "Enter manually" below.'
            : 'Camera unavailable. Use "Pick from gallery" or '
                  '"Enter manually" below.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Colors.white),
      ),
    );
  }
}
