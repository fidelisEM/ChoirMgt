import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/widgets/change_password_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late List<String> calls;

  setUp(() {
    calls = [];
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> open(WidgetTester tester, {String? failure}) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => LanguageController(),
        child: MaterialApp(
          home: Scaffold(
            body: ChangePasswordDialog(
              change: (current, next) async {
                calls.add('$current>$next');
                return failure;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, List<String> values) async {
    for (var i = 0; i < values.length; i++) {
      await tester.enterText(find.byType(TextFormField).at(i), values[i]);
    }
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();
  }

  testWidgets('changes nothing until the fields are right', (tester) async {
    await open(tester);
    await submit(tester, ['', 'newpass12', 'newpass12']);
    await submit(tester, ['oldpass12', 'short', 'short']);
    await submit(tester, ['oldpass12', 'newpass12', 'different12']);
    expect(calls, isEmpty);
  });

  testWidgets('shows why a change was refused and stays open', (tester) async {
    await open(tester, failure: 'Wrong current password');
    await submit(tester, ['oldpass12', 'newpass12', 'newpass12']);
    expect(calls, ['oldpass12>newpass12']);
    expect(find.text('Wrong current password'), findsOneWidget);
    expect(find.byType(ChangePasswordDialog), findsOneWidget);
  });
}
