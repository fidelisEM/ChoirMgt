/// The reasons offered for an excused absence. What is saved is the code, so
/// it can be shown in either language. For [otherAbsenceReason] the leader may
/// type their own words, and those are saved instead.
const absenceReasons = [
  'sick',
  'travel',
  'work',
  'school',
  'family',
  'bereavement',
  'childcare',
  'churchDuty',
  'transport',
  otherAbsenceReason,
];

const otherAbsenceReason = 'other';

String absenceReasonKey(String code) => 'attReason_$code';

/// The words to show for a saved reason; [t] translates a key.
String absenceReasonLabel(String? reason, String Function(String) t) {
  if (reason == null || reason.isEmpty) return '';
  return absenceReasons.contains(reason) ? t(absenceReasonKey(reason)) : reason;
}
