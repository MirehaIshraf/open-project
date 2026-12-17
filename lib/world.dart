import 'dart:math';

import 'package:flutter/widgets.dart';

import 'ambience.dart';
import 'model.dart';
import 'robot.dart';

class Body {
  Body(this.orb, this.pos, this.r);
  Orb orb;

  /// In the bucket's own frame, or on the screen when it is [out].
  Offset pos;
  Offset vel = Offset.zero;
  double r;

  /// How flat the ball is right now, and along which direction.
  double squash = 0;
  Offset squashAxis = const Offset(0, 1);

  /// Keeps blinks and breathing out of step with the other balls.
  final double seed = Random().nextDouble() * 10;

  /// Fallen beside the bucket, where only the ground holds it.
  bool out = false;

  /// Has been above the rim, so it may come down on either side.
  bool over = true;

  /// On its way in: nothing can make it miss the bucket.
  bool arriving = true;

  /// Thrown by the robot, who never misses.
  bool aimed = false;

  /// In the hands of the robot, which moves it.
  bool held = false;

  /// Inside the cannon.
  bool hidden = false;

  /// Drawn smaller while it is sucked into the cannon.
  double size = 1;

  /// How far it has rolled, as an angle.
  double spin = 0;

  /// When a finger last let go of it, in world time.
  double thrownAt = -100;

  /// Lying outside, for anybody to pick up.
  bool get lost => out && !held && !aimed;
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
  BucketWorld({Ambience? ambience, Random? random})
    : ambience = ambience ?? Ambience(),
      _random = random ?? Random();

  final Ambience ambience;

  /// How far the bucket has slid or hopped, and how much it leans. The balls
  /// live in the bucket's own frame, so they feel every move it makes.
  Offset shift = Offset.zero;
  double lean = 0;
  Offset _shiftSpeed = Offset.zero;
  double _leanSpeed = 0;

  Size size = Size.zero;
  final List<Body> bodies = [];

  /// The balls in the bucket from left to right, so only neighbours are
  /// compared.
  final List<Body> _inOrder = [];
  double _widest = 0;

  /// The bucket's sides and floor: a point on each, and the way it pushes.
  List<(Offset, Offset)> _walls = const [];
  final List<Flight> flights = [];
  List<Orb> stars = const [];
  final List<Meteor> meteors = [];
  double _nextMeteor = 1.2;
  double _nextShower = 22;

  /// Gravity direction, 1 = normal. Updated by the phone's tilt.
  Offset gravity = const Offset(0, 1);
  double time = 0;

  /// Where a mouse or the arrow keys want "down" to be. A computer cannot feel
  /// how it is held, so this takes the place of the tilt.
  Offset? pull;

  /// Faces turn to stay upright in the real world.
  double faceAngle = 0;

  /// Told about hard knocks, for a little vibration.
  void Function(double speed)? onKnock;

  Body? dragged;
  Offset dragTarget = Offset.zero;

  /// Orb picked by a shake.
  String? chosenId;

  final Random _random;
  static const _step = 1 / 120;

  /// Brings back whatever leaves the bucket, and has opinions about it.
  late final robot = Robot(this, _random);

  /// How much of the opening is under the net, from the left side on.
  double net = 0;

  /// The balls outside, kept in order like [_inOrder].
  final List<Body> _outside = [];
  double _left = 0;

  double get cx => size.width / 2;

  /// Higher up in a wide window, so a low one still holds a deep bucket.
  double get top =>
      size.height *
      (0.46 - 0.15 * (size.width / size.height - 1).clamp(0.0, 0.4));

  /// Above the buttons, and above the phone's own navigation bar. A wide bucket
  /// has a deeper foot.
  double get bottom => (size.height - _inset - 184 - max(0, topHalf - 170) / 4)
      .clamp(size.height * 0.72, size.height * 0.8);
  double _inset = 0;
  double get topHalf => min(size.width * 0.40, min(size.height * 0.235, 300));
  double get bottomHalf => topHalf * 0.68;

