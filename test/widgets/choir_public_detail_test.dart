import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/models/choir_model.dart';
import 'package:choir_management_system/screens/choirs/choir_public_detail_screen.dart';
import 'package:choir_management_system/utils/choir_directory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

ChoirModel choir({bool active = true}) => ChoirModel(
  id: 'c1',
  name: 'Kwaya ya Mt. Gaspar',
  description: 'We sing at the 9am Mass.',
  leaderId: 'secret-leader-id',
  adminId: 'secret-admin-id',
  createdAt: DateTime(2026),
  isActive: active,
  memberCount: 87,
  acronym: 'KMG',
  choirNumber: 4,
  parish: 'St Gaspar',
  diocese: 'Moshi',
  country: 'Tanzania',
  location: 'Majengo',
  schedule: 'Saturdays 4pm',
);

Future<List<ChoirAction>> pump(
  WidgetTester tester,
  ChoirRelation relation, {
  bool active = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(420, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final done = <ChoirAction>[];
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => LanguageController(),
      child: MaterialApp(
        theme: testTheme(),
        home: ChoirPublicDetailScreen(
          choir: choir(active: active),
          relation: relation,
          onAction: (a) async {
            done.add(a);
            return false;
          },
        ),
      ),
    ),
  );
  await tester.pump();
  return done;
}

void main() {
  testWidgets('shows who the choir is and where, and nothing private', (
    tester,
  ) async {
    await pump(tester, ChoirRelation.available);
    expect(find.text('Kwaya ya Mt. Gaspar'), findsWidgets);
    expect(find.textContaining('KMG'), findsWidgets);
    expect(find.text('We sing at the 9am Mass.'), findsOneWidget);
    for (final place in ['St Gaspar', 'Moshi', 'Tanzania', 'Majengo']) {
      expect(find.text(place), findsOneWidget, reason: place);
    }
    expect(find.text('Saturdays 4pm'), findsOneWidget);
    // Not the member count, nor anything about who runs it.
    expect(find.textContaining('87'), findsNothing);
    expect(find.textContaining('secret'), findsNothing);
    expect(
      find.text(
        'Members, attendance and money records are private to the choir.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('someone outside can ask to join, and only that', (tester) async {
    final done = await pump(tester, ChoirRelation.available);
    expect(find.text('Cancel request'), findsNothing);
    await tester.tap(find.text('Request to join'));
    expect(done, [ChoirAction.requestToJoin]);
  });

  testWidgets('someone waiting can cancel, and cannot ask again', (
    tester,
  ) async {
    final done = await pump(tester, ChoirRelation.pending);
    expect(find.text('Request to join'), findsNothing);
    await tester.tap(find.text('Cancel request'));
    expect(done, [ChoirAction.cancelRequest]);
  });

  testWidgets('a switched-off choir says so and offers no button', (
    tester,
  ) async {
    await pump(tester, ChoirRelation.closed, active: false);
    expect(find.text('Request to join'), findsNothing);
    expect(find.text('Cancel request'), findsNothing);
    expect(find.textContaining('switched off'), findsOneWidget);
  });

  testWidgets('dark mode: the choir page has no hard-to-read text', (
    tester,
  ) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await pump(tester, ChoirRelation.available);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
