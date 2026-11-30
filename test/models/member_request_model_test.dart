import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/voice_part.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MemberRequestModel', () {
    test('reads a row with the member joined in', () {
      final request = MemberRequestModel.fromJson({
        'id': 'r1',
        'choir_id': 'c1',
        'user_id': 'u1',
        'type': 'payment_correction',
        'subject': 'Monthly TZS 60,000',
        'message': 'I paid twice',
        'status': 'in_review',
        'created_at': '2026-11-18T10:00:00Z',
        'ref_id': 'p1',
        'users': {'full_name': 'Neema', 'email': 'n@x.com'},
      });
      expect(request.type, MemberRequestType.paymentCorrection);
      expect(request.status, MemberRequestStatus.inReview);
      expect(request.isOpen, isTrue);
      expect(request.userName, 'Neema');
      expect(request.refId, 'p1');
    });

    test('falls back safely on unknown values', () {
      final request = MemberRequestModel.fromJson({
        'id': 'r2',
        'type': 'nonsense',
        'status': 'nonsense',
      });
      expect(request.type, MemberRequestType.feedback);
      expect(request.status, MemberRequestStatus.pending);
    });

    test('resolved and rejected requests are closed', () {
      for (final status in ['resolved', 'rejected']) {
        expect(
          MemberRequestModel.fromJson({'status': status}).isOpen,
          isFalse,
          reason: status,
        );
      }
    });

    test('statuses and types use the database spelling', () {
      expect(MemberRequestStatus.inReview.value, 'in_review');
      expect(MemberRequestStatus.pending.value, 'pending');
      expect(
        MemberRequestType.attendanceCorrection.value,
        'attendance_correction',
      );
    });
  });

  group('voicePartFromMetadata', () {
    test('returns a known voice part', () {
      expect(voicePartFromMetadata({'voice_part': 'tenor'}), 'tenor');
    });

    test('ignores unknown or missing values', () {
      expect(voicePartFromMetadata({'voice_part': 'kazoo'}), isNull);
      expect(voicePartFromMetadata({'position': 'Secretary'}), isNull);
      expect(voicePartFromMetadata(null), isNull);
    });
  });
}
