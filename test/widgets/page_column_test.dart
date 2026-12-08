import 'package:choir_management_system/widgets/page_column.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PageColumn(
            child: SizedBox.expand(child: ColoredBox(color: Colors.red)),
          ),
        ),
      ),
    );
  }

  testWidgets('limits the width on a wide screen and centres it', (
    tester,
  ) async {
    await pump(tester, const Size(1600, 900));
    final box = tester.getRect(find.byType(ColoredBox).last);
    expect(box.width, 720);
    expect(box.center.dx, 800);
    expect(box.height, 900);
  });

  testWidgets('tells its content the column width, not the window width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Size seen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PageColumn(
            child: Builder(
              builder: (context) {
                seen = MediaQuery.sizeOf(context);
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      ),
    );
    expect(seen.width, 720);
  });

  testWidgets('leaves a narrow screen alone', (tester) async {
    await pump(tester, const Size(400, 800));
    expect(tester.getRect(find.byType(ColoredBox).last).width, 400);
  });
}
