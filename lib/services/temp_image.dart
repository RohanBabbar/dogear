import 'dart:io';

/// Deletes a photo returned by image_picker, plus the temporary folder
/// image_picker created for it. We never keep photos (SPEC).
///
/// Why the folder: for gallery picks image_picker copies the image into
/// `<cache>/<random-uuid>/<name>.jpg`; deleting only the file leaves the
/// folder behind. And if a resize is requested (maxWidth/maxHeight) it
/// returns a *second*, scaled copy while keeping the original copy in that
/// folder, which is why we don't ask image_picker to resize at all.
void deletePickedImage(String path) {
  final file = File(path);
  final dir = file.parent;
  try {
    if (file.existsSync()) file.deleteSync();
    // Only delete folders image_picker made (UUID-named), never anything
    // else, e.g. the cache root that camera photos are written into.
    if (_uuidFolder.hasMatch(
      dir.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
    )) {
      dir.deleteSync(recursive: true);
    }
  } catch (_) {
    // Already gone, or not ours to delete: nothing useful to do.
  }
}

final _uuidFolder = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);
