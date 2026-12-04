import 'package:choir_management_system/widgets/ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('HeroHeader shows its title, subtitle and figures', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: HeroHeader(
            icon: Icons.event,
            title: 'Events',
            subtitle: 'Today',
            stats: [HeroStat('3', 'Upcoming'), HeroStat('1', 'This week')],
          ),
        ),
      ),
    );
    expect(find.text('Events'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
  });

  testWidgets('EmptyState shows its message', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EmptyState(icon: Icons.inbox, text: 'Nothing here'),
        ),
      ),
    );
    expect(find.text('Nothing here'), findsOneWidget);
  });

  testWidgets('SoftCard passes taps on', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SoftCard(onTap: () => taps++, child: const Text('Card')),
        ),
      ),
    );
    await tester.tap(find.text('Card'));
    expect(taps, 1);
  });
}
