import 'package:fast_oclock/models/fast_record.dart';
import 'package:fast_oclock/services/database_service.dart';
import 'package:fast_oclock/widgets/fast_editor_sheet.dart';
import 'package:fast_oclock/widgets/time_pair_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late DatabaseService dbService;
  final fixedNowUtc = DateTime.utc(2026, 11, 23, 12, 0);
  final nowMs = fixedNowUtc.millisecondsSinceEpoch;

  setUp(() {
    dbService = DatabaseService(overridePath: inMemoryDatabasePath);
  });

  tearDown(() async {
    await dbService.close();
  });

  Widget wrapSheet(FastEditorSheet sheet) {
    return MaterialApp(
      home: Scaffold(body: sheet),
    );
  }

  Future<void> pumpUntil(
    WidgetTester tester,
    bool Function() predicate, {
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (!predicate() && DateTime.now().isBefore(deadline)) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  group('FastEditorSheet 4h minimum validation', () {
    testWidgets(
      'completeActive shows error and disables Save to Timeline when < 4h',
      (tester) async {
        await tester.pumpWidget(
          wrapSheet(
            FastEditorSheet(
              mode: FastEditorMode.completeActive,
              databaseService: dbService,
              recordId: 'active_1',
              initialProtocolId: '16_8',
              initialTargetDurationMin: 960,
              initialStartTimeUtcMs: nowMs - 2 * 3600000,
              initialEndTimeUtcMs: nowMs,
              clockUtc: () => fixedNowUtc,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('2 H, 00 Min'), findsOneWidget);
        expect(
          find.text(DatabaseService.minCompletedFastDurationError),
          findsOneWidget,
        );
        expect(find.text('How did this fasting feel?'), findsNothing);
        expect(find.text('Add note'), findsNothing);

        final saveButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Save to Timeline'),
        );
        expect(saveButton.onPressed, isNull);
        expect(find.text('Delete'), findsOneWidget);
      },
    );

    testWidgets(
      'editPast shows error and disables Save when < 4h, enables when >= 4h',
      (tester) async {
        await tester.pumpWidget(
          wrapSheet(
            FastEditorSheet(
              key: const ValueKey('past_1'),
              mode: FastEditorMode.editPast,
              databaseService: dbService,
              recordId: 'past_1',
              initialProtocolId: '16_8',
              initialTargetDurationMin: 960,
              initialStartTimeUtcMs: nowMs - 3 * 3600000,
              initialEndTimeUtcMs: nowMs,
              clockUtc: () => fixedNowUtc,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('3 H, 00 Min'), findsOneWidget);
        expect(
          find.text(DatabaseService.minCompletedFastDurationError),
          findsOneWidget,
        );
        expect(find.text('How did this fasting feel?'), findsNothing);
        expect(find.text('Add note'), findsNothing);
        final disabledSave = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Save'),
        );
        expect(disabledSave.onPressed, isNull);

        await tester.pumpWidget(
          wrapSheet(
            FastEditorSheet(
              key: const ValueKey('past_2'),
              mode: FastEditorMode.editPast,
              databaseService: dbService,
              recordId: 'past_2',
              initialProtocolId: '16_8',
              initialTargetDurationMin: 960,
              initialStartTimeUtcMs: nowMs - 4 * 3600000,
              initialEndTimeUtcMs: nowMs,
              clockUtc: () => fixedNowUtc,
            ),
          ),
        );
        await pumpUntil(
          tester,
          () =>
              tester
                  .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
                  .onPressed !=
              null,
        );

        expect(find.text('4 H, 00 Min'), findsOneWidget);
        expect(
          find.text(DatabaseService.minCompletedFastDurationError),
          findsNothing,
        );
        final enabledSave = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Save'),
        );
        expect(enabledSave.onPressed, isNotNull);
      },
    );

    testWidgets(
      'shows Clean/Modified toggle, conditional Early-End Reason, target chips, and collapsed note',
      (tester) async {
        await tester.pumpWidget(
          wrapSheet(
            FastEditorSheet(
              mode: FastEditorMode.addPast,
              databaseService: dbService,
              initialProtocolId: '16_8',
              initialTargetDurationMin: 960,
              initialStartTimeUtcMs: nowMs - 10 * 3600000,
              initialEndTimeUtcMs: nowMs,
              clockUtc: () => fixedNowUtc,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('10 H, 00 Min'), findsOneWidget);
        expect(find.text('Target Hours'), findsOneWidget);
        expect(find.text('16h'), findsOneWidget);
        expect(find.text('Clean'), findsOneWidget);
        expect(find.text('Modified'), findsOneWidget);
        expect(find.text('Early-End Reason'), findsOneWidget);
        expect(find.text('Hungry'), findsOneWidget);

        // Collapsed note expands on tap
        expect(find.text('Optional Note'), findsNothing);
        await tester.ensureVisible(find.text('Add note'));
        await tester.tap(find.text('Add note'));
        await tester.pumpAndSettle();
        expect(find.text('Optional Note'), findsOneWidget);
      },
    );

    testWidgets(
      'addPast defaults to blank Start and End times with Save disabled and no overlap error',
      (tester) async {
        await tester.pumpWidget(
          wrapSheet(
            FastEditorSheet(
              mode: FastEditorMode.addPast,
              databaseService: dbService,
              initialProtocolId: '16_8',
              initialTargetDurationMin: 960,
              clockUtc: () => fixedNowUtc,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Select start time'), findsOneWidget);
        expect(find.text('Select end time'), findsOneWidget);
        expect(find.byKey(TimePairCard.durationPillKey), findsNothing);
        final saveButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Save'),
        );
        expect(saveButton.onPressed, isNull);
      },
    );
  });

  group('FastEditorMode.startNew', () {
    testWidgets(
      'renders Begin your fast sheet with Start Time, Target End, and enabled Start Fast',
      (tester) async {
        await tester.pumpWidget(
          wrapSheet(
            FastEditorSheet(
              mode: FastEditorMode.startNew,
              databaseService: dbService,
              initialProtocolId: '16_8',
              initialTargetDurationMin: 960,
              initialStartTimeUtcMs: nowMs,
              clockUtc: () => fixedNowUtc,
            ),
          ),
        );
        await pumpUntil(
          tester,
          () =>
              tester
                  .widget<FilledButton>(
                    find.widgetWithText(FilledButton, 'Start Fast'),
                  )
                  .onPressed !=
              null,
        );

        expect(find.text('Begin your fast:'), findsOneWidget);
        expect(find.text('16:8 Preset'), findsOneWidget);
        expect(find.text('Start Time'), findsOneWidget);
        expect(find.text('Estimated End Time'), findsOneWidget);
        expect(find.text('16 H, 00 Min'), findsOneWidget);
        expect(find.text('How did this fasting feel?'), findsNothing);
        expect(find.text('Delete'), findsNothing);

        final startButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Start Fast'),
        );
        expect(startButton.onPressed, isNotNull);
      },
    );

    testWidgets(
      'disables Start Fast when start time is in future or overlaps completed fast',
      (tester) async {
        await tester.runAsync(() async {
          await dbService.insertRecord(
            FastRecord(
              id: 'prev_1',
              protocolId: '16_8',
              startTimeMs: nowMs - 20 * 3600000,
              endTimeMs: nowMs - 4 * 3600000,
              targetDurationMin: 960,
              createdAtMs: nowMs - 20 * 3600000,
              updatedAtMs: nowMs - 4 * 3600000,
            ),
            nowUtcMs: nowMs,
          );
        });

        await tester.pumpWidget(
          wrapSheet(
            FastEditorSheet(
              key: const ValueKey('start_overlap'),
              mode: FastEditorMode.startNew,
              databaseService: dbService,
              initialProtocolId: '16_8',
              initialTargetDurationMin: 960,
              initialStartTimeUtcMs: nowMs - 5 * 3600000,
              clockUtc: () => fixedNowUtc,
            ),
          ),
        );
        await pumpUntil(
          tester,
          () => find.textContaining('Overlaps with').evaluate().isNotEmpty,
        );

        expect(find.textContaining('Overlaps with'), findsOneWidget);
        final overlapButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Start Fast'),
        );
        expect(overlapButton.onPressed, isNull);

        await tester.pumpWidget(
          wrapSheet(
            FastEditorSheet(
              key: const ValueKey('start_future'),
              mode: FastEditorMode.startNew,
              databaseService: dbService,
              initialProtocolId: '16_8',
              initialTargetDurationMin: 960,
              initialStartTimeUtcMs: nowMs + 60000,
              clockUtc: () => fixedNowUtc,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Start time cannot be in the future.'), findsOneWidget);
        final futureButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Start Fast'),
        );
        expect(futureButton.onPressed, isNull);
      },
    );
  });
}
