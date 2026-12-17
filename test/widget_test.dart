import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_project/alarm_sheet.dart';
import 'package:open_project/ambience.dart';
import 'package:open_project/bucket_view.dart';
import 'package:open_project/faces.dart';
import 'package:open_project/flash_card.dart';
import 'package:open_project/glow.dart';
import 'package:open_project/home.dart';
import 'package:open_project/list_page.dart';
import 'package:open_project/main.dart';
import 'package:open_project/model.dart';
import 'package:open_project/notifier.dart';
import 'package:open_project/orb_sheet.dart';
import 'package:open_project/pace.dart';
import 'package:open_project/posters.dart';
import 'package:open_project/quote_page.dart';
import 'package:open_project/sketch_page.dart';
import 'package:open_project/thoughts.dart';
import 'package:open_project/vault_io.dart';
import 'package:open_project/wonders.dart';
import 'package:open_project/world.dart';

Orb orb(String id, {String title = 'Orb', DateTime? touched}) => Orb(
  id: id,
  title: title,
  kind: OrbKind.idea,
  createdAt: DateTime.now(),
  touchedAt: touched ?? DateTime.now(),
);

/// Real file writes never finish under a widget test's fake clock.
class MemoryStore extends BucketStore {
  MemoryStore(Directory dir) : super(FolderVault(dir));
  @override
  Future<void> write(String json) async {}
}

/// A phone with slow or full storage.
class SlowStore extends BucketStore {
  SlowStore(Directory dir) : super(FolderVault(dir));
  final List<String> written = [];
  bool full = false;

