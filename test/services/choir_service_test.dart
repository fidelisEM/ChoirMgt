import 'package:choir_management_system/services/choir_service.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _choir(String id, String name) => {
  'id': id,
  'name': name,
  'description': '',
  'admin_id': 'a1',
  'created_at': '2026-01-01T00:00:00Z',
  'updated_at': '2026-01-01T00:00:00Z',
};

void main() {
  group('ChoirService.choirsFromMemberRows', () {
    test('reads the choir joined onto each membership row', () {
      final choirs = ChoirService.choirsFromMemberRows([
        {'choirs': _choir('c1', 'Holy Family')},
        {'choirs': _choir('c2', 'St Mary')},
      ]);
      expect(choirs.map((c) => c.id), ['c1', 'c2']);
      expect(choirs.first.name, 'Holy Family');
    });

    test('skips rows whose choir is missing or hidden', () {
      final choirs = ChoirService.choirsFromMemberRows([
        {'choirs': null},
        {'other': 1},
        {'choirs': _choir('c1', 'Holy Family')},
      ]);
      expect(choirs.map((c) => c.id), ['c1']);
    });

    test('returns nothing for no memberships', () {
      expect(ChoirService.choirsFromMemberRows([]), isEmpty);
    });
  });
}
