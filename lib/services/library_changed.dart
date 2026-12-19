import 'package:flutter/foundation.dart';

import 'home_widget_service.dart';

/// Call after ANY change to books or sessions.
///
/// WHY one place: the widget must update on every save/edit/delete, and
/// screens that aren't on top (e.g. Home, when a book was opened from the
/// widget) need to know to reload. Listening to [version] is the
/// plain-Flutter way to do that (≈ a tiny observer/pub-sub).
class LibraryChanged {
  static final version = ValueNotifier<int>(0);

  static Future<void> notify() async {
    version.value++;
    await HomeWidgetService.refresh();
  }
}
