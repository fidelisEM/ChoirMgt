import 'dart:convert';

import 'package:choir_management_system/controllers/choir_controller.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/services/choir_service.dart';
import 'package:choir_management_system/utils/choir_directory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

ChoirModel choir({bool accepts = true, bool active = true}) => ChoirModel(
  id: 'c1',
  name: 'Choir',
  description: '',
  leaderId: 'l',
  adminId: 'a',
  createdAt: DateTime(2026),
  isActive: active,
  acceptsRequests: accepts,
);

void main() {
  final requests = <http.Request>[];
  var fail = false;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient((r) async {
        requests.add(r);
        return fail
            ? http.Response(
                jsonEncode({'message': 'no', 'code': '42501'}),
                403,
                request: r,
                headers: {'content-type': 'application/json'},
              )
            : http.Response('null', 204, request: r);
      }),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  setUp(() {
    requests.clear();
    fail = false;
  });

  test('a choir keeps its old behaviour until it chooses otherwise', () {
    final c = ChoirModel.fromJson({
      'id': 'c1',
      'name': 'Choir',
      'created_at': '2026-01-01T00:00:00Z',
    });
    expect(c.isListed, isTrue);
    expect(c.acceptsRequests, isTrue);
    expect(c.autoApprove, isFalse);
  });

  test('the three choices are read from the database row', () {
    final c = ChoirModel.fromJson({
      'id': 'c1',
      'name': 'Choir',
      'created_at': '2026-01-01T00:00:00Z',
      'is_listed': false,
      'accepts_requests': false,
      'auto_approve': true,
    });
    expect(c.isListed, isFalse);
    expect(c.acceptsRequests, isFalse);
    expect(c.autoApprove, isTrue);
  });

  test(
    'a choir not taking requests is shown as closed, members still see theirs',
    () {
      ChoirRelation rel(
        ChoirModel c, {
        bool member = false,
        bool pending = false,
      }) => relationOf(
        choir: c,
        isMember: member,
        isManager: false,
        hasPending: pending,
      );
      expect(rel(choir()), ChoirRelation.available);
      expect(rel(choir(accepts: false)), ChoirRelation.closed);
      expect(rel(choir(accepts: false), member: true), ChoirRelation.member);
      expect(rel(choir(accepts: false), pending: true), ChoirRelation.pending);
      expect(
        actionsFor(ChoirRelation.closed),
        isNot(contains(ChoirAction.requestToJoin)),
      );
    },
  );

  test('the policy is saved through the database function', () async {
    final ok = await ChoirService().saveJoinPolicy(
      'c1',
      listed: false,
      acceptsRequests: true,
      autoApprove: true,
    );
    expect(ok, isTrue);
    final r = requests.single;
    expect(r.url.path, endsWith('/rpc/save_choir_join_policy'));
    expect(jsonDecode(r.body), {
      'p_choir': 'c1',
      'p_listed': false,
      'p_accepts': true,
      'p_auto': true,
    });
  });

  test('a refusal is reported as not saved', () async {
    fail = true;
    expect(
      await ChoirService().saveJoinPolicy(
        'c1',
        listed: true,
        acceptsRequests: true,
        autoApprove: false,
      ),
      isFalse,
    );
  });

  test(
    'saved settings show in the selected choir without another read',
    () async {
      final controller = ChoirController();
      await controller.selectChoir(choir());
      controller.applySettings(
        'c1',
        name: 'New name',
        description: 'About',
        location: 'Arusha',
        listed: false,
        acceptsRequests: false,
        autoApprove: false,
      );
      final c = controller.selectedChoir!;
      expect(c.name, 'New name');
      expect(c.location, 'Arusha');
      expect(c.isListed, isFalse);
      expect(c.acceptsRequests, isFalse);
    },
  );
}
