import 'store.dart';

class Progress {
  static const reward = 20, threshold = 100;
  final List<RowData> history;
  final Map<String, int> totals = {};
  final Map<String, int> week = {};
  int xp = 0;
  int get level => 1 + xp ~/ threshold;
  int get current => xp % threshold;
  int get weekly => week.values.fold(0, (a, b) => a + b);
  Progress(this.history, DateTime today) {
    for (int i = 6; i >= 0; i--) {
      week[day(DateTime(today.year, today.month, today.day - i))] = 0;
    }
    for (final row in history) {
      final int points = row['points'];
      xp += points;
      totals.update(row['skill'], (v) => v + points, ifAbsent: () => points);
      if (week.containsKey(row['due'])) {
        week.update(row['due'], (v) => v + points);
      }
    }
  }
}
