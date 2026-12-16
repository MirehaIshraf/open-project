import 'dart:math';

import 'package:flutter/widgets.dart';

import 'ambience.dart';
import 'model.dart';

class Body {
  Body(this.orb, this.pos, this.r);
  Orb orb;
  Offset pos;
  Offset vel = Offset.zero;
  double r;

  /// How flat the ball is right now, and along which direction.
  double squash = 0;
  Offset squashAxis = const Offset(0, 1);

  /// Keeps blinks and breathing out of step with the other balls.
  final double seed = Random().nextDouble() * 10;
}

/// A finished orb on its way from the bucket to its place in the sky.
class Flight {
  Flight(this.orb, this.from, this.r);
  final Orb orb;
  final Offset from;
  final double r;
  double t = 0;
}

class Meteor {
  Meteor(this.from, this.velocity, this.life, this.size, this.t);
  final Offset from;
  final Offset velocity;
  final double life;
  final double size;

  /// Seconds since it appeared; negative while it waits its turn.
  double t;
}

/// Circle physics inside a bucket shaped like an upside-down cut cone.
class BucketWorld extends ChangeNotifier {
  BucketWorld({Ambience? ambience}) : ambience = ambience ?? Ambience();

  final Ambience ambience;

  /// How far the bucket has slid or hopped, and how much it leans. The balls
  /// live in the bucket's own frame, so they feel every move it makes.
  Offset shift = Offset.zero;
  double lean = 0;
  Offset _shiftSpeed = Offset.zero;
  double _leanSpeed = 0;

  Size size = Size.zero;
  final List<Body> bodies = [];

  /// The same balls from left to right, so only neighbours are compared.
  final List<Body> _inOrder = [];
  double _widest = 0;

  /// The bucket's sides and floor, then the edges of the screen: a point on
  /// each, and the way it pushes.
  List<(Offset, Offset)> _walls = const [];
  final List<Flight> flights = [];
  List<Orb> stars = const [];
  final List<Meteor> meteors = [];
  double _nextMeteor = 1.2;
  double _nextShower = 22;

  /// Gravity direction, 1 = normal. Updated by the phone's tilt.
  Offset gravity = const Offset(0, 1);
  double time = 0;

  /// Faces turn to stay upright in the real world.
  double faceAngle = 0;

  /// Told about hard knocks, for a little vibration.
  void Function(double speed)? onKnock;

  Body? dragged;
  Offset dragTarget = Offset.zero;

  /// Orb picked by a shake.
  String? chosenId;

  final _random = Random();
  static const _step = 1 / 120;
  double _left = 0;

  double get cx => size.width / 2;
  double get top => size.height * 0.46;

  /// Above the buttons, and above the phone's own navigation bar.
  double get bottom =>
      (size.height - _inset - 174).clamp(size.height * 0.72, size.height * 0.8);
  double _inset = 0;
  double get topHalf => min(size.width * 0.40, 230);
  double get bottomHalf => topHalf * 0.68;

  Offset get _foot => Offset(cx, bottom + 26);

  Offset toScreen(Offset p) => _turn(p - _foot, lean) + _foot + shift;
  Offset toBucket(Offset p) => _turn(p - _foot - shift, -lean) + _foot;

  static Offset _turn(Offset p, double a) =>
      Offset(p.dx * cos(a) - p.dy * sin(a), p.dx * sin(a) + p.dy * cos(a));

  /// Pushes the bucket; upwards makes it hop.
  void jolt(Offset push) {
    _shiftSpeed = Offset(
      (_shiftSpeed.dx + push.dx).clamp(-900.0, 900.0),
      (_shiftSpeed.dy + min(0, push.dy)).clamp(-620.0, 900.0),
    );
    _leanSpeed = (_leanSpeed + push.dx * 0.004).clamp(-3.0, 3.0);
  }

  bool onBucket(Offset screen) {
    final p = toBucket(screen);
    return p.dy > top && p.dy < bottom + 26 && (p.dx - cx).abs() < topHalf;
  }

  /// [inset] is the height of the phone's navigation bar.
  void layout(Size s, {double inset = 0}) {
    if (s == size && inset == _inset) return;
    size = s;
    _inset = inset;
    _resize();
  }

  void sync(List<Orb> inBucket, List<Orb> inSky) {
    final live = {for (final o in inBucket) o.id: o};
    final done = {for (final o in inSky) o.id: o};
    bodies.removeWhere((b) {
      final now = live[b.orb.id];
      if (now != null) {
        b.orb = now;
        return false;
      }
      final star = done[b.orb.id];
      if (star != null) {
        flights.add(Flight(star, toScreen(b.pos), b.r));
        // The sky celebrates when it arrives.
        shower(9, after: 0.9);
      }
      if (identical(dragged, b)) dragged = null;
      return true;
    });
    flights.removeWhere((f) => !done.containsKey(f.orb.id));
    final known = {for (final b in bodies) b.orb.id};
    var drop = 0;
    for (final o in inBucket) {
      if (known.contains(o.id)) continue;
      final x = cx + (_random.nextDouble() - 0.5) * topHalf;
      bodies.add(Body(o, Offset(x, -50.0 - 70 * drop++), 30));
    }
    _inOrder
      ..clear()
      ..addAll(bodies);
    stars = inSky;
    _resize();
    notifyListeners();
  }

