import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/book_repository.dart';
import '../models/book.dart';
import '../widgets/book_cover.dart';
import '../widgets/book_progress.dart';
import 'snap_confirm_screen.dart';

/// One book: progress + "Snap page". (Fleshed out in Step 4.)
class BookDetailScreen extends StatefulWidget {
  final int bookId;
  const BookDetailScreen({super.key, required this.bookId});

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  final _books = BookRepository();
  Book? _book;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final book = await _books.getById(widget.bookId);
    if (!mounted) return;
    setState(() => _book = book);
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

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BookCover(
                      coverUrl: book.coverUrl,
                      title: book.title,
                      width: 90,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(book.title, style: textTheme.titleLarge),
                          Text(book.author, style: textTheme.bodyMedium),
                          const SizedBox(height: 16),
                          BookProgress(book: book),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () => _snap(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('Snap page', style: TextStyle(fontSize: 18)),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _snap(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Pick from gallery'),
                ),
              ],
            ),
    );
  }
}
