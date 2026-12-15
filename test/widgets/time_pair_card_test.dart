import 'package:fast_oclock/widgets/time_pair_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatDurationPill', () {
    test('returns null for zero, sub-minute, and negative durations', () {
      expect(formatDurationPill(Duration.zero), isNull);
      expect(formatDurationPill(const Duration(seconds: 45)), isNull);
      expect(formatDurationPill(const Duration(minutes: -10)), isNull);
    });

    test('formats minutes, hours+minutes, and days+hours+minutes cleanly', () {
      expect(formatDurationPill(const Duration(minutes: 45)), '45 Min');
      expect(formatDurationPill(const Duration(hours: 16)), '16 H, 00 Min');
      expect(
        formatDurationPill(const Duration(days: 1, hours: 4, minutes: 30)),
        '1 D, 04 H, 30 Min',
      );
    });
  });

  group('TimePairCard', () {
    final start = DateTime(2026, 11, 24, 20, 0);
    final end = DateTime(2026, 11, 25, 12, 0);

    testWidgets('overlays duration pill without displacing End row',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TimePairCard(
                      key: const ValueKey('with_pill'),
                      start: TimePairEntry(
                        label: 'Start Time',
                        localTime: start,
                      ),
                      end: TimePairEntry(
                        label: 'End Time',
                        localTime: end,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TimePairCard(
                      key: const ValueKey('without_pill'),
                      start: TimePairEntry(
                        label: 'Start Time',
                        localTime: start,
                      ),
                      end: TimePairEntry(
                        label: 'End Time',
                        localTime: start, // 0 min -> pill hidden
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(TimePairCard.durationPillKey), findsOneWidget);
      expect(find.text('16 H, 00 Min'), findsOneWidget);

      final withPillSize = tester.getSize(find.byKey(const ValueKey('with_pill')));
      final withoutPillSize =
          tester.getSize(find.byKey(const ValueKey('without_pill')));
      expect(withPillSize.height, equals(withoutPillSize.height));

      final cardRect = tester.getRect(find.byKey(const ValueKey('with_pill')));
      final pillRect = tester.getRect(find.byKey(TimePairCard.durationPillKey));
      expect(pillRect.center.dx, moreOrLessEquals(cardRect.center.dx, epsilon: 1.0));
      expect(pillRect.center.dy, moreOrLessEquals(cardRect.center.dy, epsilon: 1.0));
    });

    testWidgets('hides pill when end time is null or before start',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TimePairCard(
                  start: TimePairEntry(label: 'Start Time', localTime: start),
                  end: const TimePairEntry(
                    label: 'End Time',
                    localTime: null,
                    placeholder: 'Select end time',
                  ),
                ),
                TimePairCard(
                  start: TimePairEntry(label: 'Start Time', localTime: end),
                  end: TimePairEntry(label: 'End Time', localTime: start),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byKey(TimePairCard.durationPillKey), findsNothing);
    });

    testWidgets('wraps pill in IgnorePointer so taps pass through to rows',
        (WidgetTester tester) async {
      var startTapped = 0;
      var endTapped = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                child: TimePairCard(
                  start: TimePairEntry(
                    label: 'Start Time',
                    localTime: start,
                    onTap: () => startTapped++,
                  ),
                  end: TimePairEntry(
                    label: 'End Time',
                    localTime: end,
                    onTap: () => endTapped++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final pillFinder = find.byKey(TimePairCard.durationPillKey);
      expect(
        find.ancestor(of: pillFinder, matching: find.byType(IgnorePointer)),
        findsAtLeastNWidgets(1),
      );

      final pillRect = tester.getRect(pillFinder);
      // Tap upper half of pill -> hits Start row; lower half -> hits End row.
      await tester.tapAt(Offset(pillRect.center.dx, pillRect.top + 2));
      await tester.tapAt(Offset(pillRect.center.dx, pillRect.bottom - 2));
      await tester.pump();

      expect(startTapped, 1);
      expect(endTapped, 1);
    });

    testWidgets('renders cleanly at larger text scale without overflow',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 340,
                  child: TimePairCard(
                    style: TimePairCardStyle.elevatedCard,
                    start: TimePairEntry(
                      label: 'Started',
                      labelSuffix: '3 hr ago',
                      localTime: start,
                      trailingIcon: const Icon(Icons.edit_rounded, size: 16),
                    ),
                    end: TimePairEntry(
                      label: 'Target End',
                      labelSuffix: 'in 13 hr',
                      localTime: start.add(
                        const Duration(days: 1, hours: 4, minutes: 30),
                      ),
                      trailingIcon: const Icon(Icons.flag_outlined),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('1 D, 04 H, 30 Min'), findsOneWidget);
    });
  });
}
