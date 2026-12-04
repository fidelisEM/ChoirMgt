import 'package:choir_management_system/utils/member_directory.dart';
import 'package:flutter_test/flutter_test.dart';

MemberRow row(
  String name, {
  String status = 'active',
  String role = 'choir',
  Map<String, dynamic> meta = const {},
  String? phone,
}) => MemberRow.fromJson('c1', {
  'id': 'm-$name',
  'user_id': 'u-$name',
  'member_id': 'KTB001',
  'joined': '2026-03-05T00:00:00Z',
  'status': status,
  'role': role,
  'metadata': meta,
  'full_name': name,
  'phone': phone,
  'email': phone == null ? null : '$name@x.org',
});

String t(String k) => k;

void main() {
  test('a query changes one thing and keeps the rest', () {
    const q = MemberQuery(text: 'ann', status: 'active', page: 3);
    final voice = q.copyWith(voice: 'alto');
    expect(voice.status, 'active');
    expect(voice.text, 'ann');
    expect(q.copyWith(status: null).status, isNull);
    expect(q.copyWith(page: 0).page, 0);
    expect(q.filtered, isTrue);
    expect(const MemberQuery().filtered, isFalse);
    expect(const MemberQuery(text: '  ').filtered, isFalse);
  });

  test('sort words match what the database function accepts', () {
    expect(MemberSort.values.map((s) => s.value), [
      'name',
      'member_id',
      'joined',
      'status',
    ]);
  });

  test('a row reads its voice part and every role', () {
    final m = row(
      'Ann',
      role: 'admin',
      meta: {
        'voice_part': 'alto',
        'extra_roles': ['leader', 'bogus'],
        'position': 'Secretary',
      },
    );
    expect(m.voicePart, 'alto');
    expect(m.roleNames, ['admin', 'leader']);
    expect(m.position, 'Secretary');
    expect(row('Bob').voicePart, isNull);
  });

  test('the detail map has the shape the profile and edit screens read', () {
    final map = row('Ann', phone: '0700').toDetailMap();
    expect(map['id'], 'm-Ann');
    expect(map['choir_id'], 'c1');
    expect(map['registration_number'], 'KTB001');
    expect((map['users'] as Map)['phone_number'], '0700');
    expect(map['status'], 'active');
  });

  test('page count rounds up and is at least one', () {
    const p = MemberPage(rows: [], total: 41, canSeeContact: false);
    expect(p.pages(20), 3);
    expect(
      const MemberPage(rows: [], total: 0, canSeeContact: false).pages(20),
      1,
    );
  });

  test('unreadable counts stay null and are never zero', () {
    final s = MemberSummary.fromJson({'total': 5, 'active': null});
    expect(s.total, 5);
    expect(s.active, isNull);
    expect(s.pending, isNull);
  });

  test('an export without contact rights holds no phone or email', () {
    final rows = [row('Ann', phone: '0700')];
    final sections = memberExportSections(
      rows: rows,
      choirName: 'Choir',
      query: const MemberQuery(status: 'active', voice: 'alto'),
      contact: false,
      t: t,
      date: (d) => 'D',
      exportedBy: 'Me',
      exportedAt: DateTime(2026, 12, 3),
    );
    final text = sections
        .expand((s) => [...s.headers, ...s.rows.expand((r) => r)])
        .join('|');
    expect(text.contains('0700'), isFalse);
    expect(text.contains('@x.org'), isFalse);
    expect(sections.last.headers.contains('phone'), isFalse);
    // The filters used are written into the report.
    expect(text, contains('mdStatus_active'));
    expect(text, contains('mdVoice_alto'));
  });

  test('an export with contact rights includes it', () {
    final sections = memberExportSections(
      rows: [row('Ann', phone: '0700')],
      choirName: 'Choir',
      query: const MemberQuery(),
      contact: true,
      t: t,
      date: (d) => 'D',
      exportedBy: 'Me',
      exportedAt: DateTime(2026, 12, 3),
    );
    expect(sections.last.headers, containsAll(['phone', 'email']));
    expect(sections.last.rows.single, contains('0700'));
  });
}
