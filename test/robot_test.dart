import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_project/ambience.dart';
import 'package:open_project/model.dart';
import 'package:open_project/robot.dart';
import 'package:open_project/world.dart';

const phone = Size(411, 914);
const laptop = Size(1920, 970);

Orb orb(String id, {String title = 'Learn piano'}) => Orb(
  id: id,
  title: title,
  kind: OrbKind.idea,
  createdAt: DateTime.now(),
  touchedAt: DateTime.now(),
);

/// A bucket with [count] settled balls under a quiet sky.
BucketWorld filled(int count, {Size size = phone, int seed = 1}) {
  final sky = Ambience(random: Random(seed))..setWeather(Weather.clear);
  final w = BucketWorld(ambience: sky, random: Random(seed))..layout(size);
  w.sync([for (var i = 0; i < count; i++) orb('$i')], const []);
  run(w, 4);
  return w;
}

/// Lets time pass, and checks on every frame that nothing got lost.
void run(BucketWorld w, double seconds, {bool Function()? until}) {
  for (var t = 0.0; t < seconds; t += 1 / 60) {
    if (until != null && until()) return;
    w.ambience.setWeather(Weather.clear);
    w.tick(1 / 60);
    for (final b in w.bodies) {
      expect(b.pos.isFinite, isTrue);
      final at = b.out ? b.pos : w.toScreen(b.pos);
      if (!b.held && !b.over) {
        expect(at.dx, inInclusiveRange(-60, w.size.width + 60));
      }
    }
    expect(w.robot.feet.isFinite, isTrue);
  }
}

/// Drags a ball over the rim and lets go of it there.
Body hurl(BucketWorld w, {Body? ball, bool? toLeft}) {
  final b = ball ?? w.bodies.firstWhere((b) => !b.out && !b.over);
  final s = toLeft ?? w.throwsLeft ? -1.0 : 1.0;
  w.grab(b);
  w.dragTarget = w.toScreen(Offset(w.cx, w.top - 110));
  run(w, 0.5);
  w.dragTarget = w.toScreen(Offset(w.cx + s * (w.topHalf + 70), w.top - 130));
  run(w, 0.16);
  w.letGo();
  return b;
}

extension on BucketWorld {
  bool get throwsLeft => robot.throws.isEven;
  bool get isTidy => bodies.every(
    (b) => !b.out && !b.held && !b.hidden && (!b.over || net > 0),
  );
}

