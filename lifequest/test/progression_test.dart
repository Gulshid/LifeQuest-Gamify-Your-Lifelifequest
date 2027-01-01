import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/store.dart';

class OldStore extends Store {
  OldStore(super.executor);
  @override
  int get schemaVersion => 1;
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
    },
  );
}

void main() {
  final date = DateTime(2026, 1, 6);
  test('Duplicate awards, level up, undo, skip and skill snapshots', () async {
    final s = Store(NativeDatabase.memory());
    addTearDown(s.close);
    await s.hero('A', 'Learning', 0);
    await s.save('Read', '2026-01-01', 127, null);
    await Future.wait([
      for (int i = 0; i < 2; i++) s.mark(1, '2026-01-01', 'Done'),
    ]);
    expect((await s.progress(date)).xp, 20);
    await s.hero('A', 'Fitness', 1);
    for (int i = 2; i <= 5; i++) {
      await s.mark(1, day(DateTime(2026, 1, i)), 'Done');
    }
    final p = await s.progress(date);
    expect(p.level, 2);
    expect(p.current, 0);
    expect(p.totals, {'Learning': 20, 'Fitness': 80});
    await s.mark(1, '2026-01-05', null);
    expect((await s.progress(date)).level, 1);
    await s.mark(1, '2026-01-05', 'Skipped');
    expect((await s.progress(date)).xp, 80);
    expect((await s.progress(DateTime(2026, 1, 9))).weekly, 40);
  });
  test('Upgrade existing events and reopen without double credit', () async {
    final dir = Directory.systemTemp.createTempSync();
    final file = File('${dir.path}/old.db');
    final old = OldStore(NativeDatabase(file));
    await old.save('Read', '2026-01-01', 127, null);
    await old.customStatement(
      "INSERT INTO events VALUES(1,'2026-01-01','Done','a'),(1,'2026-01-02','Skipped','b')",
    );
    await old.close();
    for (int i = 0; i < 2; i++) {
      final s = Store(NativeDatabase(file));
      expect((await s.progress(date)).totals, {'Earlier quests': 20});
      expect((await s.quests()).single.title, 'Read');
      await s.close();
    }
    dir.deleteSync(recursive: true);
  });
}
