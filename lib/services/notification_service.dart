import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

typedef ZonedScheduleFn = Future<void> Function({
  required int id,
  required String title,
  required String body,
  required tz.TZDateTime scheduledDate,
  required NotificationDetails notificationDetails,
  required AndroidScheduleMode androidScheduleMode,
});

typedef ShowNotificationFn = Future<void> Function({
  required int id,
  required String title,
  required String body,
  required NotificationDetails notificationDetails,
});

typedef CancelNotificationFn = Future<void> Function(int id);

class NotificationService {
  static const int goalReachedNotificationId = 1001;
  static const int eatingWindowNotificationId = 1002;
  static const int testImmediateNotificationId = 1003;
  static const int testScheduledNotificationId = 1004;

  static const String goalChannelId = 'fast_oclock_goal_met';
  static const String goalChannelName = 'Fasting Goal Met';
  static const String goalChannelDesc =
      'Alerts when your fasting target duration is reached';

  static const String eatingChannelId = 'fast_oclock_eating_ending';
  static const String eatingChannelName = 'Eating Window Ending';
  static const String eatingChannelDesc =
      'Reminders before your eating window closes';

  static const String androidSmallIcon = 'ic_stat_fast_oclock';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final DateTime Function() _clockUtc;
  final ZonedScheduleFn? _scheduleFn;
  final ShowNotificationFn? _showFn;
  final CancelNotificationFn? _cancelFn;

  bool _initialized;
  String? _lastError;

  NotificationService({
    DateTime Function()? clockUtc,
    ZonedScheduleFn? scheduleFn,
    ShowNotificationFn? showFn,
    CancelNotificationFn? cancelFn,
    bool initializedForTesting = false,
  })  : _clockUtc = clockUtc ?? (() => DateTime.now().toUtc()),
        _scheduleFn = scheduleFn,
        _showFn = showFn,
        _cancelFn = cancelFn,
        _initialized = initializedForTesting {
    if (initializedForTesting) {
      tz.initializeTimeZones();
    }
  }

  bool get isInitialized => _initialized;
  String? get lastError => _lastError;

  static int? computeEatingWindowReminderUtcMs({
    required int fastEndTimeUtcMs,
    required int targetDurationMin,
    required int nowUtcMs,
  }) {
    if (targetDurationMin >= 1440) return null;
    final eatingWindowMin = 1440 - targetDurationMin;
    final offsetMin =
        eatingWindowMin > 15 ? eatingWindowMin - 15 : eatingWindowMin;
    final reminderUtcMs = fastEndTimeUtcMs + offsetMin * 60000;
    if (reminderUtcMs <= nowUtcMs) return null;
    return reminderUtcMs;
  }

  static String eatingWindowReminderBody(int targetDurationMin) {
    final eatingWindowMin = 1440 - targetDurationMin;
    return eatingWindowMin > 15
        ? '15 minutes left in your eating window. Ready to start your next fast?'
        : 'Your eating window is ending. Ready to start your next fast?';
  }

  Future<void> init() async {
    if (_initialized) return;
    tz.initializeTimeZones();

    const androidInit = AndroidInitializationSettings(androidSmallIcon);
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
      macOS: darwinInit,
    );

