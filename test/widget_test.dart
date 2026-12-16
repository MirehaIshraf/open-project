import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_project/main.dart';
import 'package:open_project/model.dart';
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
  MemoryStore(super.root);
  @override
  Future<void> write(String json) async {}
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('bucket_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('orbs survive a restart', () async {
    final store = BucketStore(dir);
    await store.load();
    store.put(orb('a', title: 'Learn piano'));
    store.put(orb('b'));
    store.finish(store.inBucket.last);
    await store.flushed();

    final again = BucketStore(dir);
    await again.load();
    expect(again.inBucket.single.title, 'Learn piano');
    expect(again.inSky.single.id, 'b');
  });

  test('an unreadable file is kept, not overwritten', () async {
    File('${dir.path}/bucket.json').writeAsStringSync('{oops');
    final store = BucketStore(dir);
    await store.load();
    store.put(orb('a'));
    await store.flushed();
    final kept = dir.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.broken'),
    );
    expect(kept.single.readAsStringSync(), '{oops');
  });

  test('deleting an orb deletes its files', () async {
    final store = BucketStore(dir);
    await store.load();
    final slot = store.newMediaPath('pdf');
    File(slot.path).writeAsStringSync('x');
    final o = orb('a').copyWith(
      attachments: [
        Attachment(kind: AttachmentKind.pdf, name: 'x.pdf', file: slot.file),
      ],
    );
    store.put(o);
    await store.delete(o);
    expect(File(slot.path).existsSync(), isFalse);
  });

  test('neglected orbs dim but never disappear', () {
    final now = DateTime.now();
    expect(orb('a', touched: now).glow(now), 1);
    final old = orb('a', touched: now.subtract(const Duration(days: 300)));
    expect(old.glow(now), 0.25);
  });

  for (final count in [1, 12, 80]) {
    test('$count orbs stay inside the bucket, even when tossed', () {
      final world = BucketWorld()
        ..layout(const Size(400, 850))
        ..sync([for (var i = 0; i < count; i++) orb('$i')], []);
      for (var i = 0; i < 900; i++) {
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

    // A single orb comes to rest on the floor of the bucket.
    final world = BucketWorld()..layout(const Size(400, 850));
    Offset? spot;
    for (var y = world.bottom - 10; y > world.top && spot == null; y -= 20) {
      for (var x = world.cx - 130; x < world.cx + 130; x += 20) {
        await tester.tapAt(Offset(x, y));
        await run(30);
        if (find.text('Save').evaluate().isNotEmpty) {
          spot = Offset(x, y);
          break;
        }
      }
    }
    expect(spot, isNotNull);
    await tester.tap(find.text('Save'));
    await run(40);

    final press = await tester.startGesture(spot!);
    await run(80);
    await press.up();
    expect(store.inSky, hasLength(1));
    await run(60);
    await tester.tap(find.text('Undo'));
    await run(10);
    expect(store.inBucket, hasLength(1));
  });
}
