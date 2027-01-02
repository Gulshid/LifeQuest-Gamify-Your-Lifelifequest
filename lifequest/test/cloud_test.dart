import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifequest/store.dart';

void main() {
  test(
    'Retry after lost response, preserve newer edits and refuse account switching',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      final file = File('${dir.path}/db');
      final s = Store(NativeDatabase(file));
      await s.hero('First', 'Fitness', 1);
      String? sent;
      await expectLater(
        s.synchronize('a', (id, patch) async {
          sent = id;
          throw const SocketException('offline');
        }, link: true),
        throwsA(isA<SocketException>()),
      );
      await s.close();
      final t = Store(NativeDatabase(file));
      await t.hero('Second', 'Fitness', 1);
      int calls = 0;
      await t.synchronize('a', (id, p) async {
        if (calls++ == 0) expect(id, sent);
        return t.snapshot();
      });
      expect(calls, 2);
      expect((await t.rows('SELECT name FROM hero')).single['name'], 'Second');
      await expectLater(
        t.synchronize(
          'b',
          (id, p) async => fail('must not upload'),
          link: true,
        ),
        throwsStateError,
      );
      await t.close();
      dir.deleteSync(recursive: true);
    },
  );
  const url = String.fromEnvironment('TEST_RPC');
  test(
    'Two devices reconcile offline rewards, gear, archives and undo',
    () async {
      final a = Store(NativeDatabase.memory());
      final b = Store(NativeDatabase.memory());
      final http = HttpClient();
      addTearDown(() async {
        http.close();
        await a.close();
        await b.close();
      });
      Future<RowData> exchange(String id, RowData delta) async {
        final req = await http.postUrl(Uri.parse(url));
        req.write(jsonEncode([id, delta]));
        return jsonDecode(
          await (await req.close()).transform(utf8.decoder).join(),
        );
      }

      Future<int> sync(Store s) => s.synchronize('user', exchange, link: true);
      final d = DateTime(2026, 2, 2);
      await a.hero('Nova', 'Learning', 1);
      for (int i = 0; i < 10; i++) {
        await a.save('Read $i', day(d), 127, null);
      }
      await sync(a);
      await sync(b);
      expect((await b.quests()).length, 10);
      for (final s in [a, b]) {
        for (final q in await s.quests()) {
          await s.mark(q.id, day(d), 'Done');
        }
      }
      await a.buy('gem');
      await a.equip('gem');
      await b.buy('wing');
      await b.buy('sun');
      await sync(a);
      expect(await sync(b), 1);
      await sync(a);
      expect((await a.progress(d)).xp, 200);
      expect((await b.adventure(d)).coins, 25);
      expect((await b.adventure(d)).victories, 1);
      expect((await b.adventure(d)).equipped, 'gem');
      final q = (await a.quests()).first;
      await a.archive(q.id);
      await a.mark(q.id, day(d), null);
      await sync(a);
      final stale = (await b.quests()).firstWhere((v) => v.title == q.title);
      await b.save('Stale', stale.start, 127, null, stale.id);
      await sync(b);
      expect((await b.quests()).length, 9);
      expect((await b.progress(d)).xp, 180);
      expect((await b.adventure(d)).coins, 25);
    },
    skip: url.isEmpty ? 'Requires a fresh disposable RPC test database' : false,
  );
}
