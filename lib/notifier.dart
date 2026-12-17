import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'model.dart';
import 'posters.dart';

enum Repeat { never, daily, weekly }

/// Something the phone should show at [when].
class Alert {
  const Alert({
    required this.orb,
    required this.when,
    required this.isAlarm,
    this.quote,
    this.repeat = Repeat.never,
  });

  final Orb orb;
  final DateTime when;
  final bool isAlarm;
  final String? quote;
  final Repeat repeat;
}

/// Works out every alarm, plus one surprise quote a day for two weeks.
List<Alert> planAlerts(List<Orb> orbs, DateTime now) {
  final alerts = <Alert>[];
  for (final o in orbs) {
    final r = o.reminder;
    if (r == null) continue;
    final quote = o.quotes.isEmpty ? null : o.quotes[now.day % o.quotes.length];
    final once = !r.repeats || r.days.length == 7;
    final rules = once
        ? [r]
        : [
            for (final d in r.days)
              Reminder(hour: r.hour, minute: r.minute, days: {d}),
          ];
    for (final rule in rules) {
      final when = rule.nextAfter(now);
      if (when == null) continue;
      alerts.add(
        Alert(
          orb: o,
          when: when,
          isAlarm: true,
          quote: quote,
          repeat: !r.repeats
              ? Repeat.never
              : once
              ? Repeat.daily
              : Repeat.weekly,
        ),
      );
    }
  }

  final quotes = [
    for (final o in orbs)
      for (final q in o.quotes) ...[
        (o, q),
        if (o.isHeart) (o, q), // The heart speaks twice as often.
      ],
  ];
  if (quotes.isEmpty) return alerts;
  for (var i = 0; i < 14; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    // Seeded by the date, so rescheduling never moves a day's surprise.
    final random = Random(day.year * 10000 + day.month * 100 + day.day);
    final minutes = 10 * 60 + random.nextInt(10 * 60);
    final when = DateTime(day.year, day.month, day.day, 0, minutes);
    final (orb, quote) = quotes[random.nextInt(quotes.length)];
    if (!when.isAfter(now)) continue;
    alerts.add(Alert(orb: orb, when: when, isAlarm: false, quote: quote));
  }
  return alerts;
}

class Notifier {
  Notifier(this.store);

  final BucketStore store;
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _running = false;
  bool _dirty = false;
  Timer? _settle;

  /// What the phone already knows, by id, so only differences are sent. The
  /// time is when a one-time alert is over.
  Map<int, (String, DateTime?)>? _placed;

