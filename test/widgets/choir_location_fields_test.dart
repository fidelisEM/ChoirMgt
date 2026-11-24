import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/widgets/choir_location_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<GlobalKey<FormState>> pumpFields(
  WidgetTester tester,
  List<ChoirLocation> log, {
  ChoirLocation initial = const ChoirLocation(),
}) async {
  SharedPreferences.setMockInitialValues({});
  final key = GlobalKey<FormState>();
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => LanguageController(),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Form(
              key: key,
              child: ChoirLocationFields(initial: initial, onChanged: log.add),
            ),
          ),
        ),
      ),
    ),
  );
  return key;
}

// A timed pump: the blinking text cursor means the screen never "settles".
Future<void> settle(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 400));

void main() {
  testWidgets('country and diocese are required before anything is picked', (
    tester,
  ) async {
    final key = await pumpFields(tester, []);
    expect(key.currentState!.validate(), isFalse);
  });

  testWidgets('typing a country and picking it from the list sets it', (
    tester,
  ) async {
    final log = <ChoirLocation>[];
    await pumpFields(tester, log);
    await tester.enterText(find.byType(TextFormField).first, 'Tanz');
    await settle(tester);
    expect(find.text('Tanzania'), findsWidgets);
    await tester.tap(find.text('Tanzania').last);
    await settle(tester);
    expect(log.last.country, 'Tanzania');
    expect(log.last.diocese, '');
  });

  testWidgets('a typed country that was never picked does not count', (
    tester,
  ) async {
    final key = await pumpFields(tester, []);
    await tester.enterText(find.byType(TextFormField).first, 'Tanzania');
    await settle(tester);
    expect(key.currentState!.validate(), isFalse);
  });

  testWidgets('an existing location is shown, a typed diocese included', (
    tester,
  ) async {
    final key = await pumpFields(
      tester,
      [],
      initial: const ChoirLocation(
        country: 'Tanzania',
        diocese: 'My own diocese',
        parish: 'St. Peter',
      ),
    );
    expect(find.text('My own diocese'), findsOneWidget);
    expect(key.currentState!.validate(), isTrue);
  });
}
