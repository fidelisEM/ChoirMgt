import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/absence_reason.dart';
import 'package:choir_management_system/utils/attendance_marks.dart';
import 'package:choir_management_system/utils/member_summaries.dart';
import 'package:choir_management_system/widgets/absence_reason_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  AbsenceChoice? choice;

  setUp(() {
    choice = null;
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => LanguageController(),
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  choice = await showAbsenceReasonDialog(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('no reason is a plain absence', (tester) async {
    await open(tester);
    await tap(tester, 'No reason (Absent)');
    expect(choice?.status, AttendanceStatus.absent);
    expect(choice?.reason, isNull);
  });

  testWidgets('a reason makes the absence excused', (tester) async {
    await open(tester);
    await tap(tester, 'Sick');
    expect(choice?.status, AttendanceStatus.excused);
    expect(choice?.reason, 'sick');
  });

  testWidgets('other keeps the words typed', (tester) async {
    await open(tester);
    await tap(tester, 'Other');
    await tester.enterText(find.byType(TextField), ' Visiting hospital ');
    await tap(tester, 'OK');
    expect(choice?.reason, 'Visiting hospital');
  });

  testWidgets('cancelling chooses nothing', (tester) async {
    await open(tester);
    await tap(tester, 'Cancel');
    expect(choice, isNull);
  });

  test('a reason is shown translated, or as typed', () {
    String t(String key) => 'T:$key';
    expect(absenceReasonLabel('sick', t), 'T:attReason_sick');
    expect(absenceReasonLabel('Visiting hospital', t), 'Visiting hospital');
    expect(absenceReasonLabel(null, t), '');
  });

  test('marks keep a reason only while excused', () {
    final marks = AttendanceMarks(['a']);
    marks.set('a', AttendanceStatus.excused, reason: 'work');
    expect(marks.reason('a'), 'work');
    marks.set('a', AttendanceStatus.present);
    expect(marks.reason('a'), isNull);
    marks.set('a', AttendanceStatus.excused, reason: 'work');
    marks.setAll(['a'], null);
    expect(marks.reason('a'), isNull);
  });

  test('excused is counted apart and not as attending', () {
    expect(AttendanceStatus.excused.attended, isFalse);
    final summary = AttendanceSummary.fromRows([
      {'status': 'present'},
      {'status': 'excused'},
      {'status': 'absent'},
      {'status': 'late'},
    ]);
    expect(summary.excused, 1);
    expect(summary.absent, 1);
    expect(summary.rate, 50);
  });
}
