import 'package:choir_management_system/widgets/custom_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('list items in the sheet build without styling assertions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomBottomSheet(
            title: 'Account',
            child: Column(
              children: [
                ListTile(title: const Text('Profile'), onTap: () {}),
                ListTile(title: const Text('Settings'), onTap: () {}),
              ],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Profile'), findsOneWidget);
  });
}
