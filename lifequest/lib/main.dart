import 'package:flutter/services.dart'
    show Clipboard, ClipboardData;

import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'catalog.dart';
import 'progress.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'store.dart';
import 'reminders.dart';

part 'editor.dart';
part 'stats.dart';
part 'cloud.dart';
part 'arena.dart';
part 'social.dart';

const pine = Color(0xff123e37),
    mint = Color(0xffc4f586),
    paper = Color(0xfff6f6ee);
const avatars = [
  Icons.shield_moon,
  Icons.auto_awesome,
  Icons.forest,
  Icons.rocket_launch,
];
final db = Provider((ref) => Store());
final bells = Reminders();
final router = GoRouter(
  routes: [
    GoRoute(path: '/', builder: (_, s) => const Home()),
    GoRoute(path: '/quest', builder: (_, s) => Editor(s.extra as Quest?)),
  ],
);
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (endpoint.trim().isEmpty || publicKey.trim().isEmpty) {
    startupIssue =
        'Missing ${[if (endpoint.trim().isEmpty) "SUPABASE_URL", if (publicKey.trim().isEmpty) "SUPABASE_PUBLISHABLE_KEY"].join(" and ")}. Stop Flutter and run bash run-cloud.sh from the project folder.';
  } else if (!endpoint.trim().startsWith('https://') ||
      (Uri.tryParse(endpoint.trim())?.host ?? '').isEmpty) {
    startupIssue = 'Check SUPABASE_URL. Use the HTTPS project URL.';
  } else if (publicKey.trim().startsWith('sb_secret_')) {
    startupIssue =
        'Remove the secret key and use a publishable key. Rotate any exposed secret.';
  } else {
    try {
      client = (await sb.Supabase.initialize(
        url: endpoint.trim(),
        publishableKey: publicKey.trim(),
      )).client;
    } catch (error) {
      startupIssue =
          'Supabase startup failed (${error.runtimeType}). Check your project URL and key, then restart the app.';
      client = null;
    }
  }
  runApp(const ProviderScope(child: LifeQuest()));
}

class LifeQuest extends StatelessWidget {
  const LifeQuest({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'LifeQuest',
    debugShowCheckedModeBanner: false,
    routerConfig: router,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: pine, primary: pine),
      scaffoldBackgroundColor: paper,
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 54)),
      ),
    ),
  );
}

const heading = TextStyle(
  fontSize: 28,
  fontWeight: FontWeight.w800,
  color: pine,
  letterSpacing: -1,
);
void toast(BuildContext c, String s) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s)));

class Home extends ConsumerStatefulWidget {
  const Home({super.key});
  @override
  ConsumerState<Home> createState() => _Home();
}

class _Home extends ConsumerState<Home> {
  RowData? hero;
  late Progress stats;
  late Adventure game;
  List<Quest> quests = [];
  Map<int, String> states = {};
  bool loading = true;
  int tab = 0;
  DateTime date = DateTime.now();
  late final Timer timer;
  late final AppLifecycleListener listener;
  Future<void> queue = Future.value();
  Store get store => ref.read(db);
  @override
  void initState() {
    super.initState();
    refresh().then((_) {
      if (mounted) cloud.run(store, refresh);
    });
    timer = Timer.periodic(const Duration(seconds: 20), (tick) {
      if (tick.tick % 3 == 0) cloud.run(store, refresh);
      if (day(date) != day(DateTime.now())) refresh();
    });
    listener = AppLifecycleListener(
      onResume: () {
        refresh();
        cloud.run(store, refresh);
      },
    );
  }

  @override
  void dispose() {
    timer.cancel();
    listener.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (!mounted) return;
    final now = DateTime.now();
    final h = (await store.rows('SELECT * FROM hero')).firstOrNull;
    final list = await store.quests();
    final report = await store.progress(now);
    final latest = await store.adventure(now);
    final marks = await store.states(day(now));
    if (!mounted) return;
    setState(() {
      date = now;
      stats = report;
      game = latest;
      hero = h;
      quests = list;
      states = marks;
      loading = false;
    });
    if (h != null) {
      queue = queue.then((_) => bells.sync(list, marks)).catchError((Object e) {
        if (mounted && list.any((q) => q.minute != null)) {
          toast(
            context,
            'Could not refresh reminders. Check notification settings.',
          );
        }
      });
    }
  }

  Future<void> edit([Quest? q]) async {
    await context.push('/quest', extra: q);
    if (mounted) await refresh();
  }

