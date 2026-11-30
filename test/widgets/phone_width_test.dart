import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/models/contribution_model.dart';
import 'package:choir_management_system/screens/member/my_contributions_screen.dart';
import 'package:choir_management_system/widgets/contribution_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// The new money screens are for phones first. These put their building
/// blocks in a 320 pixel wide screen with the largest text size and fail on
/// any overflow.
Future<void> onPhone(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => LanguageController(),
      child: MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.6),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('three figures wrap instead of overflowing', (tester) async {
    await onPhone(
      tester,
      SkyCard(
        child: SkyStatRow(
          stats: const [
            SkyStat(
              label: 'Counted towards contributions',
              value: 'TZS 12,500,000',
            ),
            SkyStat(label: 'Not counted', value: 'TZS 1,250,000'),
            SkyStat(label: 'Payments', value: '120'),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('one figure per line when the screen is very narrow', (
    tester,
  ) async {
    await onPhone(
      tester,
      SkyStatRow(
        minWidth: 200,
        stats: const [
          SkyStat(label: 'A', value: 'TZS 1'),
          SkyStat(label: 'B', value: 'TZS 2'),
        ],
      ),
    );
    final a = tester.getTopLeft(find.text('TZS 1')).dy;
    final b = tester.getTopLeft(find.text('TZS 2')).dy;
    expect(b, greaterThan(a));
    expect(tester.takeException(), isNull);
  });

  testWidgets('many currency chips and buttons wrap', (tester) async {
    await onPhone(
      tester,
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in ['TZS', 'USD', 'KES', 'UGX', 'EUR'])
            SkyChip(label: c, selected: c == 'TZS', onTap: () {}),
          SkyButton(
            icon: Icons.add_card,
            label: 'Record payment',
            onPressed: () {},
          ),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a member balance with a long title and big amounts fits', (
    tester,
  ) async {
    await onPhone(
      tester,
      BalanceTile(
        balance: ContributionBalance(
          assignmentId: 'a',
          contributionId: 'c',
          choirId: 'x',
          memberId: 'm',
          kind: ContributionKind.special,
          title:
              'Special contribution for the new church building and the parish hall',
          dueDate: DateTime(2026, 12, 5),
          currency: 'TZS',
          active: true,
          due: 12500000,
          paid: 2500000,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
