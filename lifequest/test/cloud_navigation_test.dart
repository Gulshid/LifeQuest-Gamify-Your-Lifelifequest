import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/main.dart';

void main() {
  testWidgets('Manual sync closes only the successful account route', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const Scaffold(body: Text('Cloud saves')),
                ),
              ),
              child: const Text('Today'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Today'));
    await t.pumpAndSettle();
    final page = t.element(find.text('Cloud saves'));
    await finishCloudSync(page, Future.value(false));
    await t.pumpAndSettle();
    expect(find.text('Cloud saves'), findsOneWidget);
    await finishCloudSync(page, Future.value(true));
    await t.pumpAndSettle();
    expect(find.text('Cloud saves'), findsNothing);
    expect(find.text('Today'), findsOneWidget);
  });
}
