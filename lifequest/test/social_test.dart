import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/native.dart';
import 'package:lifequest/main.dart';
import 'package:lifequest/store.dart';

void main() {
  testWidgets('Social explains account linking and leaves guest data intact', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = Store(NativeDatabase.memory());
    await store.hero('Nova', 'Fitness', 1);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [db.overrideWithValue(store)],
        child: const LifeQuest(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Social'));
    await tester.pumpAndSettle();
    expect(find.textContaining('link your save'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Nova'), findsOneWidget);
    expect((await store.linkInfo())['owner'], isNull);
    await tester.pumpWidget(const SizedBox());
    await store.close();
  });
}