  Future<void> mark(Quest q, String? state) async {
    final before = stats;
    final previous = game;
    await store.mark(q.id, day(date), state);
    await refresh();
    if (mounted && stats.xp > before.xp) {
      final gain = game.coins - previous.coins;
      toast(
        context,
        [
          if (stats.level > before.level) 'Level ${stats.level}!',
          '+20 XP',
          if (gain > 0) '+$gain coins',
          if (game.victories > previous.victories)
            'Boss defeated!'
          else if (previous.health > game.health)
            '−10 HP',
        ].join(' • '),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (hero == null) return Profile(saved: refresh);
    final today = quests.where((q) => q.due(date)).toList();
    final done = today.where((q) => states[q.id] == 'Done').length;
    final list = tab == 0 ? today : quests;
    return Scaffold(
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.wb_sunny_outlined),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            label: 'Quests',
          ),
          NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            label: 'Hero',
          ),
          NavigationDestination(icon: Icon(Icons.insights), label: 'Progress'),
          NavigationDestination(
            icon: Icon(Icons.castle_outlined),
            label: 'Arena',
          ),
        ],
      ),
      floatingActionButton: tab >= 2
          ? null
          : FloatingActionButton.extended(
              backgroundColor: pine,
              foregroundColor: Colors.white,
              onPressed: () => edit(),
              icon: const Icon(Icons.add),
              label: const Text('New quest'),
            ),
      body: SafeArea(
        child: tab == 4
            ? Arena(game, store, refresh)
            : tab == 3
            ? StatsView(stats)
            : tab == 2
            ? Profile(
                initial: hero,
                saved: () async {
                  await refresh();
                  if (mounted) setState(() => tab = 0);
                },
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 100),
                children: [
                  Row(
                    children: [
                      const Icon(Icons.explore, color: pine),
                      const Text(
                        '  LIFEQUEST',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                          color: pine,
                        ),
                      ),
                      const Spacer(),
                      Flexible(
                        flex: 3,
                        child: Text(
                          MaterialLocalizations.of(
                            context,
                          ).formatMediumDate(date),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Social',
                        icon: const Icon(Icons.groups_rounded, color: pine),
                        onPressed: () {
                          final source = store;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SocialPage(source, refresh),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Container(
                    decoration: BoxDecoration(
                      color: pine,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "LV ${stats.level}  ·  ${hero!['skill']}",
                                    style: const TextStyle(
                                      color: mint,
                                      letterSpacing: 2,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    hero!['name'],
                                    style: heading.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TweenAnimationBuilder<double>(
                              key: ValueKey(done),
                              tween: Tween(begin: 0.55, end: 1),
                              duration:
                                  game.calm ||
                                      MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 550),
                              curve: Curves.elasticOut,
                              builder: (_, scale, child) =>
                                  Transform.scale(scale: scale, child: child),
                              child: CircleAvatar(
                                radius: 33,
                                backgroundColor: mint,
                                child: Icon(
                                  game.equipped != null
                                      ? emblems[game.equipped]
                                      : avatars[hero!['avatar']],
                                  size: 35,
                                  color: pine,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        InkWell(
                          onTap: () => setState(() => tab = 4),
                          child: Row(
                            children: [
                              BossIcon(game, small: true),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${game.health == 0 ? "Victory" : "${game.health} HP"}  •  ${game.coins} coins',
                                  style: const TextStyle(color: mint),
                                ),
                              ),
                              const Icon(Icons.chevron_right, color: mint),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '$done of ${today.length} complete today',
                          style: const TextStyle(color: Colors.white),
                        ),
                        const SizedBox(height: 9),
                        LinearProgressIndicator(
                          value: today.isEmpty ? 0 : done / today.length,
                          color: mint,
                          backgroundColor: Colors.white24,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    tab == 0 ? 'Today’s quests' : 'All quests',
                    style: heading,
                  ),
                  const SizedBox(height: 12),
                  if (list.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Text(
                        'No quests here yet.\nTry “Read for 15 minutes” to start.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  for (final q in list)
                    Card(
                      color: Colors.white,
                      elevation: 0,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        onTap: () => edit(q),
                        leading: tab == 1
                            ? const Icon(Icons.flag_outlined)
                            : IconButton(
                                tooltip: states[q.id] == null
                                    ? 'Complete'
                                    : 'Undo',
                                onPressed: () => mark(
                                  q,
                                  states[q.id] == null ? 'Done' : null,
                                ),
                                icon: Icon(switch (states[q.id]) {
                                  'Done' => Icons.check_circle,
                                  'Skipped' => Icons.fast_forward,
                                  _ => Icons.circle_outlined,
                                }, color: pine),
                              ),
                        title: Text(
                          q.title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          [
                            if (states[q.id] != null) states[q.id]!,
                            if (q.mask == 0)
                              q.start
                            else if (q.mask == 127)
                              'Daily'
                            else
                              [
                                for (int i = 0; i < 7; i++)
                                  if (q.mask & (1 << i) != 0) days[i],
                              ].join(' '),
                            if (q.minute != null) clock(q.minute!),
                          ].join(' • '),
                        ),
                        trailing: tab == 0 && states[q.id] == null
                            ? TextButton(
                                onPressed: () => mark(q, 'Skipped'),
                                child: const Text('Skip'),
                              )
                            : const Icon(Icons.chevron_right),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
