import 'dart:convert';

import 'package:fast_oclock/services/backup_service.dart';
import 'package:fast_oclock/services/database_service.dart';
import 'package:fast_oclock/services/notification_service.dart';
import 'package:fast_oclock/services/preferences_service.dart';
import 'package:fast_oclock/state/fasting_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeNotificationService extends NotificationService {
  final List<({int targetEndTimeUtcMs, String protocolLabel})>
      scheduledGoals = [];
  final List<({int fastEndTimeUtcMs, int targetDurationMin})>
      scheduledEatingWindows = [];
  int cancelGoalCount = 0;
  int cancelEatingCount = 0;

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<void> scheduleGoalReached({
    required int targetEndTimeUtcMs,
    required String protocolLabel,
  }) async {
    scheduledGoals.add((
      targetEndTimeUtcMs: targetEndTimeUtcMs,
      protocolLabel: protocolLabel,
    ));
  }

  @override
  Future<void> scheduleEatingWindowEnding({
    required int fastEndTimeUtcMs,
    required int targetDurationMin,
  }) async {
    scheduledEatingWindows.add((
      fastEndTimeUtcMs: fastEndTimeUtcMs,
      targetDurationMin: targetDurationMin,
    ));
  }

  @override
  Future<void> cancelGoalReached() async {
    cancelGoalCount++;
  }

  @override
  Future<void> cancelEatingWindowEnding() async {
    cancelEatingCount++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late DatabaseService dbService;
  late PreferencesService prefsService;
  late NotificationService notifService;
  late BackupService backupService;
  late FastingController controller;

  DateTime fakeNowUtc = DateTime.utc(2026, 11, 21, 12, 0);

  setUp(() async {
    fakeNowUtc = DateTime.utc(2026, 11, 21, 12, 0);
    SharedPreferences.setMockInitialValues({'pref_is_onboarded': true});
    dbService = DatabaseService(overridePath: inMemoryDatabasePath);
    prefsService = PreferencesService();
    notifService = NotificationService();
    backupService = BackupService(
      databaseService: dbService,
      preferencesService: prefsService,
    );
    controller = FastingController(
      databaseService: dbService,
      preferencesService: prefsService,
      notificationService: notifService,
      backupService: backupService,
      clockUtc: () => fakeNowUtc,
    );
    await controller.init();
  });

  tearDown(() async {
    controller.dispose();
    await dbService.close();
  });

  group('FastingController', () {
    test('starts, updates, and completes a fast with accurate streak math',
        () async {
      // Log a completed 16:8 fast ending yesterday
      final yesterdayEnd =
          fakeNowUtc.subtract(const Duration(days: 1)).millisecondsSinceEpoch;
      final yesterdayStart = yesterdayEnd - 16 * 3600 * 1000;
      await controller.addPastFast(
        protocolId: '16_8',
        targetDurationMin: 960,
        startTimeUtcMs: yesterdayStart,
        endTimeUtcMs: yesterdayEnd,
      );
      expect(controller.currentStreak, 1);

      // Start an active fast 17 hours ago and complete it today
      final activeStart =
          fakeNowUtc.subtract(const Duration(hours: 17)).millisecondsSinceEpoch;
      await controller.startFast(
        startTimeUtcMs: activeStart,
        protocolId: '16_8',
        targetDurationMin: 960,
      );
      expect(controller.activeFast, isNotNull);
      expect(controller.activeFast!.isGoalMetAt(fakeNowUtc), isTrue);

      await controller.endActiveFast(
        endTimeUtcMs: fakeNowUtc.millisecondsSinceEpoch,
        mood: 'great',
        note: 'Solid fast',
      );

      expect(controller.activeFast, isNull);
      expect(controller.totalCompletedFasts, 2);
      expect(controller.currentStreak, 2);
    });

    test('computes streak with gaps, below-goal fasts, and 7-day summary',
        () async {
      // 3 days ago: goal met (16h)
      final d3End =
          fakeNowUtc.subtract(const Duration(days: 3)).millisecondsSinceEpoch;
      await controller.addPastFast(
        protocolId: '16_8',
        targetDurationMin: 960,
        startTimeUtcMs: d3End - 16 * 3600 * 1000,
        endTimeUtcMs: d3End,
      );

      // Yesterday: completed below goal (10h of 16h)
      final d1End =
          fakeNowUtc.subtract(const Duration(days: 1)).millisecondsSinceEpoch;
      await controller.addPastFast(
        protocolId: '16_8',
        targetDurationMin: 960,
        startTimeUtcMs: d1End - 10 * 3600 * 1000,
        endTimeUtcMs: d1End,
      );

      // Below-goal fast does not count toward streak
      expect(controller.currentStreak, 0);

      // Active fast today
      await controller.startFast(
        startTimeUtcMs:
            fakeNowUtc.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
      );

      final summary = controller.lastSevenDaysSummary;
      expect(summary.length, 7);
      // Index 6 = today (active), 5 = yesterday (below goal), 4 = 2d ago (none), 3 = 3d ago (goal met)
      expect(summary[6].status, DayFastStatus.active);
      expect(summary[5].status, DayFastStatus.completedBelowGoal);
      expect(summary[4].status, DayFastStatus.none);
      expect(summary[3].status, DayFastStatus.goalMet);
    });

    test('tracks historyVersion and refreshes clockTick immediately on startFast',
        () async {
      final initialVersion = controller.historyVersion;

      // Advance clock while idle
      fakeNowUtc = fakeNowUtc.add(const Duration(minutes: 15));
      await controller.startFast();

      expect(controller.clockTick.value, fakeNowUtc);
      expect(controller.historyVersion, initialVersion + 1);

      // Settings change does not increment historyVersion
      await controller.updateThemeMode('light');
      expect(controller.historyVersion, initialVersion + 1);

      fakeNowUtc = fakeNowUtc.add(const Duration(hours: 5));
      await controller.endActiveFast();
      expect(controller.historyVersion, initialVersion + 2);
    });

    testWidgets(
        'clockTick ticks every second without notifyListeners until local midnight rollover',
        (WidgetTester tester) async {
      // Use a local time 2 seconds before midnight so we can test both same-day
      // ticks and midnight rollover deterministically.
      final localBeforeMidnight = DateTime(2026, 11, 21, 23, 59, 58);
      fakeNowUtc = localBeforeMidnight.toUtc();

      final localController = FastingController(
        databaseService: dbService,
        preferencesService: prefsService,
        notificationService: notifService,
        backupService: backupService,
        clockUtc: () => fakeNowUtc,
      );

      await tester.runAsync(() async {
        await localController.init();
        await localController.startFast(
          startTimeUtcMs: fakeNowUtc
              .subtract(const Duration(hours: 2))
              .millisecondsSinceEpoch,
        );
      });

      // Re-bind the periodic timer inside the FakeAsync zone controlled by tester.pump.
      localController.didChangeAppLifecycleState(AppLifecycleState.paused);
      localController.didChangeAppLifecycleState(AppLifecycleState.resumed);

      int notifyCount = 0;
      int tickCount = 0;
      localController.addListener(() => notifyCount++);
      localController.clockTick.addListener(() => tickCount++);

      // Tick 1: 23:59:59 (same local day -> clockTick fires, notifyListeners does NOT)
      fakeNowUtc = fakeNowUtc.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tickCount, 1);
      expect(notifyCount, 0);

      // Tick 2: 00:00:00 next local day -> clockTick fires AND notifyListeners fires once
      fakeNowUtc = fakeNowUtc.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tickCount, 2);
      expect(notifyCount, 1);

      // Tick 3: 00:00:01 same new day -> notifyListeners stays 1
      fakeNowUtc = fakeNowUtc.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tickCount, 3);
      expect(notifyCount, 1);

      // Resume on another new day notifies once and updates clockTick
      fakeNowUtc = fakeNowUtc.add(const Duration(days: 1));
      localController.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(localController.clockTick.value, fakeNowUtc);
      expect(notifyCount, 2);

      localController.dispose();
    });

    test('persists isClean, endReason, and updateBedtime including clearing',
        () async {
      final endMs =
          fakeNowUtc.subtract(const Duration(hours: 2)).millisecondsSinceEpoch;
      await controller.addPastFast(
        protocolId: '16_8',
        targetDurationMin: 960,
        startTimeUtcMs: endMs - 10 * 3600000,
        endTimeUtcMs: endMs,
        isClean: false,
        endReason: 'social',
      );

      final saved = controller.history.first;
      expect(saved.isClean, isFalse);
      expect(saved.endReason, 'social');

      await controller.updateBedtime(23 * 60 + 15);
      expect(controller.settings.bedtimeMinutesOfDay, 23 * 60 + 15);

      await controller.updateBedtime(null);
      expect(controller.settings.bedtimeMinutesOfDay, isNull);
    });

    test('schedules and cancels goal and eating-window notifications across lifecycle',
        () async {
      final fakeNotif = _FakeNotificationService();
      final notifController = FastingController(
        databaseService: dbService,
        preferencesService: prefsService,
        notificationService: fakeNotif,
        backupService: backupService,
        clockUtc: () => fakeNowUtc,
      );
      await notifController.init();
      await notifController.setNotifyEatingWindow(true);
      fakeNotif.cancelEatingCount = 0;

      // Start fast -> cancels eating window, schedules goal
      final startMs = fakeNowUtc.millisecondsSinceEpoch;
      await notifController.startFast(startTimeUtcMs: startMs);
      expect(fakeNotif.cancelEatingCount, 1);
      expect(fakeNotif.scheduledGoals.length, 1);
      expect(
        fakeNotif.scheduledGoals.last.targetEndTimeUtcMs,
        startMs + 960 * 60000,
      );

      // Update active fast -> reschedules goal
      await notifController.updateActiveFast(
        protocolId: '18_6',
        targetDurationMin: 1080,
      );
      expect(fakeNotif.scheduledGoals.length, 2);
      expect(
        fakeNotif.scheduledGoals.last.targetEndTimeUtcMs,
        startMs + 1080 * 60000,
      );

      // End fast under selected default protocol (16:8 -> 960m) after reload
      fakeNowUtc = fakeNowUtc.add(const Duration(hours: 5));
      await notifController.endActiveFast(
        endTimeUtcMs: fakeNowUtc.millisecondsSinceEpoch,
      );
      expect(fakeNotif.cancelGoalCount, 1);
      expect(fakeNotif.scheduledEatingWindows.length, 1);
      expect(
        fakeNotif.scheduledEatingWindows.last.fastEndTimeUtcMs,
        fakeNowUtc.millisecondsSinceEpoch,
      );
      expect(fakeNotif.scheduledEatingWindows.last.targetDurationMin, 960);

      // Start another fast then discard it -> eating window refreshes from last completed
      await notifController.startFast(
        startTimeUtcMs: fakeNowUtc.millisecondsSinceEpoch,
      );
      final activeId = notifController.activeFast!.id;
      await notifController.deleteFastRecord(activeId);
      expect(fakeNotif.cancelGoalCount, 2);
      expect(fakeNotif.scheduledEatingWindows.length, 2);

      // Add a newer past fast & update it -> eating window updates
      fakeNowUtc = fakeNowUtc.add(const Duration(hours: 8));
      final newerEnd = fakeNowUtc.millisecondsSinceEpoch;
      await notifController.addPastFast(
        protocolId: '14_10',
        targetDurationMin: 840,
        startTimeUtcMs: newerEnd - 6 * 3600000,
        endTimeUtcMs: newerEnd,
      );
      expect(fakeNotif.scheduledEatingWindows.length, 3);
      expect(fakeNotif.scheduledEatingWindows.last.fastEndTimeUtcMs, newerEnd);

      final latestId = notifController.history.first.id;
      await notifController.updateCompletedFast(
        id: latestId,
        protocolId: '14_10',
        targetDurationMin: 840,
        startTimeUtcMs: newerEnd - 7 * 3600000,
        endTimeUtcMs: newerEnd - 600000,
      );
      expect(fakeNotif.scheduledEatingWindows.length, 4);
      expect(
        fakeNotif.scheduledEatingWindows.last.fastEndTimeUtcMs,
        newerEnd - 600000,
      );

      // Delete past fast -> refreshes eating window from remaining completed fast
      await notifController.deleteFastRecord(latestId);
      expect(fakeNotif.scheduledEatingWindows.length, 5);

      // Backup import (replaceAll with no active fast) -> refreshes eating window
      final backupJson = jsonEncode({
        'schemaVersion': 2,
        'appId': 'com.neurral.fast_oclock',
        'exportedAtMs': fakeNowUtc.millisecondsSinceEpoch,
        'settings': {
          'defaultProtocolId': '16_8',
          'customDurationMin': 960,
          'themeMode': 'dark',
          'notifyGoalReached': true,
          'notifyEatingWindow': true,
          'showRemainingTime': false,
        },
        'records': [
          {
            'id': 'imp_1',
            'protocolId': '16_8',
            'startTimeMs': newerEnd - 16 * 3600000,
            'endTimeMs': newerEnd,
            'targetDurationMin': 960,
            'createdAtMs': newerEnd - 16 * 3600000,
            'updatedAtMs': newerEnd,
          },
        ],
      });
      await notifController.importBackupJson(
        backupJson,
        mode: BackupImportMode.replaceAll,
      );
      expect(fakeNotif.scheduledEatingWindows.length, 6);
      expect(fakeNotif.scheduledEatingWindows.last.fastEndTimeUtcMs, newerEnd);

      notifController.dispose();
    });
  });
}