  Offset get _foot => Offset(cx, bottom + 26);

  /// Where fallen balls lie and the robot walks, just before the bucket.
  double get ground => bottom + 32 + topHalf * 0.132;

  /// Held more or less the right way up.
  bool get isUpright => gravity.dy > 0.25 && gravity.dx.abs() < 0.8;

  Offset toScreen(Offset p) => _turn(p - _foot, lean) + _foot + shift;
  Offset toBucket(Offset p) => _turn(p - _foot - shift, -lean) + _foot;

  /// Where a ball is on the screen.
  Offset placeOf(Body b) => b.out ? b.pos : toScreen(b.pos);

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
        flights.add(Flight(star, placeOf(b), b.r));
        // The sky celebrates when it arrives.
        shower(9, after: 0.9);
        robot.finished(star);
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
      final b = Body(o, Offset(x, -50.0 - 70 * drop++), 30);
      bodies.add(b);
      robot.arrived(b);
    }
    _group();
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
      if (b.hidden) continue;
      // Those outside lie in front of the glass, so they come first.
      if (best != null && best.out && !b.out) continue;
      final d = (b.pos - (b.out ? screen : p)).distance;
      if (d < max(b.r, 24) &&
          (d < bestDistance || (b.out && best != null && !best.out))) {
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
      if (b.out) continue;
      // Only a game: every one of them falls back in.
      b.arriving = true;
      b.vel += b.orb.id == id
          ? Offset((cx - b.pos.dx) * 1.5, -950)
          : Offset((_random.nextDouble() - 0.5) * 500, -280);
    }
  }

  void tick(double dt) {
    if (size == Size.zero) return;
    final frame = min(dt, 1 / 30);
    time += frame;
    if (pull case final pull?) {
      gravity = Offset.lerp(gravity, pull, min(1, frame * 7))!;
    }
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
    robot.tick(frame);
    notifyListeners();
  }

  void grab(Body b) {
    b
      ..held = false
      ..aimed = false
      ..arriving = false
      ..size = 1;
    dragged = b;
    robot.grabbed(b);
  }

  void letGo() {
    final b = dragged;
    if (b == null) return;
    dragged = null;
    b.thrownAt = time;
    robot.released(b);
  }

  void _group() {
    _inOrder.clear();
    _outside.clear();
    for (final b in bodies) {
      (b.out ? _outside : _inOrder).add(b);
    }
  }

  /// A ball changes between the bucket's frame and the screen's.
  void _move(Body b, {required bool out}) {
    if (out) {
      b
        ..pos = toScreen(b.pos)
        ..vel = _turn(b.vel, lean) + _shiftSpeed;
    } else {
      b
        ..pos = toBucket(b.pos)
        ..vel = _turn(b.vel - _shiftSpeed, -lean)
        ..spin = 0
        ..over = true;
    }
    b.out = out;
    _group();
  }

  /// Past this far from the middle, a ball comes down in front of the bucket.
  /// Beside it, a phone has no room for one.
  double _lip(double r) => min(topHalf, size.width / 2 - r - 8);

  void _cross(Body b) {
    if (b.out) {
      if (toBucket(b.pos).dy < top - b.r) _move(b, out: false);
      return;
    }
    // Under or on a net, a ball stays on its side of it.
    final netted = _isNetted(b.pos.dx);
    if (b.over &&
        !b.arriving &&
        b.vel.dy > 0 &&
        b.pos.dy > top - b.r &&
        (b.pos.dx - cx).abs() > _lip(b.r)) {
      _move(b, out: true);
    } else if (b.pos.dy < top - b.r * 0.2) {
      if (!netted && !b.over) {
        b.over = true;
        // Only knocked up by another ball, it falls back in.
        b.arriving =
            isUpright && !identical(b, dragged) && time - b.thrownAt > 3;
      }
    } else if (b.pos.dy > top && !(netted && b.over)) {
      b
        ..over = false
        ..aimed = false;
      if (b.pos.dy > top + b.r) b.arriving = false;
    }
  }

  static const _weight = 1500.0;

  /// Sends a ball from [from] in an arc that ends in the bucket.
  void lob(Body b, Offset from, {double extra = 0}) {
    final to = toScreen(Offset(cx, top));
    final peak = min(
      from.dy,
      max(size.height * 0.04 + b.r, to.dy - b.r * 1.5 - 46 - extra),
    );
    final up = sqrt(2 * (from.dy - peak) / _weight);
    final down = sqrt(2 * max(1, to.dy - peak) / _weight);
    b
      ..pos = from
      ..held = false
      ..hidden = false
      ..size = 1
      ..aimed = true
      ..arriving = true
      ..vel = Offset((to.dx - from.dx) / (up + down), -_weight * up);
    if (!b.out) {
      b.out = true;
      _group();
    }
  }

  /// Where a ball that was just let go will touch the ground, and when. Null
  /// if it stays in the bucket.
  ({double x, double after})? landing(Body b) {
    var p = placeOf(b);
    var v = b.vel;
    var isOut = b.out;
    final centre = toScreen(Offset(cx, top));
    final pull = Offset(gravity.dx * 0.7, gravity.dy) * _weight;
    for (var t = 0.0; t < 3; t += _step) {
      v = (v + pull * _step) * 0.997;
      p += v * _step;
      if (p.dx < b.r || p.dx > size.width - b.r) {
        p = Offset(p.dx.clamp(b.r, size.width - b.r), p.dy);
        v = Offset(isOut ? -v.dx * 0.4 : 0, v.dy);
      }
      if (!isOut && p.dy > centre.dy - b.r && v.dy > 0) {
        if ((p.dx - centre.dx).abs() < _lip(b.r)) return null;
        isOut = true;
      }
      if (isOut && p.dy < centre.dy - b.r) isOut = false;
      if (isOut && p.dy > ground - b.r) return (x: p.dx, after: t);
    }
    return null;
  }

  /// The net hangs through a little in the middle.
  double netAt(double x) {
    final across = ((x - cx) / topHalf).clamp(-1.0, 1.0);
    return top + 15 * (1 - across * across);
  }

  bool _isNetted(double x) =>
      net > 0 &&
      x < cx - topHalf + net * topHalf * 2 &&
      (x - cx).abs() < topHalf;

  /// Balls waiting on the net to be let in.
  Iterable<Body> get onNet sync* {
    if (net <= 0) return;
    for (final b in bodies) {
      if (!b.out && b.over && b.pos.dy > top - b.r * 4) yield b;
    }
  }

  /// A springy slide and lean, and a hop that lands. Returns its acceleration.
  Offset _moveBucket() {
    // A cyclone shoves the bucket around as well.
    final storm = ambience.blow * 0.5 * sin(time * 3.7) * sin(time * 1.3);
    final side = (gravity.dx + storm).clamp(-1.0, 1.0);
    final room = min(size.width, 640);
    final ax = (side * room * 0.07 - shift.dx) * 70 - _shiftSpeed.dx * 5;
    final flying = shift.dy < 0 || _shiftSpeed.dy < 0;
    final ay = flying ? 1900.0 : 0.0;
    _shiftSpeed += Offset(ax, ay) * _step;
    shift += _shiftSpeed * _step;
    final reach = room * 0.11;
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
    final outside = Offset(gravity.dx * side, gravity.dy) * _weight;
    final pull = outside - _moveBucket() * 0.45;
    for (final b in bodies) {
      if (b.held) continue;
      if (identical(b, dragged)) {
        final to = b.out ? dragTarget : toBucket(dragTarget);
        final speed = (to - b.pos) * 14;
        b.vel = speed * min(1, 3200 / max(1, speed.distance));
      } else if (b.aimed) {
        b.vel += const Offset(0, _weight * _step);
      } else {
        b.vel = (b.vel + (b.out ? outside : pull) * _step) * 0.997;
      }
      b.pos += b.vel * _step;
      _cross(b);
    }
    for (var pass = 0; pass < 5; pass++) {
      _bump(_inOrder);
      _bump(_outside);
      for (final b in bodies) {
        if (!b.held) _contain(b);
      }
    }
    for (final b in _outside) {
      if (b.held) continue;
      final rolling = b.pos.dy > ground - b.r - 3;
      b.spin += b.vel.dx * _step / b.r;
      // Comes to rest with its face up.
      if (rolling && b.vel.dx.abs() < 60) {
        b.spin = (b.spin + pi) % (2 * pi) - pi;
        b.spin *= 0.97;
      }
    }
  }

  void _bump(List<Body> balls) {
    if (balls.length < 2) return;
    _sort(balls);
    for (var i = 0; i < balls.length; i++) {
      final a = balls[i];
      if (a.aimed || a.held) continue;
      final reach = a.r + _widest + 1;
      for (var j = i + 1; j < balls.length; j++) {
        final b = balls[j];
        if (b.pos.dx - a.pos.dx > reach) break;
        if (b.aimed || b.held) continue;
        if ((b.pos.dy - a.pos.dy).abs() < reach) _collide(a, b);
      }
    }
  }

  /// Nearly sorted already, since balls hardly move between two steps.
  static void _sort(List<Body> balls) {
    for (var i = 1; i < balls.length; i++) {
      final b = balls[i];
      final x = b.pos.dx;
      var j = i - 1;
      while (j >= 0 && balls[j].pos.dx > x) {
        balls[j + 1] = balls[j];
        j--;
      }
      balls[j + 1] = b;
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
    if (b.out) {
      if (b.aimed) return;
      _plane(b, Offset(0, ground), const Offset(0, -1));
      _edges(b);
    } else {
      final above = b.pos.dy < top;
      if (!above || (b.arriving && !b.aimed)) {
        for (final (point, normal) in _walls) {
          _plane(b, point, normal);
        }
      } else if (!b.aimed && !identical(b, dragged)) {
        _rim(b, -1);
        _rim(b, 1);
      }
      _edges(b);
      if (_isNetted(b.pos.dx)) _onNet(b);
    }
    // Only a ceiling for balls going up; new ones fall in through it.
    if (!b.aimed && (b.vel.dy < 0 || gravity.dy < 0)) {
      _plane(b, Offset(cx, size.height * 0.1), const Offset(0, 1));
    }
  }

  /// Held upside down, balls leave the bucket but never the screen.
  void _edges(Body b) {
    final x = b.pos.dx;
    _plane(b, const Offset(2, 0), const Offset(1, 0));
    _plane(b, Offset(size.width - 2, 0), const Offset(-1, 0));
    // A throw drops down at the edge, and does not bounce back in.
    if (x != b.pos.dx && !b.out && b.over && !b.arriving) {
      b.vel = Offset(0, b.vel.dy);
    }
  }

  /// The edge of the bucket: a ball can bounce off it, in or out.
  void _rim(Body b, int side) {
    final d = b.pos - Offset(cx + side * topHalf, top);
    final far = d.distance;
    if (far >= b.r || far < 0.001) return;
    _plane(b, Offset(cx + side * topHalf, top), d / far);
  }

  /// Pushed up from below, the net gives a little. From above it is a bed.
  void _onNet(Body b) {
    final y = netAt(b.pos.dx);
    if (b.over) {
      b.aimed = false;
      final slope = -30 * (b.pos.dx - cx) / (topHalf * topHalf);
      final n = Offset(slope, -1);
      _plane(b, Offset(b.pos.dx, y + 4), n / n.distance);
    } else {
      final give = identical(b, dragged) ? 30.0 : 8.0;
      _plane(b, Offset(b.pos.dx, y - give), const Offset(0, 1));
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
