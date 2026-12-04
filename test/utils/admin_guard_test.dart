import 'package:choir_management_system/utils/admin_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Admin by role or by an extra role', () {
    expect(isAdminMember('admin', null), isTrue);
    expect(
      isAdminMember('leader', {
        'extra_roles': ['admin'],
      }),
      isTrue,
    );
    expect(
      isAdminMember('leader', {
        'extra_roles': ['board'],
      }),
      isFalse,
    );
    expect(isAdminMember('choir', null), isFalse);
  });

  test('moving the role away from Admin loses the seat', () {
    expect(
      losesAdminSeat(
        roleBefore: 'admin',
        metadataBefore: null,
        statusBefore: 'active',
        roleAfter: 'leader',
        metadataAfter: null,
        statusAfter: 'active',
      ),
      isTrue,
    );
  });

  test('keeping Admin as an extra role keeps the seat', () {
    expect(
      losesAdminSeat(
        roleBefore: 'admin',
        metadataBefore: null,
        statusBefore: 'active',
        roleAfter: 'leader',
        metadataAfter: {
          'extra_roles': ['admin'],
        },
        statusAfter: 'active',
      ),
      isFalse,
    );
  });

  test('suspending an Admin loses the seat', () {
    expect(
      losesAdminSeat(
        roleBefore: 'admin',
        metadataBefore: null,
        statusBefore: 'active',
        roleAfter: 'admin',
        metadataAfter: null,
        statusAfter: 'suspended',
      ),
      isTrue,
    );
  });

  test('changing something else for a non-admin is not a loss', () {
    expect(
      losesAdminSeat(
        roleBefore: 'choir',
        metadataBefore: null,
        statusBefore: 'active',
        roleAfter: 'leader',
        metadataAfter: null,
        statusAfter: 'inactive',
      ),
      isFalse,
    );
  });
}
