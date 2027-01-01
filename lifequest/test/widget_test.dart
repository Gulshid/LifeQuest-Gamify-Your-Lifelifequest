import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/store.dart';
import 'package:lifequest/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';

void main() {
  test(
    'Repeat days, edits, skip, undo, archive and profile survive reopening',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      final file = File('${dir.path}/test.db');
      var s = Store(NativeDatabase(file));
      await s.hero('Nova', 'Learning', 1);
      await s.save('Read', '2026-01-05', 5, 600);
      final q = (await s.quests()).single;
      expect(q.due(DateTime(2025, 12, 29)), false);
      expect(q.due(DateTime(2026, 1, 5)), true);
      expect(q.due(DateTime(2026, 1, 6)), false);
      expect(q.due(DateTime(2026, 1, 7)), true);
      await s.mark(q.id, q.start, 'Done');
      await s.mark(q.id, q.start, 'Done');
      await s.close();
      s = Store(NativeDatabase(file));
      expect((await s.rows('SELECT * FROM hero')).single['name'], 'Nova');
      expect(await s.states(q.start), {q.id: 'Done'});
      expect(await s.states('2026-01-07'), isEmpty);
      await s.mark(q.id, '2026-01-07', 'Skipped');
      expect((await s.states('2026-01-07'))[q.id], 'Skipped');
      await s.mark(q.id, '2026-01-07', null);
      expect(await s.states('2026-01-07'), isEmpty);
      await s.save('Book', q.start, 0, null, q.id);
      expect((await s.quests()).single.due(DateTime(2026, 1, 7)), false);
      await s.archive(q.id);
      expect(await s.quests(), isEmpty);
      await s.close();
      dir.deleteSync(recursive: true);
    },
  );
  testWidgets('Create hero and finish a quest', (t) async {
    final store = Store(NativeDatabase.memory());
    await t.pumpWidget(
      ProviderScope(
        overrides: [db.overrideWithValue(store)],
        child: const LifeQuest(),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), 'Nova');
    await t.pumpAndSettle();
    await t.tap(find.text('Start adventure'));
    await t.pumpAndSettle();
    await t.tap(find.text('New quest'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), 'Read');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Save quest'));
    await t.tap(find.text('Save quest'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Complete'));
    await t.pumpAndSettle();
    expect(find.text('1 of 1 complete today'), findsOneWidget);
    await t.tap(find.text('Progress'));
    await t.pumpAndSettle();
    expect(find.text('20 XP earned'), findsOneWidget);
    expect(find.text('80 XP to level 2'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await store.close();
  });
}
