import 'dart:ui' show PointerDeviceKind;

import 'package:choir_management_system/widgets/contribution_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a SkyCard with an accent lays out inside a scrolling list', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              SkyCard(
                accent: Colors.green,
                onTap: () {},
                child: const Text('with a stripe'),
              ),
              const SkyCard(child: Text('plain')),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('with a stripe'), findsOneWidget);
    // Hovering and tapping must not throw either.
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    await gesture.moveTo(tester.getCenter(find.text('with a stripe')));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
