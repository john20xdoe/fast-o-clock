import 'package:fast_oclock/widgets/protocol_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ProtocolPicker clamps >72h custom duration to Slider max 72',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ProtocolPicker(
            selectedProtocolId: 'custom',
            currentCustomDurationMin: 120 * 60,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Custom Duration (72 hours)'), findsOneWidget);
    expect(find.text('Use Custom (72h)'), findsOneWidget);
  });
}
