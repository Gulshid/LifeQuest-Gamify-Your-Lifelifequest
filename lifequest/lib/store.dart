import 'dart:convert';
import 'package:collection/collection.dart';
import 'catalog.dart';
import 'progress.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';

part 'economy.dart';
part 'sync.dart';

String day(DateTime d) =>
    DateTime(d.year, d.month, d.day).toIso8601String().substring(0, 10);
String clock(int m) =>
    '${(m ~/ 60).toString().padLeft(2, "0")}:${(m % 60).toString().padLeft(2, "0")}';
const skills = ['Learning', 'Fitness', 'Creativity', 'Mindfulness'];
const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
typedef RowData = Map<String, dynamic>;

class Quest {
  final int id, mask;
  final int? minute;
  final String title, start;
  Quest(RowData r)
    : id = r['id'],
      mask = r['mask'],
      minute = r['minute'],
      title = r['title'],
      start = r['start'];
  bool due(DateTime d) => mask == 0
      ? day(d) == start
      : day(d).compareTo(start) >= 0 && (mask & (1 << (d.weekday - 1))) != 0;
}

class Store extends GeneratedDatabase {
  Store([QueryExecutor? executor])
    : super(
        executor ??
            LazyDatabase(
              () async => NativeDatabase.createInBackground(
                File(
                  '${(await getApplicationDocumentsDirectory()).path}/lifequest.sqlite',
                ),
              ),
            ),
      );
  @override
  int get schemaVersion => 4;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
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
      await _createEconomy();
      await _cloudTables();
    },
    onUpgrade: (_, from, to) async {
      if (from < 2) {
        await createRewards();
        await customStatement(
          "INSERT INTO rewards SELECT e.quest,e.due,q.title,'Earlier quests',?,e.changed FROM events e JOIN quests q ON q.id=e.quest WHERE e.state='Done'",
          [Progress.reward],
        );
      }
      if (from < 4) await _cloudTables();
      if (from < 3) {
        await _createEconomy();
      }
    },
  );
  Future<void> createRewards() => customStatement(
    'CREATE TABLE rewards(quest INTEGER,due TEXT,title TEXT,skill TEXT,points INTEGER,earned TEXT,PRIMARY KEY(quest,due))',
  );
  Future<Progress> progress(DateTime now) async => Progress(
    await rows('SELECT * FROM rewards ORDER BY earned DESC,quest DESC'),
    now,
  );
  Future<void> hero(String name, String skill, int avatar) => customStatement(
    'INSERT OR REPLACE INTO hero VALUES (1,?,?,?)',
    [name, skill, avatar],
  );
  Future<void> save(
    String title,
    String start,
    int mask,
    int? minute, [
    int? id,
  ]) => id == null
      ? customStatement(
          'INSERT INTO quests(title,start,mask,minute) VALUES(?,?,?,?)',
          [title, start, mask, minute],
        )
      : customStatement(
          'UPDATE quests SET title=?,start=?,mask=?,minute=? WHERE id=?',
          [title, start, mask, minute, id],
        );
  Future<void> archive(int id) =>
      customStatement('UPDATE quests SET archived=1 WHERE id=?', [id]);
  Future<void> mark(
    int id,
    String date,
    String? state,
  ) => transaction(() async {
    final now = DateTime.now().toUtc().toIso8601String();
    if (state == null) {
      await customStatement('DELETE FROM events WHERE quest=? AND due=?', [
        id,
        date,
      ]);
    } else {
      await customStatement('INSERT OR REPLACE INTO events VALUES(?,?,?,?)', [
        id,
        date,
        state,
        now,
      ]);
    }
    if (state == 'Done') {
      await customStatement(
        "INSERT OR IGNORE INTO rewards SELECT id,?,title,COALESCE((SELECT skill FROM hero WHERE id=1),'Other'),?,? FROM quests WHERE id=?",
        [date, Progress.reward, now, id],
      );
      await customStatement(
        "INSERT OR IGNORE INTO strikes SELECT quest,due,date(due,'-6 days','weekday 1') FROM rewards WHERE quest=? AND due=?",
        [id, date],
      );
    } else {
      await customStatement('DELETE FROM rewards WHERE quest=? AND due=?', [
        id,
        date,
      ]);
    }
  });
  Future<List<RowData>> rows(String sql) async =>
      (await customSelect(sql).get()).map((r) => r.data).toList();
  Future<List<Quest>> quests() async => (await rows(
    'SELECT * FROM quests WHERE archived=0 ORDER BY id DESC',
  )).map(Quest.new).toList();
  Future<Map<int, String>> states(String date) async => {
    for (final r in await customSelect(
      'SELECT * FROM events WHERE due=?',
      variables: [Variable(date)],
    ).get())
      r.read<int>('quest'): r.read<String>('state'),
  };
}