    try {
      await _plugin.initialize(settings: settings);
      _initialized = true;
      _lastError = null;
    } catch (e) {
      _lastError = '$e';
      debugPrint('NotificationService.init failed: $e');
    }
  }

  Future<bool> requestPermissions() async {
    if (!_initialized) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? false;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
      final macos = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      if (macos != null) {
        return await macos.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
      return true;
    } catch (e) {
      _lastError = '$e';
      debugPrint('NotificationService.requestPermissions failed: $e');
      return false;
    }
  }

  Future<bool> areNotificationsEnabled() async {
    if (!_initialized) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.areNotificationsEnabled() ?? false;
      }
      return true;
    } catch (e) {
      _lastError = '$e';
      debugPrint('NotificationService.areNotificationsEnabled failed: $e');
      return false;
    }
  }

  Future<bool> canScheduleExactNotifications() async {
    if (!_initialized) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.canScheduleExactNotifications() ?? false;
      }
      return true;
    } catch (e) {
      _lastError = '$e';
      debugPrint('NotificationService.canScheduleExactNotifications failed: $e');
      return false;
    }
  }

  Future<bool> requestExactAlarmsPermission() async {
    if (!_initialized) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.requestExactAlarmsPermission() ?? false;
      }
      return true;
    } catch (e) {
      _lastError = '$e';
      debugPrint('NotificationService.requestExactAlarmsPermission failed: $e');
      return false;
    }
  }

  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async {
    if (!_initialized) return const [];
    try {
      return await _plugin.pendingNotificationRequests();
    } catch (e) {
      debugPrint('NotificationService.pendingNotificationRequests failed: $e');
      return const [];
    }
  }

  Future<AndroidScheduleMode> _resolveAndroidScheduleMode() async {
    if (_scheduleFn != null) {
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
    final canExact = await canScheduleExactNotifications();
    return canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  Future<void> _zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
  }) async {
    if (_scheduleFn != null) {
      await _scheduleFn(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: androidScheduleMode,
      );
      return;
    }
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: notificationDetails,
      androidScheduleMode: androidScheduleMode,
    );
  }

  Future<void> _cancelById(int id) async {
    if (_cancelFn != null) {
      await _cancelFn(id);
      return;
    }
    await _plugin.cancel(id: id);
  }

  Future<void> scheduleGoalReached({
    required int targetEndTimeUtcMs,
    required String protocolLabel,
  }) async {
    await cancelGoalReached();
    if (!_initialized) return;

    final nowMs = _clockUtc().millisecondsSinceEpoch;
    if (targetEndTimeUtcMs <= nowMs) return;

    final scheduledDate = tz.TZDateTime.fromMillisecondsSinceEpoch(
      tz.UTC,
      targetEndTimeUtcMs,
    );

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        goalChannelId,
        goalChannelName,
        channelDescription: goalChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );

    try {
      final scheduleMode = await _resolveAndroidScheduleMode();
      await _zonedSchedule(
        id: goalReachedNotificationId,
        title: 'Fasting Goal Reached!',
        body: 'You completed your $protocolLabel fasting target.',
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
      );
      _lastError = null;
    } catch (e) {
      _lastError = '$e';
      debugPrint('NotificationService.scheduleGoalReached failed: $e');
    }
  }

  Future<void> scheduleEatingWindowEnding({
    required int fastEndTimeUtcMs,
    required int targetDurationMin,
  }) async {
    await cancelEatingWindowEnding();
    if (!_initialized) return;

    final nowMs = _clockUtc().millisecondsSinceEpoch;
    final reminderUtcMs = computeEatingWindowReminderUtcMs(
      fastEndTimeUtcMs: fastEndTimeUtcMs,
      targetDurationMin: targetDurationMin,
      nowUtcMs: nowMs,
    );
    if (reminderUtcMs == null) return;

    final scheduledDate = tz.TZDateTime.fromMillisecondsSinceEpoch(
      tz.UTC,
      reminderUtcMs,
    );

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        eatingChannelId,
        eatingChannelName,
        channelDescription: eatingChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );

    final body = eatingWindowReminderBody(targetDurationMin);

    try {
      final scheduleMode = await _resolveAndroidScheduleMode();
      await _zonedSchedule(
        id: eatingWindowNotificationId,
        title: 'Eating Window Ending Soon',
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
      );
      _lastError = null;
    } catch (e) {
      _lastError = '$e';
      debugPrint('NotificationService.scheduleEatingWindowEnding failed: $e');
    }
  }

  Future<({bool ok, String message})> sendTestNotification({
    bool scheduled = true,
    Duration delay = const Duration(seconds: 10),
  }) async {
    if (!_initialized) {
      return (ok: false, message: 'Notifications are not initialized.');
    }

    if (_showFn == null && _scheduleFn == null) {
      var enabled = await areNotificationsEnabled();
      if (!enabled) {
        enabled = await requestPermissions();
      }
      if (!enabled) {
        return (ok: false, message: 'Notification permission is denied.');
      }
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        goalChannelId,
        goalChannelName,
        channelDescription: goalChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );

    try {
      if (!scheduled) {
        if (_showFn != null) {
          await _showFn(
            id: testImmediateNotificationId,
            title: "Fast O'Clock Test",
            body: 'Immediate test notification delivered.',
            notificationDetails: details,
          );
        } else {
          await _plugin.show(
            id: testImmediateNotificationId,
            title: "Fast O'Clock Test",
            body: 'Immediate test notification delivered.',
            notificationDetails: details,
          );
        }
        _lastError = null;
        return (ok: true, message: 'Immediate test notification sent.');
      }

      final targetMs =
          _clockUtc().millisecondsSinceEpoch + delay.inMilliseconds;
      final scheduledDate = tz.TZDateTime.fromMillisecondsSinceEpoch(
        tz.UTC,
        targetMs,
      );
      final mode = await _resolveAndroidScheduleMode();
      await _zonedSchedule(
        id: testScheduledNotificationId,
        title: "Fast O'Clock Test",
        body: 'Scheduled ${delay.inSeconds}s test notification delivered.',
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: mode,
      );
      _lastError = null;
      final modeLabel = mode == AndroidScheduleMode.exactAllowWhileIdle
          ? 'exact'
          : 'inexact';
      return (
        ok: true,
        message: 'Scheduled test notification in ${delay.inSeconds}s ($modeLabel).',
      );
    } catch (e) {
      _lastError = '$e';
      debugPrint('NotificationService.sendTestNotification failed: $e');
      return (ok: false, message: 'Test notification failed: $e');
    }
  }

  Future<void> cancelGoalReached() async {
    if (!_initialized) return;
    try {
      await _cancelById(goalReachedNotificationId);
    } catch (e) {
      debugPrint('NotificationService.cancelGoalReached failed: $e');
    }
  }

  Future<void> cancelEatingWindowEnding() async {
    if (!_initialized) return;
    try {
      await _cancelById(eatingWindowNotificationId);
    } catch (e) {
      debugPrint('NotificationService.cancelEatingWindowEnding failed: $e');
    }
  }
}
