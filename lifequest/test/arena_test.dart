import 'dart:io';
import 'package:drift/drift.dart' show MigrationStrategy;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifequest/store.dart';
import 'package:lifequest/main.dart';

class PhaseThree extends Store {
  PhaseThree(super.executor);
  @override
  int get schemaVersion => 2;
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement(
        'CREATE TABLE hero(id INTEGER PRIMARY KEY,name TEXT,skill TEXT,avatar INTEGER)',
      );
      await customStatement(
        'CREATE TABLE quests(id INTEGER PRIMARY KEY AUTOINCREMENT,title TEXT,start TEXT,mask INTEGER,minute INTEGER,archived INTEGER DEFAULT 0)',
      );
      await customStatement(
        'CREATE TABLE events(quest INTEGER,due TEXT,state TEXT,changed TEXT,PRIMARY KEY(quest,due))',
      );
      await createRewards();
    },
  );
}

Future<void> earn(Store s, int n, DateTime date) async {
  for (int i = 1; i <= n; i++) {
    await s.save('Walk $i', day(date), 127, null);
    await s.mark(i, day(date), 'Done');
  }
}

void main() {
  final sunday = DateTime(2026, 1, 4);
  test(
    'Weekly victory pays once across undo, repeated taps and Monday',
    () async {
      final s = Store(NativeDatabase.memory());
      addTearDown(s.close);
      await earn(s, 9, sunday);
      expect((await s.adventure(sunday)).health, 10);
      await s.save('Ten', day(sunday), 127, null);
      for (final state in ['Skipped', 'Done', 'Done', null, 'Done']) {
        await s.mark(10, day(sunday), state);
      }
      final a = await s.adventure(sunday);
      expect(a.coins, 100);
      expect(a.victories, 1);
      expect(a.health, 0);
      final monday = DateTime(2026, 1, 5);
      expect((await s.adventure(monday)).health, 100);
      await s.mark(1, day(monday), 'Done');
      expect((await s.adventure(monday)).health, 90);
      expect((await s.adventure(monday)).coins, 105);
    },
  );
  test('Concurrent buys, insufficient funds and unowned equipment', () async {
    final s = Store(NativeDatabase.memory());
    addTearDown(s.close);
    await earn(s, 3, sunday);
    expect(await s.buy('gem'), false);
    await s.equip('gem');
    expect((await s.adventure(sunday)).equipped, isNull);
    final buys = await Future.wait([s.buy('sun'), s.buy('sun')]);
    expect(buys.where((e) => e).length, 1);
    expect((await s.adventure(sunday)).coins, 0);
    await s.equip('sun');
    await s.equip(null);
    expect((await s.adventure(sunday)).equipped, isNull);
  });
  test(
    'Phase 3 migration credits history and persists gear on restart',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      final file = File('${dir.path}/progress.sqlite');
      final old = PhaseThree(NativeDatabase(file));
      await old.hero('Nova', 'Fitness', 1);
      for (int i = 1; i <= 10; i++) {
        await old.save('Walk', day(sunday), 127, null);
        await old.customStatement(
          "INSERT INTO rewards VALUES(?,?,'Walk','Fitness',20,'t')",
          [i, day(sunday)],
        );
      }
      await old.close();
      final s = Store(NativeDatabase(file));
      expect(await s.buy('gem'), true);
      await s.equip('gem');
      await s.motion(true);
      await s.close();
      final next = Store(NativeDatabase(file));
      final a = await next.adventure(sunday);
      expect(a.coins, 40);
      expect(a.equipped, 'gem');
      expect(a.calm, true);
      expect((await next.progress(sunday)).xp, 200);
      await next.close();
      dir.deleteSync(recursive: true);
    },
  );
  testWidgets('Buy and equip an emblem from the arena', (t) async {
    final s = Store(NativeDatabase.memory());
    await s.hero('Nova', 'Learning', 0);
    await earn(s, 3, DateTime.now());
    await t.pumpWidget(
      ProviderScope(
        overrides: [db.overrideWithValue(s)],
        child: const LifeQuest(),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      await t.tap(target);
      await t.pumpAndSettle();
    }

    await tap('Arena');
    await tap('15 coins');
    await tap('Buy');
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await tap('Equip');
    expect(find.text('Remove'), findsOneWidget);
    await tap('Today');
    expect(find.byIcon(Icons.workspace_premium), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await s.close();
  });
}
