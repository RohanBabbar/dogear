import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/book_repository.dart';
import '../models/book.dart';
import '../services/temp_image.dart';
import 'snap_confirm_screen.dart';

/// "Snap page" for one book: photo (camera or gallery) → SnapConfirmScreen
/// (OCR, page number, note, save). Shared by Book detail and the camera
/// button on each Home row, so the workflow exists once.
class SnapFlow {
  /// Takes or picks a photo; null when the user cancels. Throws when the
  /// camera can't be opened. Replaceable in tests (no camera there).
  @visibleForTesting
  static Future<String?> Function(ImageSource source) pickPhoto = _pick;

  /// The book as it is in the database right now (null: deleted).
  @visibleForTesting
  static Future<Book?> Function(int id) loadBook = (id) =>
      BookRepository().getById(id);

  /// The save screen; pops `true` when a session was saved.
  @visibleForTesting
  static Widget Function(Book book, String imagePath) confirmScreen = (
    book,
    path,
  ) => SnapConfirmScreen(book: book, imagePath: path);

  @visibleForTesting
  static void resetForTest() {
    pickPhoto = _pick;
    loadBook = (id) => BookRepository().getById(id);
    confirmScreen = (book, path) =>
        SnapConfirmScreen(book: book, imagePath: path);
    _busy = false;
  }

  /// One flow at a time: a double tap must not open two cameras.
  static bool _busy = false;

  static Future<String?> _pick(ImageSource source) async {
    // No maxWidth/maxHeight: resizing makes image_picker keep an extra
    // full-size copy (see temp_image.dart). ML Kit downsizes internally.
    final photo = await ImagePicker().pickImage(source: source);
    return photo?.path;
  }

  /// Runs the flow for the book with [bookId]. Returns true when progress
  /// was saved (and has already said so in a snackbar); the caller only
  /// needs to reload. The book is identified by id and re-read from the
  /// database after the photo, so a stale list row can't save progress
  /// to the wrong book or against out-of-date page numbers.
  static Future<bool> run(
    BuildContext context,
    int bookId,
    ImageSource source,
  ) async {
    if (_busy) return false;
    _busy = true;
    try {
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context);
      void say(String text, {SnackBarAction? action}) => messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text), action: action));

      final String? path;
      try {
        path = await pickPhoto(source);
      } catch (e) {
        debugPrint('Camera failed: $e');
        if (source == ImageSource.camera) {
          say(
            "Couldn't open the camera.",
            action: SnackBarAction(
              label: 'Pick from gallery',
              onPressed: () {
                if (context.mounted) {
                  run(context, bookId, ImageSource.gallery);
                }
              },
            ),
          );
        } else {
          say("Couldn't open the gallery.");
        }
        return false;
      }
      if (path == null) return false; // cancelled

      final book = await loadBook(bookId);
      if (book == null) {
        deletePickedImage(path); // we never keep photos
        say('This book is no longer in your library.');
        return false;
      }
      final saved = await navigator.push<bool>(
        MaterialPageRoute(builder: (_) => confirmScreen(book, path!)),
      );
      if (saved != true) return false;
      say('Progress saved');
      return true;
    } finally {
      _busy = false;
    }
  }
}
