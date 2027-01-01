part of 'store.dart';

extension Economy on Store {
  Future<void> _createEconomy() async {
    await customStatement(
      'CREATE TABLE strikes(quest INTEGER,due TEXT,week TEXT,PRIMARY KEY(quest,due))',
    );
    await customStatement('CREATE INDEX by_week ON strikes(week)');
    await customStatement(
      'CREATE TABLE inventory(item TEXT PRIMARY KEY,cost INTEGER NOT NULL)',
    );
    await customStatement(
      'CREATE TABLE gear(id INTEGER PRIMARY KEY,equipped TEXT,calm INTEGER DEFAULT 0)',
    );
    await customStatement('INSERT INTO gear(id) VALUES(1)');
    await customStatement(
      "INSERT INTO strikes SELECT quest,due,date(due,'-6 days','weekday 1') FROM rewards",
    );
    // One immutable strike per occurrence. Grouping by week makes loot idempotent.
    await customStatement(
      '''CREATE VIEW wallet AS
 WITH weeks AS (SELECT week,count(*) AS hits FROM strikes GROUP BY week)
 SELECT coalesce(sum(hits),0)*$questCoins + count(CASE WHEN hits*$hitDamage >= $bossHealth THEN 1 END)*$victoryCoins -
 (SELECT coalesce(sum(cost),0) FROM inventory) AS balance,
 count(CASE WHEN hits*$hitDamage >= $bossHealth THEN 1 END) AS victories FROM weeks''',
    );
  }

  Future<Adventure> adventure(DateTime date) => transaction(() async {
    final week = day(
      DateTime(date.year, date.month, date.day - date.weekday + 1),
    );
    final r = await customSelect(
      'SELECT *, (SELECT count(*) FROM strikes WHERE week=?) AS hits FROM wallet CROSS JOIN gear',
      variables: [Variable(week)],
    ).getSingle();
    return Adventure(
      r.read<int>('balance'),
      r.read<int>('hits'),
      r.read<int>('victories'),
      week,
      {
        for (final item in await rows('SELECT item FROM inventory'))
          item['item'] as String,
      },
      r.readNullable<String>('equipped'),
      r.read<int>('calm') == 1,
    );
  });
  Future<bool> buy(String key) async {
    final item = catalog[key];
    if (item == null) return false;
    return await customUpdate(
          'INSERT OR IGNORE INTO inventory(item,cost) SELECT ?,? FROM wallet WHERE balance>=?',
          variables: [
            Variable(key),
            Variable(item.price),
            Variable(item.price),
          ],
        ) ==
        1;
  }

  Future<void> equip(String? key) => customStatement(
    'UPDATE gear SET equipped=? WHERE ? IS NULL OR EXISTS(SELECT 1 FROM inventory WHERE item=?)',
    [key, key, key],
  );
  Future<void> motion(bool calm) =>
      customStatement('UPDATE gear SET calm=?', [calm ? 1 : 0]);
}
