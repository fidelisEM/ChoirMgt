import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/widgets/navigation/app_top_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('pressing Enter in the header search hands over what was typed', (
    tester,
  ) async {
    String? submitted;
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => LanguageController(),
        child: MaterialApp(
          home: Scaffold(
            body: AppTopHeader(
              user: UserModel(
                id: 'u',
                email: 'a@b.c',
                fullName: 'Joy',
                phoneNumber: '',
                role: UserRole.choirMember,
                createdAt: DateTime(2026),
              ),
              onSearchSubmitted: (q) => submitted = q,
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'ave maria');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(submitted, 'ave maria');
  });
}
