import 'package:choir_management_system/services/join_request_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('JoinRequestService.countByChoir', () {
    test('counts waiting requests per choir', () {
      expect(
        JoinRequestService.countByChoir([
          {'choir_id': 'c1'},
          {'choir_id': 'c2'},
          {'choir_id': 'c1'},
        ]),
        {'c1': 2, 'c2': 1},
      );
    });

    test('ignores rows without a usable choir id', () {
      expect(
        JoinRequestService.countByChoir([
          {'choir_id': null},
          {'choir_id': ''},
          {'other': 'x'},
          'not a row',
          {'choir_id': 'c1'},
        ]),
        {'c1': 1},
      );
    });

    test('is empty when no one is waiting', () {
      expect(JoinRequestService.countByChoir([]), isEmpty);
    });
  });
}
