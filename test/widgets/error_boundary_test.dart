import 'package:choir_management_system/widgets/error_boundary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app() => ErrorBoundary(
  // Like the real app: the boundary is the root, MaterialApp is below it.
  child: MaterialApp(
    home: Scaffold(
      body: TextButton(
        onPressed: () => FlutterError.reportError(
          FlutterErrorDetails(exception: Exception('boom')),
        ),
        child: const Text('trigger'),
      ),
    ),
  ),
);

void main() {
  testWidgets('shows its error page even though it sits above MaterialApp', (
    tester,
  ) async {
    final originalOnError = FlutterError.onError;
    addTearDown(() => FlutterError.onError = originalOnError);

    await tester.pumpWidget(_app());
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Oops! Something went wrong'), findsOneWidget);
    expect(find.textContaining('boom'), findsWidgets);
  });

  testWidgets('Try Again returns to the app', (tester) async {
    final originalOnError = FlutterError.onError;
    addTearDown(() => FlutterError.onError = originalOnError);

    await tester.pumpWidget(_app());
    await tester.tap(find.text('trigger'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.text('trigger'), findsOneWidget);
  });

  testWidgets('a debug-only styling warning does not replace the app', (
    tester,
  ) async {
    final originalOnError = FlutterError.onError;
    addTearDown(() => FlutterError.onError = originalOnError);

    await tester.pumpWidget(_app());
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: FlutterError(
          'ListTile background color or ink splashes may be invisible.',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('trigger'), findsOneWidget);
    expect(find.text('Oops! Something went wrong'), findsNothing);
  });
}
