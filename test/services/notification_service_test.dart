import 'package:fast_oclock/services/notification_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  group('NotificationService.computeEatingWindowReminderUtcMs', () {
    const baseEndMs = 1795200000000;

    test('computes 15m before eating window closes for 16:8 and 23:1', () {
      // 16:8 -> 8h (480m) eating window -> offset 465m
      final r168 = NotificationService.computeEatingWindowReminderUtcMs(
        fastEndTimeUtcMs: baseEndMs,
        targetDurationMin: 960,
        nowUtcMs: baseEndMs,
      );
      expect(r168, baseEndMs + 465 * 60000);

      // 23:1 -> 1h (60m) eating window -> offset 45m
      final r231 = NotificationService.computeEatingWindowReminderUtcMs(
        fastEndTimeUtcMs: baseEndMs,
        targetDurationMin: 1380,
        nowUtcMs: baseEndMs,
      );
      expect(r231, baseEndMs + 45 * 60000);
    });

    test('uses full eating window when window <= 15m and adjusts copy', () {
      // 1430m fast -> 10m eating window -> offset 10m
      final reminder = NotificationService.computeEatingWindowReminderUtcMs(
        fastEndTimeUtcMs: baseEndMs,
        targetDurationMin: 1430,
        nowUtcMs: baseEndMs,
      );
      expect(reminder, baseEndMs + 10 * 60000);
      expect(
        NotificationService.eatingWindowReminderBody(1430),
        isNot(contains('15 minutes left')),
      );
    });

    test('returns null for >= 24h protocols or past reminder timestamps', () {
      expect(
        NotificationService.computeEatingWindowReminderUtcMs(
          fastEndTimeUtcMs: baseEndMs,
          targetDurationMin: 1440,
          nowUtcMs: baseEndMs,
        ),
        isNull,
      );
      expect(
        NotificationService.computeEatingWindowReminderUtcMs(
          fastEndTimeUtcMs: baseEndMs,
          targetDurationMin: 960,
          nowUtcMs: baseEndMs + 465 * 60000,
        ),
        isNull,
      );
    });
  });

  group('NotificationService scheduling & diagnostics', () {
    test('uses dedicated channels, IDs 1001..1004, and captures schedule errors',
        () async {
      final fixedNowUtc = DateTime.utc(2026, 12, 15, 10, 0);
      final scheduled = <({
        int id,
        String channelId,
        Importance? importance,
        tz.TZDateTime date,
      })>[];
      final shown = <({int id, String channelId})>[];
      final cancelled = <int>[];
      bool throwOnSchedule = false;

      final service = NotificationService(
        clockUtc: () => fixedNowUtc,
        initializedForTesting: true,
        scheduleFn: ({
          required id,
          required title,
          required body,
          required scheduledDate,
          required notificationDetails,
          required androidScheduleMode,
        }) async {
          if (throwOnSchedule) {
            throw StateError('exact alarm blocked');
          }
          scheduled.add((
            id: id,
            channelId: notificationDetails.android!.channelId,
            importance: notificationDetails.android!.importance,
            date: scheduledDate,
          ));
        },
        showFn: ({
          required id,
          required title,
          required body,
          required notificationDetails,
        }) async {
          shown.add((
            id: id,
            channelId: notificationDetails.android!.channelId,
          ));
        },
        cancelFn: (id) async => cancelled.add(id),
      );

      final goalEndMs =
          fixedNowUtc.add(const Duration(hours: 16)).millisecondsSinceEpoch;
      await service.scheduleGoalReached(
        targetEndTimeUtcMs: goalEndMs,
        protocolLabel: '16:8',
      );
      expect(cancelled, contains(NotificationService.goalReachedNotificationId));
      expect(scheduled.last.id, 1001);
      expect(scheduled.last.channelId, NotificationService.goalChannelId);
      expect(scheduled.last.importance, Importance.high);

      await service.scheduleEatingWindowEnding(
        fastEndTimeUtcMs: fixedNowUtc.millisecondsSinceEpoch,
        targetDurationMin: 960,
      );
      expect(
        cancelled,
        contains(NotificationService.eatingWindowNotificationId),
      );
      expect(scheduled.last.id, 1002);
      expect(scheduled.last.channelId, NotificationService.eatingChannelId);
      expect(scheduled.last.importance, Importance.high);

      final immediateRes = await service.sendTestNotification(scheduled: false);
      expect(immediateRes.ok, isTrue);
      expect(shown.single.id, 1003);
      expect(shown.single.channelId, NotificationService.goalChannelId);

      final scheduledRes = await service.sendTestNotification(scheduled: true);
      expect(scheduledRes.ok, isTrue);
      expect(scheduled.last.id, 1004);
      expect(scheduled.last.channelId, NotificationService.goalChannelId);
      expect(
        scheduled.last.date.millisecondsSinceEpoch,
        fixedNowUtc.add(const Duration(seconds: 10)).millisecondsSinceEpoch,
      );
      expect(service.lastError, isNull);

      throwOnSchedule = true;
      final failRes = await service.sendTestNotification(scheduled: true);
      expect(failRes.ok, isFalse);
      expect(service.lastError, contains('exact alarm blocked'));
    });
  });
}
