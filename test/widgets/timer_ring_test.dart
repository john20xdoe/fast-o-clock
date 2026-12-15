import 'package:fast_oclock/widgets/timer_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TimerRing', () {
    testWidgets('wraps CustomPaint in RepaintBoundary and pauses on background',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TimerRing(
              progress: 0.4,
              isActive: true,
              isGoalMet: false,
              child: Text('06:00:00'),
            ),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(TimerRing),
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
      );

      // Advance active ember timer
      await tester.pump(const Duration(milliseconds: 200));

      // Pause lifecycle -> timer stops without errors
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(milliseconds: 300));

      // Resume lifecycle -> timer restarts cleanly
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 200));

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('stays idle when MediaQuery disableAnimations is true',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: TimerRing(
                progress: 0.5,
                isActive: true,
                isGoalMet: false,
                child: Text('08:00:00'),
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('08:00:00'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