  /// The flashcard a tapped notification asks for.
  final tapped = ValueNotifier<({String orbId, String? quote})?>(null);

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> start() async {
    // A browser cannot ring once it is closed: that is the phone's part.
    if (kIsWeb) return;
    try {
      tz_data.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_bucket'),
        ),
        onDidReceiveNotificationResponse: (r) => _onTap(r.payload),
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _onTap(launch!.notificationResponse?.payload);
      }
      _ready = true;
      // Typing changes the store on every letter; wait for a pause.
      store.addListener(() => _syncIn(const Duration(milliseconds: 500)));
      // The opening moments belong to the bucket.
      _syncIn(const Duration(seconds: 2));
    } catch (e) {
      // The bucket must still open when notifications are unavailable.
      debugPrint('Notifications unavailable: $e');
    }
  }

  void _syncIn(Duration pause) {
    _settle?.cancel();
    _settle = Timer(pause, sync);
  }

  void _onTap(String? payload) {
    if (payload == null) return;
    final j = jsonDecode(payload) as Map<String, dynamic>;
    tapped.value = (orbId: j['id'] as String, quote: j['quote'] as String?);
  }

  /// Follows the phone when it travels.
  Future<void> _findZone() async {
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (e) {
      // Unknown zone name: times stay right, only clock changes could drift.
      debugPrint('Time zone not found: $e');
    }
  }

  /// Asks for what [orb] needs. Returns a warning when something is missing.
  Future<String?> askFor(Orb orb) async {
    if (kIsWeb) {
      return orb.reminder == null
          ? null
          : 'Kept. Alarms only ring in the phone app, not in a browser.';
    }
    final android = _android;
    if (!_ready || android == null) return null;
    if (orb.reminder == null && orb.quotes.isEmpty) return null;
    try {
      if (!(await android.requestNotificationsPermission() ?? false)) {
        return 'Turn on notifications for Bucket in your phone settings.';
      }
      if (orb.reminder != null &&
          !(await android.canScheduleExactNotifications() ?? false)) {
        await android.requestExactAlarmsPermission();
        final exact = await android.canScheduleExactNotifications() ?? false;
        await sync();
        if (!exact) return 'Alarms may ring late without that permission.';
      }
    } catch (e) {
      debugPrint('Permission request failed: $e');
    }
    return null;
  }

  /// Android refuses more than 500 alarms from one app.
  static const _most = 400;

  /// Brings the phone's schedule up to date. Calls during a run are folded into
  /// one more run.
  Future<void> sync() async {
    if (!_ready) return;
    _dirty = true;
    if (_running) return;
    _running = true;
    try {
      while (_dirty) {
        _dirty = false;
        await _findZone();
        final exact = await _android?.canScheduleExactNotifications() ?? false;
        final now = DateTime.now();
        final alerts = planAlerts(store.inBucket, now)
          ..sort((a, b) => a.when.compareTo(b.when));
        final wanted = {for (final a in alerts.take(_most)) _idOf(a): a};

        // The first time everything is sent again, since a forced stop makes
        // the phone forget. Nothing is taken away before that.
        final placed = _placed ??= await _waiting();
        for (final MapEntry(key: id, value: (_, over)) in [...placed.entries]) {
          if (wanted.containsKey(id)) continue;
          // One that has rung may still be on the screen: leave it there.
          if (over == null || over.isAfter(now)) await _plugin.cancel(id: id);
          placed.remove(id);
        }
        for (final MapEntry(key: id, value: a) in wanted.entries) {
          if (_dirty) break;
          final what =
              '$exact ${tz.local.name} ${a.when} ${a.repeat.name} '
              '${a.isAlarm} ${posterOf(a.orb).name} ${a.orb.title}\n${a.quote}';
          if (placed[id]?.$1 == what) continue;
          try {
            await _schedule(a, exact);
            placed[id] = (what, a.repeat == Repeat.never ? a.when : null);
          } catch (e) {
            // One that fails must not hold back the others.
            debugPrint('Could not schedule ${a.orb.title}: $e');
          }
        }
      }
    } catch (e) {
      debugPrint('Could not schedule: $e');
    } finally {
      _running = false;
    }
  }

  Future<Map<int, (String, DateTime?)>> _waiting() async {
    try {
      final waiting = await _plugin.pendingNotificationRequests();
      return {for (final p in waiting) p.id: ('', null)};
    } catch (e) {
      debugPrint('The old schedule cannot be read: $e');
      return {};
    }
  }

  static int _idOf(Alert a) {
    final key = a.isAlarm
        ? 'alarm ${a.orb.id} ${a.repeat == Repeat.weekly ? a.when.weekday : 0}'
        : 'quote ${a.when.month} ${a.when.day}';
    var h = 17;
    for (final c in key.codeUnits) {
      h = (h * 31 + c) & 0x3fffffff;
    }
    return h;
  }

  Future<void> _schedule(Alert a, bool exact) async {
    final details = a.isAlarm ? _alarm : await _quoteDetails(a);
    await _plugin.zonedSchedule(
      id: _idOf(a),
      scheduledDate: tz.TZDateTime.from(a.when, tz.local),
      title: a.isAlarm ? a.orb.title : 'From you, to you',
      body: a.quote ?? 'What is one tiny step?',
      payload: jsonEncode({'id': a.orb.id, 'quote': a.quote}),
      notificationDetails: NotificationDetails(android: details),
      androidScheduleMode: a.isAlarm && exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: switch (a.repeat) {
        Repeat.never => null,
        Repeat.daily => DateTimeComponents.time,
        Repeat.weekly => DateTimeComponents.dayOfWeekAndTime,
      },
    );
  }

  static final _alarm = AndroidNotificationDetails(
    'alarms',
    'Alarms',
    channelDescription: 'Alarms you set on your plans',
    importance: Importance.max,
    priority: Priority.max,
    category: AndroidNotificationCategory.alarm,
    audioAttributesUsage: AudioAttributesUsage.alarm,
    sound: const UriAndroidNotificationSound(
      'content://settings/system/alarm_alert',
    ),
    // FLAG_INSISTENT: keeps ringing until opened or swiped away.
    additionalFlags: Int32List.fromList([4]),
    timeoutAfter: 60000,
    color: const Color(0xFFEC7A5C),
  );

  /// Posters are drawn once per design and kept as files for Android.
  Future<String?> _posterFile(PosterArt art) async {
    try {
      final name = 'posters/v1-${art.name}.png';
      if (!await store.vault.has(name)) {
        final bytes = await renderPoster(art, const Size(900, 450));
        await store.vault.write(name, bytes);
      }
      return store.vault.pathOf(name);
    } catch (e) {
      debugPrint('No poster for the notification: $e');
      return null;
    }
  }

  Future<AndroidNotificationDetails> _quoteDetails(Alert a) async {
    final path = await _posterFile(posterOf(a.orb));
    final picture = path == null ? null : FilePathAndroidBitmap(path);
    final words = a.quote!;
    return AndroidNotificationDetails(
      'quotes',
      'Words from you',
      channelDescription: 'One of your own quotes, at a surprise time each day',
      color: const Color(0xFFEC7A5C),
      largeIcon: picture,
      // A picture leaves room for one line; longer words get the space.
      styleInformation: picture == null || words.length > 45
          ? BigTextStyleInformation(words)
          : BigPictureStyleInformation(
              picture,
              hideExpandedLargeIcon: true,
              contentTitle: words,
              summaryText: 'From you, to you',
            ),
    );
  }
}
