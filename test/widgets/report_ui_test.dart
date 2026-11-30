import 'package:choir_management_system/widgets/report_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'phone_width_test.dart' show onPhone;

/// The Reports module's building blocks, at a phone width with the largest
/// text size, and at a typical desktop width: nothing here should overflow
/// or throw either way.
Future<void> onDesktop(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    ),
  );
}

List<RChartItem> sampleItems() => const [
  RChartItem(label: 'Cash', value: 420000, valueLabel: 'TZS 420,000'),
  RChartItem(label: 'Mobile money', value: 980000, valueLabel: 'TZS 980,000'),
  RChartItem(label: 'Bank transfer', value: 150000, valueLabel: 'TZS 150,000'),
];

void main() {
  testWidgets('stat tiles wrap instead of overflowing on a phone', (
    tester,
  ) async {
    await onPhone(
      tester,
      const RCard(
        child: RStatRow(
          stats: [
            RStat(label: 'Total received', value: 'TZS 12,500,000', big: true),
            RStat(label: 'Still owed', value: 'TZS 1,250,000'),
            RStat(label: 'Collection rate', value: '87%'),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a bar chart with several long labels fits on a phone', (
    tester,
  ) async {
    await onPhone(tester, RCard(child: RBarChart(items: sampleItems())));
    expect(tester.takeException(), isNull);
    expect(find.text('Mobile money'), findsOneWidget);
  });

  testWidgets('the bar chart renders the same without overflowing on desktop', (
    tester,
  ) async {
    await onDesktop(tester, RCard(child: RBarChart(items: sampleItems())));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty bar chart shows nothing rather than an empty frame', (
    tester,
  ) async {
    await onPhone(tester, const RCard(child: RBarChart(items: [])));
    expect(tester.takeException(), isNull);
    expect(find.byType(RBarRow), findsNothing);
  });

  testWidgets('bars are drawn largest first regardless of input order', (
    tester,
  ) async {
    await onDesktop(
      tester,
      RCard(
        child: RBarChart(
          items: const [
            RChartItem(label: 'Small', value: 10, valueLabel: '10'),
            RChartItem(label: 'Big', value: 100, valueLabel: '100'),
          ],
        ),
      ),
    );
    final labels = tester
        .widgetList<RBarRow>(find.byType(RBarRow))
        .map((w) => w.label)
        .toList();
    expect(labels, ['Big', 'Small']);
  });

  testWidgets('many filter chips wrap instead of overflowing', (tester) async {
    await onPhone(
      tester,
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in [
            'TZS',
            'USD',
            'KES',
            'This month',
            'This year',
            'Custom',
          ])
            RChip(label: c, selected: c == 'TZS', onTap: () {}),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the loading, empty and error states render without throwing', (
    tester,
  ) async {
    await onPhone(tester, const RLoadingState());
    expect(tester.takeException(), isNull);
    await onPhone(tester, const REmptyState(message: 'Nothing to show yet.'));
    expect(tester.takeException(), isNull);
    await onPhone(
      tester,
      RErrorState(message: 'Could not load the report.', onRetry: () {}),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets(
    'a fixed-order category colour never changes when the list is filtered',
    (tester) async {
      const known = ['cash', 'bankTransfer', 'mobilePayment', 'other'];
      final full = categoryColor('mobilePayment', known);
      final filtered = categoryColor('mobilePayment', const [
        'cash',
        'bankTransfer',
        'mobilePayment',
        'other',
      ]);
      expect(full, filtered);
      expect(categoryColor('cash', known), RColors.series[0]);
      expect(categoryColor('mobilePayment', known), RColors.series[2]);
    },
  );

  group('RDataTable', () {
    const headers = ['Name', 'Amount'];
    final rows = [
      ['Baraka', '5,000'],
      ['Asha', '12,000'],
      ['Chiku', '800'],
    ];

    testWidgets('fits on a phone and shows every row by default', (
      tester,
    ) async {
      await onPhone(tester, RDataTable(headers: headers, rows: rows));
      expect(tester.takeException(), isNull);
      expect(find.text('Baraka'), findsOneWidget);
      expect(find.text('Asha'), findsOneWidget);
    });

    testWidgets('typing in the search box filters the rows shown', (
      tester,
    ) async {
      await onDesktop(tester, RDataTable(headers: headers, rows: rows));
      expect(find.text('Asha'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'bar');
      await tester.pumpAndSettle();
      expect(find.text('Baraka'), findsOneWidget);
      expect(find.text('Asha'), findsNothing);
    });

    testWidgets(
      'tapping a numeric column header sorts the rows by number, not by text',
      (tester) async {
        await onDesktop(
          tester,
          RDataTable(headers: headers, rows: rows, numericColumns: const {1}),
        );
        await tester.tap(find.text('Amount'));
        await tester.pumpAndSettle();
        // The data table lays its cells out row by row, so the body text in
        // order is Name, Amount, Name, Amount, ...; ascending by amount puts
        // Chiku's 800 in the very first body row.
        final bodyText = tester
            .widgetList<Text>(
              find.descendant(
                of: find.byType(DataTable),
                matching: find.byType(Text),
              ),
            )
            .map((w) => w.data)
            .skip(headers.length)
            .toList();
        expect(bodyText.take(2), ['Chiku', '800']);
      },
    );

    testWidgets('a page of two rows leaves the third for the next page', (
      tester,
    ) async {
      await onDesktop(
        tester,
        RDataTable(headers: headers, rows: rows, pageSize: 2),
      );
      expect(find.text('Baraka'), findsOneWidget);
      expect(find.text('Chiku'), findsNothing);
      expect(find.text('1–2 of 3'), findsOneWidget);
    });

    testWidgets('no rows at all shows the empty message, not a blank table', (
      tester,
    ) async {
      await onPhone(
        tester,
        const RDataTable(
          headers: headers,
          rows: [],
          emptyMessage: 'No payments yet.',
        ),
      );
      expect(find.text('No payments yet.'), findsOneWidget);
      expect(find.byType(DataTable), findsNothing);
    });

    testWidgets('a search with no matches says so instead of looking broken', (
      tester,
    ) async {
      await onDesktop(tester, RDataTable(headers: headers, rows: rows));
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pumpAndSettle();
      expect(find.textContaining('Nothing matches'), findsOneWidget);
    });

    testWidgets('tapping a row calls back with that row', (tester) async {
      List<String>? tapped;
      await onDesktop(
        tester,
        RDataTable(headers: headers, rows: rows, onRowTap: (r) => tapped = r),
      );
      await tester.tap(find.text('Asha'));
      await tester.pumpAndSettle();
      expect(tapped, ['Asha', '12,000']);
    });
  });
}
