import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

void main() {
  testWidgets('SpamLocker test environment works', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Text('SpamLocker'),
        ),
      ),
    );

    expect(find.text('SpamLocker'), findsOneWidget);
  });
}
