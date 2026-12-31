import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;
import 'store.dart';

class Reminders {
  final plugin = FlutterLocalNotificationsPlugin();
  bool ready = false;
  Future<void> init() async {
    if (!ready) {
      zones.initializeTimeZones();
      await plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('ic_quest'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
          ),
        ),
      );
      ready = true;
    }
    tz.setLocalLocation(
      tz.getLocation(await FlutterTimezone.getLocalTimezone()),
    );
  }

  Future<bool> allowed({bool ask = false}) async {
    await init();
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return (await (ask
              ? android.requestNotificationsPermission()
              : android.areNotificationsEnabled())) ??
          false;
    }
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ask) {
      return await ios?.requestPermissions(alert: true, sound: true) ?? false;
    }
    return (await ios?.checkPermissions())?.isEnabled ?? false;
  }

  Future<void> sync(List<Quest> quests, Map<int, String> states) async {
    await init();
    await plugin.cancelAll();
    final active = quests.where((q) => q.minute != null).toList()
      ..sort((a, b) => a.minute!.compareTo(b.minute!));
    if (active.isEmpty || !await allowed()) return;
    final now = tz.TZDateTime.now(tz.local);
    int id = 0;
    for (int offset = 0; offset < 60; offset++) {
      for (final q in active) {
        final m = q.minute!;
        final at = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day + offset,
          m ~/ 60,
          m % 60,
        );
        if (!q.due(at) ||
            !at.isAfter(now) ||
            (offset == 0 && states.containsKey(q.id))) {
          continue;
        }
        await plugin.zonedSchedule(
          ++id,
          'Quest reminder',
          q.title,
          at,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'quests',
              'Quest reminders',
              importance: Importance.high,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
        if (id >= 60) return;
      }
    }
  }
}