void main() {
  for (final size in const [phone, laptop]) {
    final where = size == phone ? 'phone' : 'laptop';

    test('$where: a ball thrown out is brought back on foot', () {
      final w = filled(8, size: size);
      final b = hurl(w);
      run(w, 3, until: () => b.lost);
      expect(b.lost, isTrue, reason: 'it falls beside the bucket');
      run(w, 20, until: () => w.isTidy && w.robot.rescues == 1);
      expect(w.isTidy, isTrue);
      expect(w.robot.rescues, 1);
      expect(b.pos.dy, greaterThan(w.top - b.r));
    });

    test('$where: the second time it comes by plane', () {
      final w = filled(8, size: size);
      hurl(w);
      run(w, 30, until: () => w.robot.rescues == 1 && w.isTidy);
      run(w, 2);
      hurl(w);
      var flew = false;
      run(
        w,
        30,
        until: () {
          flew |= w.robot.plane != null;
          return flew && w.isTidy && w.robot.plane == null;
        },
      );
      expect(flew, isTrue);
      expect(w.isTidy, isTrue);
      expect(w.robot.rescues, 2);
    });

    test('$where: many at once come back through the cannon', () {
      for (final count in const [12, 100]) {
        final w = filled(count, size: size);
        for (final b in w.bodies.take(count ~/ 2)) {
          b
            ..out = true
            ..over = false
            ..arriving = false
            ..pos = Offset(30.0 + w.bodies.indexOf(b) * 5, w.ground - b.r)
            ..thrownAt = w.time;
        }
        var fired = false;
        run(
          w,
          40,
          until: () {
            fired |= w.robot.cannon != null;
            return fired && w.isTidy;
          },
        );
        expect(fired, isTrue);
        expect(w.isTidy, isTrue);
      }
    });

    test('$where: too many throws, and a net goes over the bucket', () {
      final w = filled(8, size: size);
      for (var i = 0; i < 12 && w.net == 0; i++) {
        hurl(w);
        run(w, 40, until: () => w.net == 1 || w.isTidy && w.robot.isFree);
        run(w, 3, until: () => w.net > 0);
      }
      run(w, 10, until: () => w.net == 1 && w.robot.look == Look.relieved);
      expect(w.net, 1);
      expect(w.robot.isOnNet, isTrue);

      // Nothing gets out any more.
      final b = w.bodies.first;
      w.grab(b);
      w.dragTarget = w.toScreen(Offset(w.cx, w.top - 200));
      run(w, 1.5);
      expect(b.pos.dy, greaterThan(w.top - 40));
      w.letGo();
      run(w, 1);

      // A new plan lands on the net, until the robot lets it in.
      w.sync([for (final b in w.bodies) b.orb, orb('new')], const []);
      final fresh = w.bodies.last;
      run(w, 2.2);
      expect(w.net, 1);
      expect(fresh.over, isTrue);
      expect(fresh.pos.dy, lessThan(w.top + 10));
      expect(w.robot.look, Look.tired);
      run(w, 20, until: () => w.net == 0);
      run(w, 2);
      expect(w.net, 0);
      expect(fresh.over, isFalse);
      expect(w.isTidy, isTrue);
    });

    test('$where: a world turned over is tidied up again', () {
      final w = filled(40, size: size);
      w.pull = const Offset(0, -1);
      run(w, 3);
      w.pull = const Offset(0, 1);
      run(w, 90, until: () => w.isTidy && w.robot.isFree);
      run(w, 2);
      expect(w.isTidy, isTrue);
    });
  }

  test('a quiet bucket loses the net again', () {
    final w = filled(5)..net = 1;
    run(w, 130, until: () => w.net == 0);
    expect(w.net, 0);
  });

  test('a ball can be taken out of its hands, or deleted there', () {
    for (final isDeleted in const [false, true]) {
      final w = filled(6);
      final b = hurl(w);
      run(w, 20, until: () => w.robot.carried == b);
      expect(w.robot.carried, b);
      if (isDeleted) {
        w.sync([
          for (final other in w.bodies)
            if (other != b) other.orb,
        ], const []);
      } else {
        w.grab(b);
        expect(w.robot.line, isNotNull);
        w.dragTarget = w.toScreen(Offset(w.cx, w.top - 60));
        run(w, 0.6);
        w.letGo();
      }
      run(w, 20, until: () => w.isTidy && w.robot.isFree);
      run(w, 3);
      expect(w.isTidy, isTrue);
      expect(w.bodies, hasLength(isDeleted ? 5 : 6));
    }
  });

  test('whatever happens, every ball ends up in the bucket', () {
    for (var seed = 0; seed < 30; seed++) {
      final random = Random(seed);
      final size = seed.isEven ? phone : laptop;
      final w = filled(1 + random.nextInt(60), size: size, seed: seed);
      var made = 0;
      for (var act = 0; act < 30; act++) {
        switch (random.nextInt(9)) {
          case 0:
            w.pull = Offset(random.nextDouble() * 2 - 1, -1);
          case 1:
            w.pull = const Offset(0, 1);
          case 2:
            w.toss(w.bodies.first.orb.id);
          case 3:
            w.sync([
              for (final b in w.bodies) b.orb,
              orb('new ${made++}'),
            ], const []);
          case 4 when w.bodies.length > 1:
            // Gone, wherever it is.
            final gone = w.bodies[random.nextInt(w.bodies.length)].orb;
            w.sync(
              [
                for (final b in w.bodies)
                  if (b.orb != gone) b.orb,
              ],
              [if (random.nextBool()) gone],
            );
          case 5:
            w.robot.poke();
          default:
            final b = w.bodies[random.nextInt(w.bodies.length)];
            if (b.hidden) break;
            w.grab(b);
            for (var i = 0; i < 4; i++) {
              w.dragTarget = Offset(
                random.nextDouble() * size.width,
                random.nextDouble() * w.ground,
              );
              run(w, 0.1 + random.nextDouble() * 0.4);
            }
            w.letGo();
        }
        run(w, random.nextDouble() * 4);
      }
      w.pull = const Offset(0, 1);
      run(w, 120, until: () => w.isTidy && w.robot.isFree && w.onNet.isEmpty);
      run(w, 3);
      expect(w.isTidy, isTrue, reason: 'seed $seed');
      for (final b in w.bodies) {
        expect(b.over && w.net == 0, isFalse, reason: 'seed $seed');
      }
    }
  });
}
