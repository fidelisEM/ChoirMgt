import 'dart:convert';

import 'package:choir_management_system/controllers/attendance_controller.dart';
import 'package:choir_management_system/controllers/auth_controller.dart';
import 'package:choir_management_system/controllers/choir_controller.dart';
import 'package:choir_management_system/controllers/communication_controller.dart';
import 'package:choir_management_system/controllers/fee_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/controllers/member_controller.dart';
import 'package:choir_management_system/controllers/music_controller.dart';
import 'package:choir_management_system/controllers/my_choir_permissions.dart';
import 'package:choir_management_system/controllers/notification_controller.dart';
import 'package:choir_management_system/controllers/payment_controller.dart';
import 'package:choir_management_system/controllers/report_controller.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/screens/attendance/create_session_screen.dart';
import 'package:choir_management_system/screens/auth/forgot_password_screen.dart';
import 'package:choir_management_system/screens/auth/login_screen.dart';
import 'package:choir_management_system/screens/auth/register_screen.dart';
import 'package:choir_management_system/screens/communication/compose_message_screen.dart';
import 'package:choir_management_system/screens/communication/messages_list_screen.dart';
import 'package:choir_management_system/screens/governance/governance_screen.dart';
import 'package:choir_management_system/screens/member/announcements_screen.dart';
import 'package:choir_management_system/screens/member/my_attendance_screen.dart';
import 'package:choir_management_system/screens/member/my_contributions_screen.dart';
import 'package:choir_management_system/screens/member/my_requests_screen.dart';
import 'package:choir_management_system/screens/music/music_hub_screen.dart';
import 'package:choir_management_system/screens/music/add_music_screen.dart';
import 'package:choir_management_system/screens/notifications/notifications_screen.dart';
import 'package:choir_management_system/screens/payments/basic_payments_screen.dart';
import 'package:choir_management_system/screens/payments/schedules_screen.dart';
import 'package:choir_management_system/screens/reports/reports_screen.dart';
import 'package:choir_management_system/screens/settings/choir_settings_screen.dart';
import 'package:choir_management_system/screens/settings/member_roles_screen.dart';
import 'package:choir_management_system/theme/app_brightness.dart';
import 'package:choir_management_system/theme/app_dark_theme.dart';
import 'package:choir_management_system/utils/choir_permissions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/contrast_audit.dart';

/// Opens a long list of real screens in dark mode with an empty database and
/// checks that no text on them is hard to read. A screen that cannot be opened
/// this way is reported by name rather than skipped silently.

final _choir = ChoirModel(
  id: 'c1',
  name: 'St Cecilia Choir',
  description: 'Sunday choir',
  leaderId: 'me',
  adminId: 'me',
  createdAt: DateTime(2026),
);

class _Auth extends AuthController {
  @override
  UserModel? get currentUser => UserModel(
    id: 'me',
    email: 'me@test.invalid',
    fullName: 'Joy Mushi',
    phoneNumber: '',
    role: UserRole.admin,
    createdAt: DateTime(2026),
  );
}

class _Choirs extends ChoirController {
  @override
  List<ChoirModel> get choirs => [_choir];
  @override
  ChoirModel? get selectedChoir => _choir;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> loadChoirs({String? userId, bool adminView = false}) async {}
}

class _Perms extends MyChoirPermissions {
  @override
  bool can(ChoirPermission permission, String? choirId) => true;
}

void main() {
  setUpAll(() async {
    // No downloading fonts in a test: the default font stands in.
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient(
        (r) async => http.Response(
          jsonEncode(r.method == 'GET' ? [] : {}),
          200,
          request: r,
          headers: {'content-type': 'application/json'},
        ),
      ),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  final screens = <String, Widget Function()>{
    'login': () => const LoginScreen(),
    'register': () => const RegisterScreen(),
    'forgot password': () => const ForgotPasswordScreen(),
    'music hub': () => const MusicHubScreen(),
    'add music': () => const AddMusicScreen(),
    'messages': () => const MessagesListScreen(),
    'compose message': () => const ComposeMessageScreen(),
    'notifications': () => const NotificationsScreen(),
    'reports': () => const ReportsScreen(),
    'payments': () => const BasicPaymentsScreen(),
    'payment schedules': () => SchedulesScreen(choir: _choir),
    'my contributions': () => const MyContributionsScreen(),
    'my attendance': () => const MyAttendanceScreen(),
    'my requests': () => const MyRequestsScreen(),
    'announcements': () => const AnnouncementsScreen(),
    'governance': () => const GovernanceScreen(),
    'create session': () => const CreateSessionScreen(choirId: 'c1'),
    'choir settings': () => ChoirSettingsScreen(choir: _choir),
    'member roles': () => MemberRolesScreen(choir: _choir),
  };

  Future<Map<String, double>> measure(
    WidgetTester tester,
    Widget Function() screen, {
    required bool dark,
  }) async {
    AppBrightness.dark = dark;
    tester.view.physicalSize = const Size(1100, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        key: UniqueKey(),
        providers: [
          ChangeNotifierProvider<AuthController>(create: (_) => _Auth()),
          ChangeNotifierProvider<ChoirController>(create: (_) => _Choirs()),
          ChangeNotifierProvider<MyChoirPermissions>(create: (_) => _Perms()),
          ChangeNotifierProvider(create: (_) => LanguageController()),
          ChangeNotifierProvider(create: (_) => NotificationController()),
          ChangeNotifierProvider(create: (_) => MemberController()),
          ChangeNotifierProvider(create: (_) => AttendanceController()),
          ChangeNotifierProvider(create: (_) => FeeController()),
          ChangeNotifierProvider(create: (_) => PaymentController()),
          ChangeNotifierProvider(create: (_) => ReportController()),
          ChangeNotifierProvider(create: (_) => CommunicationController()),
          ChangeNotifierProvider(create: (_) => MusicController()),
        ],
        child: GetMaterialApp(
          theme: dark ? buildDarkTheme() : null,
          home: Scaffold(body: screen()),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 120));
    }
    final thrown = tester.takeException();
    expect(thrown, isNull, reason: 'could not open the screen: $thrown');
    return contrastByText(tester);
  }

  for (final entry in screens.entries) {
    // These two draw their text with a font that is downloaded when the app
    // runs, which a test cannot do; their colours come from the same palette
    // checked in dark_mode_test.dart.
    final needsFont = const {'music hub', 'add music'}.contains(entry.key);
    testWidgets('dark mode: ${entry.key} is no harder to read than light', (
      tester,
    ) async {
      addTearDown(() => AppBrightness.dark = false);
      final light = await measure(tester, entry.value, dark: false);
      final dark = await measure(tester, entry.value, dark: true);
      final worse = madeWorseByDark(light, dark);
      expect(worse, isEmpty, reason: worse.join('\n'));
    }, skip: needsFont);
  }
}