  /// Shrinks orbs as the bucket fills, so everything always fits.
  void _resize() {
    if (size == Size.zero) return;
    final slope = Offset(topHalf - bottomHalf, bottom - top);
    final d = slope / slope.distance;
    _walls = [
      (Offset(cx - topHalf, top), Offset(d.dy, -d.dx)),
      (Offset(cx + topHalf, top), Offset(-d.dy, -d.dx)),
      (Offset(cx, bottom), const Offset(0, -1)),
      // Held upside down, balls leave the bucket but never the screen.
      (const Offset(2, 0), const Offset(1, 0)),
      (Offset(size.width - 2, 0), const Offset(-1, 0)),
    ];
    if (bodies.isEmpty) return;
    final area = (topHalf + bottomHalf) * (bottom - top);
    final base = sqrt(area * 0.58 / (pi * bodies.length)).clamp(9.0, 60.0);
    for (final b in bodies) {
      b.r = base * (b.orb.attachments.isEmpty ? 0.9 : 1.05);
    }
    _widest = base * 1.05;
  }

  Body? hit(Offset screen) {
    final p = toBucket(screen);
    Body? best;
    var bestDistance = double.infinity;
    for (final b in bodies) {
      final d = (b.pos - p).distance;
      if (d < max(b.r, 24) && d < bestDistance) {
        best = b;
        bestDistance = d;
      }
    }
    return best;
  }

  Orb? hitStar(Offset p) {
    for (final s in stars) {
      if ((starPosition(s) - p).distance < 24) return s;
    }
    return null;
  }

  /// Stable for an orb, so a star never moves between launches.
  Offset starPosition(Orb o) {
    var h = 7;
    for (final c in o.id.codeUnits) {
      h = (h * 31 + c) & 0x3fffffff;
    }
    final u = (h % 997) / 997;
    final v = (h ~/ 997 % 991) / 991;
    return Offset(
      size.width * (0.08 + 0.84 * u),
      size.height * (0.16 + 0.13 * v),
    );
  }

  /// One falling star, from [at] or anywhere in the sky.
  void meteor({Offset? at, double after = 0}) {
    if (size == Size.zero || meteors.length > 40) return;
    final angle = 0.32 + _random.nextDouble() * 0.28;
    final speed = 260 + _random.nextDouble() * 320;
    final from =
        at ??
        Offset(
          size.width * (_random.nextDouble() * 1.1 - 0.25),
          size.height * _random.nextDouble() * 0.3,
        );
    meteors.add(
      Meteor(
        from,
        Offset(cos(angle), sin(angle)) * speed,
        0.7 + _random.nextDouble() * 0.7,
        0.8 + pow(_random.nextDouble(), 3) * 1.8,
        -after,
      ),
    );
  }

  void shower(int count, {double after = 0}) {
    for (var i = 0; i < count; i++) {
      meteor(after: after + _random.nextDouble() * 1.8);
    }
  }

  void toss(String id) {
    chosenId = id;
    jolt(Offset((_random.nextDouble() - 0.5) * 300, -430));
    for (final b in bodies) {
      b.vel += b.orb.id == id
          ? Offset((cx - b.pos.dx) * 1.5, -950)
          : Offset((_random.nextDouble() - 0.5) * 500, -280);
    }
  }

  void tick(double dt) {
    if (size == Size.zero) return;
    final frame = min(dt, 1 / 30);
    time += frame;
    ambience.tick(frame, gravity);
    if (gravity.distance > 0.3) {
      final target = atan2(-gravity.dx, gravity.dy);
      var turn = (target - faceAngle) % (2 * pi);
      if (turn > pi) turn -= 2 * pi;
      faceAngle += turn * min(1, frame * 7);
    }
    _left += frame;
    while (_left >= _step) {
      _left -= _step;
      _advance();
    }
    _nextMeteor -= frame;
    if (_nextMeteor < 0) {
      _nextMeteor = 1 + _random.nextDouble() * 2.6;
      if (ambience.weather != Weather.still) meteor();
    }
    _nextShower -= frame;
    if (_nextShower < 0) {
      _nextShower = 28 + _random.nextDouble() * 20;
      if (ambience.weather != Weather.still) shower(14);
    }
    for (final m in meteors) {
      m.t += frame;
    }
    meteors.removeWhere((m) => m.t > m.life);
    for (final b in bodies) {
      b.squash *= exp(-frame * 9);
    }
    for (final f in flights) {
      f.t += frame / 1.3;
    }
    flights.removeWhere((f) => f.t >= 1);
    notifyListeners();
  }

