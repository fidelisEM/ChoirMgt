import 'dart:convert';

import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/screens/payments/create_contribution_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const total = 400;

  Future<http.Response> server(http.Request request) async {
    http.Response reply(Object body) => http.Response(
      jsonEncode(body),
      200,
      request: request,
      headers: {'content-type': 'application/json'},
    );
    if (!request.url.path.endsWith('/rpc/scope_members')) return reply([]);
    final query = request.url.queryParameters;
    final offset = int.parse(query['offset'] ?? '0');
    final limit = int.parse(query['limit'] ?? '1000');
    final rows = [
      for (var i = 0; i < total; i++)
        {
          'member_id': 'm$i',
          'choir_id': 'c1',
          'choir_name': 'Choir',
          'full_name': 'Person ${i.toString().padLeft(3, '0')}',
          'registration_number': 'R$i',
          'role': 'choir',
          'voice_part': null,
          'user_id': 'u$i',
        },
    ];
    return reply(rows.skip(offset).take(limit).toList());
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient(server),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  testWidgets('draws a page of people, searches, and selects every match', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => LanguageController(),
        child: GetMaterialApp(
          home: CreateContributionScreen(
            choir: ChoirModel(
              id: 'c1',
              name: 'Choir',
              description: '',
              leaderId: '',
              adminId: '',
              createdAt: DateTime(2026),
            ),
            levels: const ['choir'],
          ),
        ),
      ),
    );
    // The fake server answers on real time, outside the test clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();

    final searchBox = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Search',
    );
    Finder people() => find.textContaining('Person ');
    expect(people(), findsNWidgets(50));
    expect(find.text('Show more (350)'), findsOneWidget);
    expect(find.text('400 members included'), findsOneWidget);

    // Searching waits for a pause, then finds beyond the first page.
    await tester.enterText(searchBox, 'person 39');
    await tester.pump(const Duration(milliseconds: 100));
    expect(people(), findsNWidgets(50)); // not searched yet
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(people(), findsNWidgets(10)); // 390 to 399
    expect(find.textContaining('Show more'), findsNothing);

    // Clear all and Select all act on every match, not only those drawn.
    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    expect(find.text('390 members included'), findsOneWidget);
    await tester.tap(find.text('Select All'));
    await tester.pumpAndSettle();
    expect(find.text('400 members included'), findsOneWidget);

    // Back to everyone: Show more adds another page.
    await tester.enterText(searchBox, '');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Show more (350)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show more (350)'));
    await tester.pumpAndSettle();
    expect(people(), findsNWidgets(100));
    expect(tester.takeException(), isNull);
  });
}
