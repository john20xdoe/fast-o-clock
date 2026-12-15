import 'package:fast_oclock/screens/settings_screen.dart';
import 'package:fast_oclock/services/backup_service.dart';
import 'package:fast_oclock/services/database_service.dart';
import 'package:fast_oclock/services/notification_service.dart';
import 'package:fast_oclock/services/preferences_service.dart';
import 'package:fast_oclock/state/fasting_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _StubNotificationService extends NotificationService {
  bool alertsEnabled;
  bool exactAlarmsAllowed;
  int requestPermissionsCalled = 0;
  int requestExactAlarmsCalled = 0;

  _StubNotificationService({
    required this.alertsEnabled,
    required this.exactAlarmsAllowed,
  }) : super(initializedForTesting: true);

  @override
  Future<bool> areNotificationsEnabled() async => alertsEnabled;

  @override
  Future<bool> canScheduleExactNotifications() async => exactAlarmsAllowed;

  @override
  Future<bool> requestPermissions() async {
    requestPermissionsCalled++;
    alertsEnabled = true;
    return true;
  }

  @override
  Future<bool> requestExactAlarmsPermission() async {
    requestExactAlarmsCalled++;
    exactAlarmsAllowed = true;
    return true;
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async =>
      const [];
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late DatabaseService dbService;
  late PreferencesService prefsService;
  late BackupService backupService;

  setUp(() {
    SharedPreferences.setMockInitialValues({'pref_is_onboarded': true});
    dbService = DatabaseService(overridePath: inMemoryDatabasePath);
    prefsService = PreferencesService();
    backupService = BackupService(
      databaseService: dbService,
      preferencesService: prefsService,
    );
  });

  tearDown(() async {
    await dbService.close();
  });

  testWidgets(
      'Notification Diagnostics stays hidden until long-pressing Settings title',
      (WidgetTester tester) async {
    final controller = FastingController(
      databaseService: dbService,
      preferencesService: prefsService,
      notificationService: NotificationService(),
      backupService: backupService,
    );
    await tester.runAsync(() async {
      await controller.init();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<FastingController>.value(
        value: controller,
        child: const MaterialApp(
          home: Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notification Diagnostics'), findsNothing);
    expect(find.text('Send Test (+10s)'), findsNothing);

    await tester.longPress(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Notification Diagnostics'), findsOneWidget);
    expect(find.text('Send Test (+10s)'), findsOneWidget);

    await tester.longPress(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Notification Diagnostics'), findsNothing);
    expect(find.text('Send Test (+10s)'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
      'tapping Eating Window Ending ON jumps directly to exact-alarm permission when missing, with no extra banner',
      (WidgetTester tester) async {
    final stub = _StubNotificationService(
      alertsEnabled: false,
      exactAlarmsAllowed: false,
    );
    final controller = FastingController(
      databaseService: dbService,
      preferencesService: prefsService,
      notificationService: stub,
      backupService: backupService,
    );
    await tester.runAsync(() async {
      await controller.init();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<FastingController>.value(
        value: controller,
        child: const MaterialApp(
          home: Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Allow Notifications'), findsNothing);
    expect(find.text('Allow Exact Alarms'), findsNothing);

    await tester.tap(find.text('Eating Window Ending'));
    await tester.pumpAndSettle();

    expect(stub.requestPermissionsCalled, 1);
    expect(stub.requestExactAlarmsCalled, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
      'tapping Eating Window Ending ON skips exact-alarm prompt when already allowed',
      (WidgetTester tester) async {
    final stub = _StubNotificationService(
      alertsEnabled: true,
      exactAlarmsAllowed: true,
    );
    final controller = FastingController(
      databaseService: dbService,
      preferencesService: prefsService,
      notificationService: stub,
      backupService: backupService,
    );
    await tester.runAsync(() async {
      await controller.init();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<FastingController>.value(
        value: controller,
        child: const MaterialApp(
          home: Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Eating Window Ending'));
    await tester.pumpAndSettle();

    expect(stub.requestPermissionsCalled, 1);
    expect(stub.requestExactAlarmsCalled, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
      'tapping Fasting Goal Reached OFF then ON requests exact alarms only on ON',
      (WidgetTester tester) async {
    final stub = _StubNotificationService(
      alertsEnabled: true,
      exactAlarmsAllowed: false,
    );
    final controller = FastingController(
      databaseService: dbService,
      preferencesService: prefsService,
      notificationService: stub,
      backupService: backupService,
    );
    await tester.runAsync(() async {
      await controller.init();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<FastingController>.value(
        value: controller,
        child: const MaterialApp(
          home: Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Default is ON -> tap OFF
    await tester.tap(find.text('Fasting Goal Reached'));
    await tester.pumpAndSettle();
    expect(stub.requestPermissionsCalled, 0);
    expect(stub.requestExactAlarmsCalled, 0);

    // Tap ON -> requests both notification and exact-alarm permissions
    await tester.tap(find.text('Fasting Goal Reached'));
    await tester.pumpAndSettle();
    expect(stub.requestPermissionsCalled, 1);
    expect(stub.requestExactAlarmsCalled, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
