import 'package:choir_management_system/controllers/choir_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/theme/app_brightness.dart';
import 'package:choir_management_system/widgets/choir_pick_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../helpers/contrast_audit.dart';

ChoirModel choir(
  String id,
  String name, {
  String? parish,
  String? diocese,
  int members = 0,
}) => ChoirModel(
  id: id,
  name: name,
  description: '',
  leaderId: 'l',
  adminId: 'a',
  createdAt: DateTime(2026),
  parish: parish,
  diocese: diocese,
  memberCount: members,
);

class _Choirs extends ChoirController {
  _Choirs(this._list);
  final List<ChoirModel> _list;
  @override
  List<ChoirModel> get choirs => _list;
}

void main() {
  group('the choir helpers', () {
    final list = [
      choir('2', 'youth choir', parish: 'St Peter', diocese: 'Arusha'),
      choir('1', 'Cecilia Choir', parish: 'St Joseph'),
      choir('3', 'Angels'),
    ];

    test('they are in alphabetical order, any case', () {
      expect(filterChoirs(list, '').map((c) => c.id), ['3', '1', '2']);
    });

    test('a search matches the name or the place', () {
      expect(filterChoirs(list, 'ceci').map((c) => c.id), ['1']);
      expect(filterChoirs(list, 'arusha').map((c) => c.id), ['2']);
      expect(filterChoirs(list, 'st ').map((c) => c.id), ['1', '2']);
      expect(filterChoirs(list, 'zzz'), isEmpty);
    });

    test('the place line joins what the choir has', () {
      expect(choirPlaceLine(list[0]), 'St Peter · Arusha');
      expect(choirPlaceLine(list[2]), '');
    });
  });

  group('the page', () {
    Future<void> show(
      WidgetTester tester,
      List<ChoirModel> choirs, {
      double width = 1000,
      ValueChanged<ChoirModel>? onPicked,
    }) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ChoirController>.value(
              value: _Choirs(choirs),
            ),
            ChangeNotifierProvider(create: (_) => LanguageController()),
          ],
          child: MaterialApp(
            theme: testTheme(),
            home: Scaffold(
              body: ChoirPickList(
                icon: Icons.people_outline,
                onPicked: onPicked ?? (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('each choir is a card with its place and its members', (
      tester,
    ) async {
      await show(tester, [
        choir(
          '1',
          'St Cecilia Choir',
          parish: 'St Joseph',
          diocese: 'Arusha',
          members: 24,
        ),
        choir('2', 'Youth Choir'),
      ]);
      expect(find.text('St Cecilia Choir'), findsOneWidget);
      expect(find.text('St Joseph · Arusha'), findsOneWidget);
      expect(find.text('24 Members'), findsOneWidget);
      expect(find.text('Youth Choir'), findsOneWidget);
      expect(find.byKey(const Key('choirPickSearch')), findsNothing);
    });

    testWidgets('tapping a card picks that choir', (tester) async {
      ChoirModel? picked;
      await show(tester, [
        choir('1', 'A Choir'),
        choir('2', 'B Choir'),
      ], onPicked: (c) => picked = c);
      await tester.tap(find.text('B Choir'));
      expect(picked?.id, '2');
    });

    testWidgets('many choirs get a search box that narrows the list', (
      tester,
    ) async {
      await show(tester, [
        for (var i = 0; i < 9; i++)
          choir('$i', 'Choir $i', parish: i == 4 ? 'Mount Carmel' : null),
      ]);
      expect(find.byKey(const Key('choirPickSearch')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('choirPickSearch')),
        'carmel',
      );
      await tester.pump();
      expect(find.text('Choir 4'), findsOneWidget);
      expect(find.text('Choir 3'), findsNothing);
      await tester.enterText(
        find.byKey(const Key('choirPickSearch')),
        'nothing like this',
      );
      await tester.pump();
      expect(find.text('No choir matches your search'), findsOneWidget);
    });

    testWidgets('it fits a phone', (tester) async {
      await show(tester, [
        choir(
          '1',
          'A very long choir name that needs more than one line to fit',
          parish: 'A long parish name',
          diocese: 'A long diocese name',
          members: 120,
        ),
      ], width: 360);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with no choirs it says so', (tester) async {
      await show(tester, []);
      expect(find.text('You do not belong to a choir yet'), findsOneWidget);
    });

    testWidgets('dark mode: the cards are readable', (tester) async {
      AppBrightness.dark = true;
      addTearDown(() => AppBrightness.dark = false);
      await show(tester, [
        choir('1', 'St Cecilia Choir', parish: 'St Joseph', members: 24),
      ]);
      final bad = hardToRead(tester);
      expect(bad, isEmpty, reason: bad.join('\n'));
    });
  });
}