  /// A springy slide and lean, and a hop that lands. Returns its acceleration.
  Offset _moveBucket() {
    // A cyclone shoves the bucket around as well.
    final storm = ambience.blow * 0.5 * sin(time * 3.7) * sin(time * 1.3);
    final side = (gravity.dx + storm).clamp(-1.0, 1.0);
    final ax = (side * size.width * 0.07 - shift.dx) * 70 - _shiftSpeed.dx * 5;
    final flying = shift.dy < 0 || _shiftSpeed.dy < 0;
    final ay = flying ? 1900.0 : 0.0;
    _shiftSpeed += Offset(ax, ay) * _step;
    shift += _shiftSpeed * _step;
    final reach = size.width * 0.11;
    if (shift.dx.abs() > reach) {
      shift = Offset(shift.dx.clamp(-reach, reach), shift.dy);
      _shiftSpeed = Offset(-_shiftSpeed.dx * 0.4, _shiftSpeed.dy);
    }
    if (shift.dy > 0) {
      final landing = _shiftSpeed.dy;
      shift = Offset(shift.dx, 0);
      _shiftSpeed = Offset(_shiftSpeed.dx, landing > 90 ? -landing * 0.35 : 0);
      if (landing > 200) onKnock?.call(landing);
    }
    _leanSpeed += ((side * 0.1 - lean) * 85 - _leanSpeed * 4) * _step;
    lean = (lean + _leanSpeed * _step).clamp(-0.17, 0.17);
    return Offset(ax.clamp(-2600.0, 2600.0), ay);
  }

  @override
  void dispose() {
    ambience.dispose();
    super.dispose();
  }

  void _advance() {
    // Inside a moving bucket, everything is thrown the other way.
    // Sideways pull is softened, so it takes a real tilt to spill them.
    final side = gravity.dy > 0.3 ? 0.7 : 1.0;
    final pull =
        Offset(gravity.dx * side, gravity.dy) * 1500 - _moveBucket() * 0.45;
    for (final b in bodies) {
      if (identical(b, dragged)) {
        b.vel = (dragTarget - b.pos) * 14;
      } else {
        b.vel = (b.vel + pull * _step) * 0.997;
      }
      b.pos += b.vel * _step;
    }
    for (var pass = 0; pass < 5; pass++) {
      _sort();
      for (var i = 0; i < _inOrder.length; i++) {
        final a = _inOrder[i];
        final reach = a.r + _widest + 1;
        for (var j = i + 1; j < _inOrder.length; j++) {
          final b = _inOrder[j];
          if (b.pos.dx - a.pos.dx > reach) break;
          if ((b.pos.dy - a.pos.dy).abs() < reach) _collide(a, b);
        }
      }
      for (final b in bodies) {
        _contain(b);
      }
    }
  }

  /// Nearly sorted already, since balls hardly move between two steps.
  void _sort() {
    for (var i = 1; i < _inOrder.length; i++) {
      final b = _inOrder[i];
      final x = b.pos.dx;
      var j = i - 1;
      while (j >= 0 && _inOrder[j].pos.dx > x) {
        _inOrder[j + 1] = _inOrder[j];
        j--;
      }
      _inOrder[j + 1] = b;
    }
  }

  void _collide(Body a, Body b) {
    final delta = b.pos - a.pos;
    final reach = a.r + b.r;
    final d2 = delta.distanceSquared;
    if (d2 >= reach * reach) return;
    final d = sqrt(d2);
    final n = d < 0.001 ? const Offset(0, -1) : delta / d;
    final push = n * ((reach - d) / 2);
    a.pos -= push;
    b.pos += push;
    final rel = b.vel - a.vel;
    final speed = rel.dx * n.dx + rel.dy * n.dy;
    if (speed < 0) {
      final impulse = n * (speed * 0.5 * (speed < -60 ? 1.45 : 1));
      _knock(a, -speed, n);
      _knock(b, -speed, n);
      a.vel += impulse;
      b.vel -= impulse;
    }
  }

  void _contain(Body b) {
    for (final (point, normal) in _walls) {
      _plane(b, point, normal);
    }
    // Only a ceiling for balls going up; new ones fall in through it.
    if (b.vel.dy < 0 || gravity.dy < 0) {
      _plane(b, Offset(cx, size.height * 0.1), const Offset(0, 1));
    }
  }

  void _knock(Body b, double speed, Offset axis) {
    if (speed < 120) return;
    final squash = min(0.24, speed / 3200);
    if (squash > b.squash) {
      b.squash = squash;
      b.squashAxis = axis;
    }
    if (speed > 420) onKnock?.call(speed);
  }

  void _plane(Body b, Offset point, Offset n) {
    final depth =
        b.r - ((b.pos.dx - point.dx) * n.dx + (b.pos.dy - point.dy) * n.dy);
    if (depth <= 0) return;
    b.pos += n * depth;
    final speed = b.vel.dx * n.dx + b.vel.dy * n.dy;
    if (speed < 0) {
      b.vel -= n * (speed * (speed < -60 ? 1.4 : 1));
      _knock(b, -speed, n);
    }
    b.vel *= 0.995;
  }
}
