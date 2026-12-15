import 'package:fast_oclock/widgets/tumbler_date_time_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TumblerDateTimePicker', () {
    test('normalizeInitial clamps year and drops sub-minute precision', () {
      final normalized = TumblerDateTimePicker.normalizeInitial(
        DateTime(2015, 5, 14, 9, 30, 45, 500),
        minYear: 2020,
        maxYear: 2030,
      );
      expect(normalized, DateTime(2020, 5, 14, 9, 30));
    });

    testWidgets('showModal Done without scrolling returns normalized DateTime',
        (WidgetTester tester) async {
      DateTime? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  picked = await TumblerDateTimePicker.showModal(
                    context,
                    title: 'Pick Time',
                    initialDateTimeLocal: DateTime(2018, 3, 15, 14, 25, 59),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(picked, DateTime(2020, 3, 15, 14, 25));
    });

    testWidgets(
        'switching month after looping day wheel keeps displayed and emitted day aligned',
        (WidgetTester tester) async {
      DateTime latest = DateTime(2026, 1, 3, 10, 0);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                child: TumblerDateTimePicker(
                  initialDateTimeLocal: latest,
                  minYear: 2020,
                  maxYear: 2028,
                  onChanged: (dt) => latest = dt,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final wheels = find.byType(ListWheelScrollView);
      final monthWheel = wheels.at(1);
      final dayWheel = wheels.at(2);

      // Loop day wheel forward by one full 31-day Jan revolution back onto day 3
      final dayController = tester
          .widget<ListWheelScrollView>(dayWheel)
          .controller as FixedExtentScrollController;
      dayController.jumpToItem(31 + 2);
      await tester.pumpAndSettle();
      expect(latest.day, 3);

      // Switch month from Jan (01) -> Feb (02)
      final monthController = tester
          .widget<ListWheelScrollView>(monthWheel)
          .controller as FixedExtentScrollController;
      monthController.jumpToItem(1);
      await tester.pumpAndSettle();

      expect(latest.month, 2);
      expect(latest.day, 3);
      expect(dayController.selectedItem % 28, 2);
    });

    testWidgets(
        'showDate true places AM/PM on right and leaves blank left column aligned with Year',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                child: TumblerDateTimePicker(
                  initialDateTimeLocal: DateTime(2026, 6, 15, 14, 30),
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final wheels = find.byType(ListWheelScrollView);
      expect(wheels, findsNWidgets(6));

      final yearRect = tester.getRect(wheels.at(0));
      final monthRect = tester.getRect(wheels.at(1));
      final dayRect = tester.getRect(wheels.at(2));
      final hourRect = tester.getRect(wheels.at(3));
      final minuteRect = tester.getRect(wheels.at(4));
      final amPmRect = tester.getRect(wheels.at(5));

      expect(hourRect.left, moreOrLessEquals(monthRect.left, epsilon: 1.0));
      expect(hourRect.right, moreOrLessEquals(monthRect.right, epsilon: 1.0));
      expect(minuteRect.left, moreOrLessEquals(dayRect.left, epsilon: 1.0));
      expect(minuteRect.right, moreOrLessEquals(dayRect.right, epsilon: 1.0));
      expect(hourRect.left, greaterThan(yearRect.left + 40));
      expect(amPmRect.left, greaterThanOrEqualTo(minuteRect.right - 0.5));
    });

    testWidgets(
        'showDate false centers Hour, Minute, and right-aligned AM/PM without blank left column',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                child: TumblerDateTimePicker(
                  initialDateTimeLocal: DateTime(2026, 6, 15, 23, 0),
                  showDate: false,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final wheels = find.byType(ListWheelScrollView);
      expect(wheels, findsNWidgets(3));

      final hourRect = tester.getRect(wheels.at(0));
      final minuteRect = tester.getRect(wheels.at(1));
      final amPmRect = tester.getRect(wheels.at(2));
      final pickerRect = tester.getRect(find.byType(TumblerDateTimePicker));

      expect(hourRect.width, moreOrLessEquals(minuteRect.width, epsilon: 1.0));
      expect(minuteRect.width, moreOrLessEquals(amPmRect.width, epsilon: 1.0));
      expect(amPmRect.left, greaterThanOrEqualTo(minuteRect.right - 0.5));
      // Centered: left margin before Hour matches right margin after AM/PM.
      final leftGap = hourRect.left - pickerRect.left;
      final rightGap = pickerRect.right - amPmRect.right;
      expect(leftGap, moreOrLessEquals(rightGap, epsilon: 1.0));
    });
  });
}
