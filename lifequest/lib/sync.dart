part of 'store.dart';

typedef Exchange = Future<RowData> Function(String id, RowData changes);
const sections = ['hero', 'quests', 'events', 'hits', 'inventory', 'gear'];
RowData changesSince(RowData base, RowData current) {
  final patch = <String, dynamic>{};
  for (final section in sections) {
    final old = base[section] as Map? ?? {};
    final now = current[section] as Map? ?? {};
    final delta = <String, dynamic>{};
    for (final key in {...old.keys, ...now.keys}) {
      if (!const DeepCollectionEquality().equals(old[key], now[key])) {
        delta[key] = now[key];
      }
    }
    if (delta.isNotEmpty) patch[section] = delta;
  }
  return patch;
}

extension CloudStore on Store {
  Future<void> _cloudTables() async {
    await customStatement(
      'CREATE TABLE identities(local INTEGER PRIMARY KEY,remote TEXT UNIQUE NOT NULL)',
    );
    await customStatement(
      'CREATE TABLE cloud(id INTEGER PRIMARY KEY,owner TEXT,base TEXT,pending TEXT,stamp TEXT)',
    );
    await customStatement('INSERT INTO cloud(id) VALUES(1)');
  }

  Future<RowData> linkInfo() async =>
      (await rows('SELECT * FROM cloud')).single;
  Future<RowData> snapshot() async {
    await customStatement(
      'INSERT OR IGNORE INTO identities SELECT id,lower(hex(randomblob(16))) FROM quests',
    );
    final qs = await rows(
      'SELECT remote,title,start,mask,minute,archived FROM quests JOIN identities ON local=id',
    );
    final events = await rows(
      "SELECT remote||':'||e.due AS k,e.state,e.changed,r.title,r.skill FROM events e JOIN identities ON e.quest=local LEFT JOIN rewards r ON r.quest=e.quest AND r.due=e.due",
    );
    final hits = await rows(
      "SELECT remote||':'||due AS k FROM strikes JOIN identities ON quest=local",
    );
    final hero = (await rows('SELECT name,skill,avatar FROM hero')).firstOrNull;
    final gear = (await rows('SELECT equipped,calm FROM gear')).single;
    return {
      'hero': {if (hero != null) 'profile': hero},
      'quests': {for (final q in qs) q['remote']: q},
      'events': {for (final e in events) e['k']: e},
      'hits': {for (final h in hits) h['k']: true},
      'inventory': {
        for (final i in await rows('SELECT item FROM inventory'))
          i['item']: true,
      },
      'gear': {if (hero != null) 'style': gear},
    };
  }

  Future<void> _install(RowData doc) async {
    final profile = doc['hero']['profile'];
    if (profile != null) {
      await hero(profile['name'], profile['skill'], profile['avatar']);
    }
    final ids = {
      for (final r in await rows('SELECT * FROM identities'))
        r['remote']: r['local'],
    };
    for (final e in (doc['quests'] as Map).entries) {
      final q = e.value;
      if (!ids.containsKey(e.key)) {
        final id = await customInsert(
          'INSERT INTO quests(title) VALUES(?)',
          variables: [Variable<String>(q['title'])],
        );
        await customStatement('INSERT INTO identities VALUES(?,?)', [
          id,
          e.key,
        ]);
        ids[e.key] = id;
      }
      await customStatement(
        'UPDATE quests SET title=?,start=?,mask=?,minute=?,archived=? WHERE id=?',
        [
          q['title'],
          q['start'],
          q['mask'],
          q['minute'],
          q['archived'],
          ids[e.key],
        ],
      );
    }
    for (final table in ['events', 'rewards', 'strikes', 'inventory']) {
      await customStatement('DELETE FROM $table');
    }
    for (final entry in (doc['events'] as Map).entries) {
      final parts = (entry.key as String).split(':');
      final q = ids[parts.first]!;
      final e = entry.value;
      await customStatement('INSERT INTO events VALUES(?,?,?,?)', [
        q,
        parts.last,
        e['state'],
        e['changed'],
      ]);
      if (e['state'] == 'Done') {
        await customStatement('INSERT INTO rewards VALUES(?,?,?,?,?,?)', [
          q,
          parts.last,
          e['title'],
          e['skill'],
          Progress.reward,
          e['changed'],
        ]);
      }
    }
    for (final k in (doc['hits'] as Map).keys) {
      final p = (k as String).split(':');
      await customStatement(
        "INSERT INTO strikes SELECT ?,?,date(?,'-6 days','weekday 1')",
        [ids[p.first]!, p.last, p.last],
      );
    }
    for (final item in (doc['inventory'] as Map).keys) {
      await customStatement('INSERT INTO inventory VALUES(?,?)', [
        item,
        catalog[item]!.price,
      ]);
    }
    final style = doc['gear']['style'];
    await equip(null);
    if (style != null) {
      await equip(style['equipped']);
      await motion(style['calm'] == 1);
    }
  }

  // Persist each request before sending. A lost response reuses the same ID.
  Future<int> synchronize(
    String uid,
    Exchange send, {
    bool link = false,
  }) async {
    for (int attempt = 0; attempt < 4; attempt++) {
      final batch = await transaction<RowData>(() async {
        final info = await linkInfo();
        if (info['owner'] != uid && !(link && info['owner'] == null)) {
          throw StateError('Different account');
        }
        if (info['pending'] != null) return jsonDecode(info['pending']);
        final local = await snapshot();
        final base = jsonDecode(info['base'] ?? '{}');
        final delta = changesSince(base, local);
        final id = (await rows(
          'SELECT lower(hex(randomblob(16))) AS id',
        )).single['id'];
        final b = {'id': id, 'delta': delta, 'local': local};
        await customStatement('UPDATE cloud SET owner=?,pending=?', [
          uid,
          jsonEncode(b),
        ]);
        return b;
      });
      final remote = await send(batch['id'], batch['delta']);
      final done = await transaction(() async {
        final info = await linkInfo();
        if (info['owner'] != uid ||
            info['pending'] == null ||
            jsonDecode(info['pending'])['id'] != batch['id']) {
          throw StateError('Stale response');
        }
        final current = await snapshot();
        if (changesSince(batch['local'], current).isNotEmpty) {
          // Keep edits made during the request and send only those edits next.
          await customStatement('UPDATE cloud SET base=?,pending=NULL', [
            jsonEncode(batch['local']),
          ]);
          return false;
        }
        if (changesSince(current, remote).isNotEmpty) await _install(remote);
        final base = await snapshot();
        await customStatement('UPDATE cloud SET base=?,pending=NULL,stamp=?', [
          jsonEncode(base),
          DateTime.now().toIso8601String(),
        ]);
        return true;
      });
      if (done) {
        return (batch['local']['inventory'] as Map).keys
            .where((k) => !remote['inventory'].containsKey(k))
            .length;
      }
    }
    throw StateError('Busy');
  }
}