  @override
  Future<void> write(String json) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    if (full) throw const FileSystemException('No space left');
    written.add(json);
  }
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('bucket_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('orbs survive a restart', () async {
    final store = BucketStore(FolderVault(dir));
    await store.load();
    store.put(orb('a', title: 'Learn piano'));
    store.put(orb('b'));
    store.finish(store.inBucket.last);
    await store.flushed();

    final again = BucketStore(FolderVault(dir));
    await again.load();
    expect(again.inBucket.single.title, 'Learn piano');
    expect(again.inSky.single.id, 'b');
  });

  test('an unreadable file is kept, not overwritten', () async {
    File('${dir.path}/bucket.json').writeAsStringSync('{oops');
    final store = BucketStore(FolderVault(dir));
    await store.load();
    store.put(orb('a'));
    await store.flushed();
    final kept = dir.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.broken'),
    );
    expect(kept.single.readAsStringSync(), '{oops');
  });

  test('a damaged file is brought back from the last good copy', () async {
    final first = BucketStore(FolderVault(dir));
    await first.load();
    first.put(orb('a', title: 'Learn piano'));
    await first.flushed();
    // Opening it again keeps a copy of what was read.
    await BucketStore(FolderVault(dir)).load();
    final file = File('${dir.path}/bucket.json');
    file.writeAsStringSync(file.readAsStringSync().substring(0, 40));

    final store = BucketStore(FolderVault(dir));
    await store.load();
    await store.flushed();
    expect(store.recovered, isTrue);
    expect(store.inBucket.single.title, 'Learn piano');

    final again = BucketStore(FolderVault(dir));
    await again.load();
    expect(again.recovered, isFalse);
    expect(again.inBucket.single.title, 'Learn piano');
  });

  test('one damaged plan does not take the others with it', () async {
    final first = BucketStore(FolderVault(dir));
    await first.load();
    first.put(orb('a', title: 'One'));
    first.put(orb('b', title: 'Two'));
    first.put(orb('c', title: 'Three'));
    await first.flushed();
    final file = File('${dir.path}/bucket.json');
    final damaged = file.readAsStringSync().replaceFirst('"Two"', '7');
    file.writeAsStringSync(damaged);

    final store = BucketStore(FolderVault(dir));
    await store.load();
    await store.flushed();
    expect(store.recovered, isTrue);
    expect([for (final o in store.inBucket) o.title], ['One', 'Three']);
    final kept = dir.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.broken'),
    );
    expect(kept.single.readAsStringSync(), damaged);
  });

  test(
    'fast typing never builds a queue, and the last letter is kept',
    () async {
      final store = SlowStore(dir);
      for (var i = 0; i < 200; i++) {
        store.put(orb('a', title: 'Letter $i'));
        if (i % 50 == 0) await Future<void>.delayed(Duration.zero);
      }
      await store.flushed();
      expect(store.written.length, lessThan(5));
      expect(store.written.last, contains('Letter 199'));
    },
  );

  test('a full phone loses no files, and saving is tried again', () async {
    final store = SlowStore(dir);
    await store.load();
    final pdf = File('${dir.path}/media/x.pdf')
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    final o = orb('a').copyWith(
      attachments: const [
        Attachment(kind: AttachmentKind.pdf, name: 'x.pdf', file: 'x.pdf'),
      ],
    );
    store.put(o);
    await store.flushed();
    store.full = true;
    await store.delete(o);
    expect(store.saveError, isNotNull);
    expect(pdf.existsSync(), isTrue);
    store
      ..full = false
      ..saveAgain();
    await store.flushed();
    expect(store.saveError, isNull);
    expect(store.written.last, '[]');
  });

  test('deleting an orb deletes its files', () async {
    final store = BucketStore(FolderVault(dir));
    await store.load();
    final pdf = File('${dir.path}/media/x.pdf')
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    final o = orb('a').copyWith(
      attachments: const [
        Attachment(kind: AttachmentKind.pdf, name: 'x.pdf', file: 'x.pdf'),
      ],
    );
    store.put(o);
    await store.delete(o);
    expect(pdf.existsSync(), isFalse);
  });

  test('neglected orbs dim but never disappear', () {
    final now = DateTime.now();
    expect(orb('a', touched: now).glow(now), 1);
    final old = orb('a', touched: now.subtract(const Duration(days: 300)));
    expect(old.glow(now), 0.25);
  });

  for (final count in [1, 12, 80, 300]) {
    test('$count orbs stay inside the bucket, even when tossed', () {
      final world = BucketWorld()
        ..layout(const Size(400, 850))
        ..sync([for (var i = 0; i < count; i++) orb('$i')], []);
      // What a hard tilt spills, the robot needs some time to bring back.
      for (var i = 0; i < 3000; i++) {
        if (i == 400) world.toss('0');
        if (i == 500) world.gravity = const Offset(1, 0.45);
        if (i == 700) world.gravity = const Offset(0, 1);
        world.tick(1 / 60);
      }
      for (final b in world.bodies) {
        expect(b.pos.dy, inInclusiveRange(world.top - b.r, world.bottom));
        expect((b.pos.dx - world.cx).abs(), lessThan(world.topHalf));
      }
    });
  }

  test('upside down, balls leave the bucket but come back', () {
    final world = BucketWorld()
      ..layout(const Size(400, 850))
      ..sync([for (var i = 0; i < 14; i++) orb('$i')], []);
    void run(int frames) {
      for (var i = 0; i < frames; i++) {
        world.tick(1 / 60);
      }
    }

    run(300);
    world.gravity = const Offset(0, -1);
    run(300);
    for (final b in world.bodies) {
      expect(b.pos.dy, inInclusiveRange(0, world.top));
      expect(b.pos.dx, inInclusiveRange(0, 400));
    }
    world.gravity = const Offset(0, 1);
    // Those that come down beside it are brought back by the robot.
    run(3600);
    for (final b in world.bodies) {
      expect(b.out, isFalse);
      expect(b.pos.dy, inInclusiveRange(world.top - b.r, world.bottom));
    }
  });

  test('only one orb is the heart', () {
    final store = MemoryStore(dir)
      ..put(orb('a').copyWith(isHeart: true))
      ..put(orb('b').copyWith(isHeart: true));
    expect([for (final o in store.inBucket) o.isHeart], [false, true]);
  });

  group('alerts', () {
    final now = DateTime(2026, 12, 16, 9, 30); // A Wednesday.

    test('a one-time alarm rings once, never in the past', () {
      Orb at(int hour) => orb('a').copyWith(
        reminder: () => Reminder(hour: hour, minute: 0, date: now),
      );
      final alert = planAlerts([at(10)], now).single;
      expect(alert.when, DateTime(2026, 12, 16, 10));
      expect(alert.repeat, Repeat.never);
      expect(planAlerts([at(9)], now), isEmpty);
    });

    test('chosen days repeat weekly, all days repeat daily', () {
      List<Alert> on(Set<int> days) => planAlerts([
        orb(
          'a',
        ).copyWith(reminder: () => Reminder(hour: 9, minute: 0, days: days)),
      ], now);
      final weekly = on({3, 5});
      expect(
        {for (final a in weekly) a.when},
        {DateTime(2026, 12, 23, 9), DateTime(2026, 12, 18, 9)},
      );
      expect(weekly.every((a) => a.repeat == Repeat.weekly), isTrue);
      final daily = on({1, 2, 3, 4, 5, 6, 7}).single;
      expect(daily.when, DateTime(2026, 12, 17, 9));
      expect(daily.repeat, Repeat.daily);
    });

    test('one quote a day in waking hours, at a time that stays put', () {
      final orbs = [
        orb('a').copyWith(quotes: ['Keep going', 'Breathe']),
      ];
      final plan = planAlerts(orbs, now);
      expect(plan, hasLength(14));
      for (final a in plan) {
        expect(a.when.hour, inInclusiveRange(10, 19));
      }
      final later = planAlerts(orbs, now.add(const Duration(minutes: 5)));
      expect([for (final a in later) a.when], [for (final a in plan) a.when]);
    });
  });

  test('quotes and alarms survive a restart', () async {
    final store = BucketStore(FolderVault(dir));
    await store.load();
    store.put(
      orb('a').copyWith(
        quotes: ['Go'],
        isHeart: true,
        poster: () => PosterArt.voyage,
        reminder: () => const Reminder(hour: 7, minute: 5, days: {1, 4}),
      ),
    );
    await store.flushed();
    final again = BucketStore(FolderVault(dir));
    await again.load();
    final o = again.inBucket.single;
    expect(o.quotes, ['Go']);
    expect(o.isHeart, isTrue);
    expect(o.poster, PosterArt.voyage);
    expect(o.reminder!.days, {1, 4});
    expect(o.reminder!.minute, 5);
  });

  testWidgets('add, open, then hold to finish and undo', (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryStore(dir);
    await tester.pumpWidget(BucketApp(store: store, useSensors: false));

    Future<void> run(int frames) async {
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    await tester.tap(find.byTooltip('Add to bucket'));
    await run(40);
    await tester.tap(find.text('Drop it in'));
    await run(2);
    expect(store.inBucket, isEmpty);
    await tester.enterText(find.byType(TextField).first, 'See the sea');
    await tester.tap(find.text('Drop it in'));
    await run(240);
    expect(store.inBucket.single.title, 'See the sea');
    expect(store.inBucket.single.poster, isNotNull);

    // A single orb comes to rest on the floor of the bucket.
    final world = BucketWorld()..layout(const Size(400, 850));
    Offset? spot;
    for (var y = world.bottom - 10; y > world.top && spot == null; y -= 20) {
      for (var x = world.cx - 130; x < world.cx + 130; x += 20) {
        await tester.tapAt(Offset(x, y));
        await run(30);
        if (find.text('I did it').evaluate().isNotEmpty) {
          spot = Offset(x, y);
          break;
        }
      }
    }
    expect(spot, isNotNull);
    // Changes are kept without saving.
    await tester.enterText(find.byType(TextField).first, 'Touch the sea');
    expect(store.inBucket.single.title, 'Touch the sea');
    await tester.tap(find.text('Random'));
    expect(store.inBucket.single.kind, OrbKind.random);
    final before = store.inBucket.single.poster;
    await tester.drag(
      find.byType(PageView),
      Offset(before == PosterArt.values.last ? 300 : -300, 0),
    );
    await run(40);
    expect(store.inBucket.single.poster, isNot(before));
    await tester.ensureVisible(find.text('Quote'));
    await tester.tap(find.text('Quote'));
    await run(40);
    await tester.enterText(find.byType(TextField).last, 'Go slowly');
    await run(2);
    await tester.tap(find.text('Keep it'));
    await run(40);
    expect(store.inBucket.single.quotes, ['Go slowly']);
    await tester.tap(find.text('Go slowly'));
    await run(40);
    await tester.enterText(find.byType(TextField).last, 'Go gently');
    await run(2);
    await tester.tap(find.text('Keep it'));
    await run(40);
    await tester.tapAt(const Offset(200, 10));
    await run(60);
    expect(store.inBucket.single.quotes, ['Go gently']);

    final press = await tester.startGesture(spot!);
    await run(80);
    await press.up();
    expect(store.inSky, hasLength(1));
    await run(60);
    await tester.tap(find.text('Undo'));
    await run(10);
    expect(store.inBucket, hasLength(1));
  });

  testWidgets('a laptop tilts, turns and leaves with mouse and keys', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryStore(dir)..put(orb('a', title: 'See the sea'));
    await tester.pumpWidget(BucketApp(store: store, useSensors: false));
    Future<void> run(int frames) async {
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    await run(200);
    final world = tester.widget<BucketView>(find.byType(BucketView)).world;
    Offset ball() => world.toScreen(world.bodies.single.pos);

    // The right button must never send a plan to the sky.
    final right = await tester.startGesture(
      ball(),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await run(90);
    await right.up();
    expect(store.inBucket, hasLength(1));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await run(40);
    expect(world.gravity.dx, greaterThan(0.6));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await run(60);
    expect(world.gravity.dx, closeTo(0, 0.05));

    // Pulled by its glass, away from the ball.
    final glass = Offset(
      ball().dx > world.cx ? world.cx - 70 : world.cx + 70,
      world.top + 45,
    );
    Future<double> pull() async {
      final hand = await tester.startGesture(
        glass,
        kind: PointerDeviceKind.mouse,
      );
      await hand.moveBy(const Offset(-40, 0));
      await hand.moveBy(const Offset(-80, 0));
      await run(40);
      final side = world.gravity.dx;
      await hand.up();
      await run(60);
      return side;
    }

    expect(await pull(), lessThan(-0.6));
    expect(world.gravity.dy, closeTo(1, 0.05));
    // Once a motion sensor speaks, only real tilting counts.
    world.pull = null;
    expect(await pull(), closeTo(0, 0.05));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await run(40);
    expect(world.gravity.dx, closeTo(0, 0.05));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await run(40);
    expect(find.byType(ListPage), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await run(40);
    expect(find.byType(ListPage), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await run(40);
    await tester.drag(find.byType(SketchPage), const Offset(90, 40));
    await run(2);
    // A drawing is not thrown away without asking.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await run(40);
    expect(find.text('Leave this sketch?'), findsOneWidget);
    await tester.tap(find.text('Leave'));
    await run(40);
    expect(find.byType(SketchPage), findsNothing);
  });

  test('one-tap alarms are always still to come', () {
    for (var hour = 0; hour < 24; hour++) {
      final now = DateTime(2026, 12, 31, hour, 30);
      final moments = quickMoments(now);
      for (final (label, r) in moments) {
        if (r.days.isNotEmpty) continue;
        final d = r.date!;
        final at = DateTime(d.year, d.month, d.day, r.hour, r.minute);
        expect(at.isAfter(now), isTrue, reason: '$label at $hour:30');
      }
      expect(moments.any((m) => m.$1 == 'Tonight'), hour < 20);
    }
  });

  test('the deck starts with the given card and repeats nothing', () {
    final store = MemoryStore(dir);
    final mine = orb('a').copyWith(quotes: ['One', 'Two']);
    store.put(mine);
    final deck = buildDeck(
      store,
      Random(1),
      first: CardData(orb: mine, words: 'One'),
    );
    expect(deck.first.words, 'One');
    expect(deck, hasLength(thoughts.length + 2));
    expect({for (final c in deck) c.words}, hasLength(deck.length));
  });

  testWidgets('plans have different faces', (tester) async {
    final seen = <String>{};
    await tester.runAsync(() async {
      for (var i = 0; i < 12; i++) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)..translate(40, 40);
        final id = '${1734300000000000 + i * 7919131}';
        paintFace(canvas, 40, id: id, mood: Mood.calm, blink: false);
        paintGaze(
          canvas,
          40,
          id: id,
          mood: Mood.calm,
          blink: false,
          gaze: Offset.zero,
        );
        final image = await recorder.endRecording().toImage(80, 80);
        final bytes = await image.toByteData();
        seen.add(bytes!.buffer.asUint8List().join(','));
      }
    });
    expect(seen, hasLength(12));
  });

  test('the bucket slides with a tilt, hops when shaken, and settles', () {
    final world = BucketWorld()..layout(const Size(400, 850));
    void run(int frames) {
      for (var i = 0; i < frames; i++) {
        world.tick(1 / 60);
      }
    }

    world.gravity = const Offset(0.7, 0.7);
    run(240);
    expect(world.shift.dx, greaterThan(10));
    expect(world.lean, greaterThan(0.04));
    const p = Offset(120, 500);
    expect((world.toBucket(world.toScreen(p)) - p).distance, lessThan(0.001));

    world.gravity = const Offset(0, 1);
    run(300);
    world.jolt(const Offset(0, -400));
    run(5);
    expect(world.shift.dy, lessThan(-5));
    run(400);
    expect(world.shift.distance, lessThan(1));
    expect(world.lean.abs(), lessThan(0.005));
  });

  test('weather keeps changing, and snow is rare', () {
    for (final (month, hour) in [(1, 23), (1, 12), (4, 12), (7, 23), (10, 9)]) {
      final sky = Ambience(clock: () => DateTime(2026, month, 3, hour));
      expect(sky.weather, isNot(Weather.cyclone));
      final spells = <Weather>[sky.weather];
      final seconds = <Weather, double>{};
      // Three hours of watching.
      for (var i = 0; i < 3 * 3600 * 10; i++) {
        sky.tick(1 / 10, const Offset(0, 1));
        seconds.update(sky.weather, (s) => s + 1 / 10, ifAbsent: () => 0);
        if (sky.weather != spells.last) spells.add(sky.weather);
        if (sky.weather == Weather.still || sky.weather == Weather.cyclone) {
          expect(sky.wonder, isNull);
        }
      }
      expect(spells.length, greaterThan(90));
      expect(
        spells,
        containsAll([
          Weather.wind,
          Weather.rain,
          Weather.thunder,
          Weather.cyclone,
        ]),
      );
      expect(spells.contains(Weather.still), hour == 23);
      expect(spells.contains(Weather.snow), month == 1);
      expect(seconds[Weather.snow] ?? 0, lessThan(3 * 3600 * 0.16));
    }
  });

  test('day and night come with the clock, and a slid sky returns to now', () {
    final sky = Ambience(clock: () => DateTime(2026, 4, 3, 12));
    void run(int frames) {
      for (var i = 0; i < frames; i++) {
        sky.tick(1 / 60, const Offset(0, 1));
      }
    }

    expect(sky.night, 0);
    sky.slide(11);
    run(1);
    expect(sky.night, 1);
    expect(sky.note.value, startsWith('Spring night'));
    sky.letGo();
    run(600);
    expect(sky.away, 0);
    expect(sky.night, 0);
  });

  test('every wonder gets its turn, at its own time of day', () {
    final seen = <Wonder>{};
    for (final hour in [12, 23]) {
      final sky = Ambience(clock: () => DateTime(2026, 4, 3, hour));
      for (var i = 0; i < 60 * 60 * 12; i++) {
        sky.tick(1 / 30, const Offset(0, 1));
        if (sky.wonder case final w?) {
          expect(w.fits(sky.night), isTrue);
          seen.add(w);
        }
      }
    }
    expect(seen, Wonder.values.toSet());
  });

  test('every wonder can be drawn from start to end', () {
    for (final hour in [12, 23]) {
      final sky = Ambience(clock: () => DateTime(2026, 4, 3, hour));
      sky.setWeather(Weather.cyclone);
      for (final amount in [0.0, 0.3, 1.0]) {
        sky.amount = amount;
        final recorder = ui.PictureRecorder();
        paintCyclone(Canvas(recorder), const Size(400, 850), sky, 3);
        recorder.endRecording().dispose();
      }
      for (final w in Wonder.values) {
        sky.startWonder(w);
        for (final t in [0.0, 0.02, 0.5, 0.98, 1.0]) {
          sky.wonderAge = w.seconds * t;
          final recorder = ui.PictureRecorder();
          paintWonder(Canvas(recorder), const Size(400, 850), sky, t * 20);
          recorder.endRecording().dispose();
        }
      }
    }
  });

  test('detail drops on a slow phone, and never flickers', () {
    final changes = <int>[];
    final pace = Pace(changes.add);
    void run(int frames, int micros) {
      for (var i = 0; i < frames; i++) {
        pace.add(micros);
      }
    }

    // A slow start and a single stumble are forgiven.
    run(60, 60000);
    run(2000, 8000);
    run(60, 30000);
    run(2000, 8000);
    expect(changes, isEmpty);
    run(200, 25000);
    expect(changes, [1]);
    run(200, 25000);
    expect(changes, [1, 0]);
    run(200, 25000);
    expect(changes, [1, 0]);
    // With plenty of time left it tries once more.
    run(90 * 31, 3000);
    expect(changes, [1, 0, 1]);
    run(200, 25000);
    run(90 * 80, 3000);
    expect(changes, [1, 0, 1, 0]);
  });

  test('only changed alarms are sent to the phone', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const alarms = MethodChannel('dexterous.com/flutter/local_notifications');
    const zone = MethodChannel('flutter_timezone');
    messenger.setMockMethodCallHandler(alarms, (call) async {
      final id = (call.arguments as Map?)?['id'];
      if (call.method == 'zonedSchedule') calls.add('set');
      if (call.method == 'cancel') calls.add('cancel ${id == 77 ? 77 : ''}');
      if (call.method.startsWith('cancelAll')) calls.add(call.method);
      return switch (call.method) {
        'initialize' || 'canScheduleExactNotifications' => true,
        'pendingNotificationRequests' => [
          {'id': 77, 'title': 'Old', 'body': '', 'payload': ''},
        ],
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(
      zone,
      (_) async => {'identifier': 'Asia/Dhaka'},
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(alarms, null);
      messenger.setMockMethodCallHandler(zone, null);
    });

    final store = MemoryStore(dir);
    final morning = orb('a').copyWith(
      reminder: () => const Reminder(hour: 8, minute: 0, days: {1, 2}),
    );
    store.put(morning);
    final notifier = Notifier(store);
    await notifier.start();
    await notifier.sync();
    // The old one goes, both weekdays are set.
    expect(calls, ['cancel 77', 'set', 'set']);
    calls.clear();
    await notifier.sync();
    expect(calls, isEmpty);
    store.put(
      morning.copyWith(
        reminder: () => const Reminder(hour: 8, minute: 0, days: {1, 2, 5}),
      ),
    );
    await notifier.sync();
    expect(calls, ['set']);
    calls.clear();
    store.put(morning.copyWith(reminder: () => null));
    await notifier.sync();
    expect(calls, ['cancel ', 'cancel ', 'cancel ']);
  });

  testWidgets('the bucket can be painted at every level of detail', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await Grain.load();
      await Glow.load();
      await PosterPrints.load();
    });
    final store = MemoryStore(dir);
    for (var i = 0; i < 12; i++) {
      store.put(orb('$i', title: 'Plan $i'));
    }
    for (var i = 0; i < 80; i++) {
      store.put(orb('star $i').copyWith(doneAt: DateTime.now()));
    }
    for (final weather in Weather.values) {
      final world = BucketWorld(
        ambience: Ambience(clock: () => DateTime(2026, 1, 3, 22)),
      )..ambience.setWeather(weather);
      await tester.pumpWidget(
        MaterialApp(
          home: BucketView(
            key: ValueKey(weather),
            store: store,
            world: world,
            onOpen: (_) {},
            onLaunch: (_) {},
          ),
        ),
      );
      for (var detail = 2; detail >= 0; detail--) {
        world.ambience.detail = detail;
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        }
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      world.dispose();
    }
  });

  for (final (size, scale) in const [
    (Size(320, 480), 2.0),
    (Size(360, 640), 1.0),
    (Size(360, 640), 2.0),
    (Size(673, 841), 1.3),
    (Size(1280, 800), 1.0),
  ]) {
    testWidgets('every screen fits ${size.width.toInt()} by '
        '${size.height.toInt()} with text at $scale', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      const bars = FakeViewPadding(top: 28, bottom: 48);
      tester.view.padding = bars;
      tester.view.viewPadding = bars;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final store = MemoryStore(dir);
      final mine = orb('a', title: 'A rather long plan about sailing').copyWith(
        note: 'A long note ' * 20,
        quotes: ['Go slowly, and then go a little slower than that', 'Yes'],
        reminder: () =>
            const Reminder(hour: 18, minute: 30, days: {1, 2, 3, 4, 6}),
      );
      store.put(mine);
      await tester.pumpWidget(BucketApp(store: store, useSensors: false));
      Future<void> run(int frames) async {
        for (var i = 0; i < frames; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }

      await run(20);
      final context = tester.element(find.byType(HomePage));
      final card = CardData(orb: mine, words: mine.quotes.first);
      for (final open in <void Function()>[
        () => showOrbSheet(context, store),
        () => showOrbSheet(context, store, orb: mine),
        () => showAlarmSheet(context, mine.reminder),
        () => showDeck(context, store, [card]),
        () => openQuotePage(context, words: mine.quotes.first),
        () => openSketchpad(context),
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ListPage(store: store, onOpen: (_) async {}),
          ),
        ),
      ]) {
        open();
        await run(45);
        tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.42);
        await run(10);
        tester.view.resetViewInsets();
        await run(10);
        Navigator.of(context).popUntil((r) => r.isFirst);
        await run(45);
      }
    });
  }
}
