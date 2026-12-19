import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagesnap/models/session.dart';
import 'package:pagesnap/widgets/left_off_card.dart';

Session session({required String pageText, String? note}) => Session(
  bookId: 1,
  page: 66,
  pageText: pageText,
  note: note,
  createdAt: DateTime(2026, 12, 19),
);

Future<void> show(WidgetTester tester, Session s) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: LeftOffCard(latest: s)),
  ),
);

void main() {
  const readable =
      'She closed the door behind her and stood very still for a while.';

  testWidgets('readable text is shown with the note', (tester) async {
    await show(tester, session(pageText: readable, note: 'the twist'));
    expect(find.text('“$readable”'), findsOneWidget);
    expect(find.text('Your note: the twist'), findsOneWidget);
  });

  testWidgets('unreadable text: only the note', (tester) async {
    await show(tester, session(pageText: 'Th3 rOom w s', note: 'the twist'));
    expect(find.textContaining('“'), findsNothing);
    expect(find.text('Your note: the twist'), findsOneWidget);
    expect(find.textContaining("Couldn't read"), findsNothing);
  });

  testWidgets('unreadable text and no note: the page', (tester) async {
    await show(tester, session(pageText: ''));
    expect(find.text('You stopped on p. 66.'), findsOneWidget);
  });
}
