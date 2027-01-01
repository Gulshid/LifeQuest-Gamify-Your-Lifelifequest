part of 'main.dart';

class StatsView extends StatelessWidget {
  final Progress stats;
  const StatsView(this.stats, {super.key});
  @override
  Widget build(BuildContext context) {
    final peak = stats.week.values.reduce((a, b) => a > b ? a : b);
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: stats.history.length + 1,
      itemBuilder: (context, i) {
        if (i > 0) {
          final r = stats.history[i - 1];
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(r['title']),
            subtitle: Text("${r['skill']}  •  ${r['due']}"),
            trailing: Text(
              "+${r['points']} XP",
              style: const TextStyle(color: pine, fontWeight: FontWeight.bold),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Progress', style: heading),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: pine,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Level ${stats.level}',
                    style: heading.copyWith(color: mint),
                  ),
                  Text(
                    '${stats.xp} XP earned',
                    style: const TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 18),
                  LinearProgressIndicator(
                    value: stats.current / Progress.threshold,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(12),
                    color: mint,
                    backgroundColor: Colors.white24,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${Progress.threshold - stats.current} XP to level ${stats.level + 1}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text('Last 7 days', style: heading),
            Text(
              '${stats.weekly} XP  •  ${stats.weekly ~/ Progress.reward} quests completed',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (final e in stats.week.entries)
                  Expanded(
                    child: Column(
                      children: [
                        FittedBox(child: Text('${e.value}')),
                        Container(
                          height: 80,
                          width: 18,
                          alignment: Alignment.bottomCenter,
                          decoration: BoxDecoration(
                            color: Colors.black12,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Container(
                            height: peak == 0 ? 0 : 80 * e.value / peak,
                            decoration: BoxDecoration(
                              color: pine,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        FittedBox(
                          child: Text(days[DateTime.parse(e.key).weekday - 1]),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            const Text('Skill XP', style: heading),
            if (stats.xp == 0)
              const Text(
                'Finish a quest to earn 20 XP for your hero’s current skill.',
              ),
            for (final e in stats.totals.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.auto_awesome, color: pine),
                title: Text(e.key),
                trailing: Text('${e.value} XP'),
              ),
            const SizedBox(height: 16),
            const Text('Quest history', style: heading),
            if (stats.xp == 0) const Text('Completed quests will appear here.'),
          ],
        );
      },
    );
  }
}
