import 'package:choir_management_system/widgets/report_ui.dart';
import 'package:choir_management_system/widgets/ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a report stat beside other things in a Row lays out', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              const Expanded(child: Text('Choir name')),
              RStat(
                label: 'Health score',
                value: '82%',
                big: true,
                icon: Icons.favorite,
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Health score'), findsOneWidget);
    expect(find.text('82%'), findsOneWidget);
  });

  testWidgets('a report stat in a bounded space still shortens a long label', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 60,
            child: RStat(
              label: 'A very long label that cannot fit',
              value: '1',
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a switch tile inside a card paints without an ink error', (
    tester,
  ) async {
    var on = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) => SoftCard(
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show in directory'),
                value: on,
                onChanged: (v) => set(() => on = v),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(on, isTrue);
    expect(tester.takeException(), isNull);
  });
}
