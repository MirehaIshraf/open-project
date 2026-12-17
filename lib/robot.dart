import 'dart:math';

import 'package:flutter/widgets.dart';

import 'model.dart';
import 'robot_words.dart';
import 'world.dart';

/// What its face says.
enum Look {
  neutral,
  annoyed,
  furious,
  happy,
  smug,
  relieved,
  tired,
  shocked,
  asleep,
  wary,
  dizzy,
  proud,
}

/// What it carries or stands beside.
enum Gear { none, glove, net, hammer, broom, can, paper, cup }

/// Dust, smoke and steam.
class Puff {
  Puff(this.at, this.speed, this.size, this.color);
  Offset at;
  Offset speed;
  final double size;
  final Color color;
  double age = 0;
  static const life = 0.7;
}

/// The one who has to pick up after you.
///
/// Every trick is a small script that runs a little further on each frame.
/// [_think] picks the next one: from the robot's temper, from what lies on
/// the ground, and sometimes from where a ball is going to land.
class Robot {
  Robot(this.w, this._random) : words = RobotWords(_random);

  final BucketWorld w;
  final Random _random;
  final RobotWords words;

  // What there is to draw.

  /// On the ground or on the net, and not in its plane.
  bool isHere = false;

  /// In the middle between its feet, and how high they are off the ground.
  double x = 0;
  double lift = 0;
  double _hop = 0;

  /// On the net; [x] is then counted from the middle of the bucket.
  bool isOnNet = false;

  /// Facing: 1 is right, and it passes 0 while turning around.
  double turn = 1;
  double _side = 1;

  double lean = 0;
  double _leanTo = 0;
  double crouch = 0;
  double _crouchTo = 0;

  /// Grows with every step.
  double stride = 0;
  bool isWalking = false;
  bool isSitting = false;

  /// Its hands, from the point between its feet, as if it faced right.
  Offset left = const Offset(-21, -32);
  Offset right = const Offset(21, -32);
  Offset? _leftTo;
  Offset? _rightTo;

  Look look = Look.neutral;

  /// Where the eyes look, up to 1 long.
  Offset eyes = Offset.zero;
  bool isBlinking = false;
  Gear gear = Gear.none;

  String? line;
  bool isCursing = false;
  double _lineLeft = 0;

  /// How long [line] has been there.
  double lineAge = 0;

  /// How fed up it is. Every throw adds one, and time heals slowly.
  double temper = 0;

  Offset? plane;

  /// Direction of the plane, as if it flew to the right.
  double planeTilt = 0;
  double planeSide = 1;
  final List<Body> towed = [];

  /// Between the wheels.
  Offset? cannon;
  double cannonSide = -1;
  double cannonTilt = -1;
  double recoil = 0;

  double? trampoline;
  double boing = 0;

  final List<Puff> puffs = [];

  /// Throws and rescues since the app was opened, and when the last ball
  /// flew, in world time.
  int throws = 0;
  int rescues = 0;
  double lastThrow = 0;

  /// Its size next to a phone or a big window. It is 100 of these tall.
  double get u {
    final short = w.size.shortestSide;
    return beside < 330
        ? (short * 0.0027).clamp(0.8, 1.5)
        : min(short * 0.0018, beside / 290).clamp(0.9, 2.2);
  }

  /// The room on each side of the bucket.
  double get beside => w.size.width / 2 - w.topHalf;

  /// Where the workshop stands, if there is room for one.
  double? get home => beside < 330
      ? null
      // A wide window leaves some air, a narrower one hides nothing.
      : w.cx + w.topHalf + min(beside * 0.56, beside - 142 * u);

  Offset get feet {
    final up = lift + (_hop > 0 ? sin((1 - _hop) * pi) * 18 * u : 0);
    return isOnNet
        ? w.toScreen(Offset(w.cx + x, netTop(w.cx + x) - up))
        : Offset(x, w.ground - up);
  }

  /// Nothing to bring back and nothing to fix.
  bool get isFree => _script == null || _rank < _busy;

  Body? get carried => _carried;

  // Its mind.

  Iterator<void>? _script;

  /// How much must happen before the present script is dropped.
  int _rank = 0;
  static const _busy = 9;

  double _dt = 0;
  double _stunned = 0;
  Look _lookBefore = Look.annoyed;
  double _quiet = 0;
  double _tempted = 0;
  double _nextVisit = 14;
  double _nextBlink = 2;
  double _sinceBonk = 9;
  double _sinceTug = 9;
  double _sincePoke = 9;
  bool _hasGreeted = false;
  bool _hasFlown = false;
  bool _hadNet = false;
  bool _wasUpright = true;

  /// The last balls fell because the world was turned over.
  bool _wasSpill = false;
  Orb? _praise;
  Body? _newcomer;
  final Set<Body> _known = {};
  final Map<String, int> _thrown = {};

  Body? _carried;
  Offset _hold = Offset.zero;
  Offset _holdAt = Offset.zero;

  /// What the eyes follow.
  Offset? Function()? _watched;

  double get _hurry => min(2.6, 1 + temper * 0.2);
  double get _pace => (190 * u + w.size.width * 0.1) * _hurry;

  List<Body> get _lost => [
    for (final b in w.bodies)
      if (b.lost && !identical(b, w.dragged)) b,
  ];

  bool _exists(Body b) => w.bodies.contains(b);
  bool _isLost(Body b) => b.lost && !identical(b, w.dragged) && _exists(b);
  bool _isIn(Body b) => !b.out && _exists(b);

  // What the world tells it.

  void arrived(Body b) {
    if (w.net > 0) _newcomer = b;
  }

  void finished(Orb o) => _praise = o;

  void grabbed(Body b) {
    towed.remove(b);
    if (!identical(_carried, b)) return;
    _carried = null;
    _run(_robbed(b));
  }

  /// Sometimes it already knows where this is going.
  void released(Body b) {
    if (temper < 1.6 || !_hasFlown || w.net > 0 || !w.isUpright) return;
    if (!isFree || _lost.length > 1 || _random.nextDouble() > 0.6) return;
    final spot = w.landing(b);
    if (spot != null && spot.after > 0.4) _run(_foresee(b, spot.x));
  }

  bool touches(Offset p) {
    if (plane case final plane?) return (p - plane).distance < 60 * u;
    if (!isHere) return false;
    final d = (p - feet) / u;
    return lean < -0.8
        ? d.dx.abs() < 70 && d.dy > -55 && d.dy < 8
        : d.dx.abs() < 30 && d.dy > -115 && d.dy < 8;
  }

  void poke() {
    if (_sincePoke < 0.4) return;
    _sincePoke = 0;
    if (look == Look.asleep) look = Look.shocked;
    say(words.poked());
    if (plane == null && lean > -0.3 && _stunned <= 0) _hop = 1;
  }

  // The frame.

  void tick(double dt) {
    _dt = dt;
    _count();
    temper = max(0, temper - dt * 0.03);
    _quiet += dt;
    _sinceBonk += dt;
    _sinceTug += dt;
    _sincePoke += dt;
    _stunned -= dt;
    _hop = max(0, _hop - dt * 3);
    boing *= exp(-dt * 5);
    recoil *= exp(-dt * 9);
    lineAge += dt;
    if (line != null && (_lineLeft -= dt) < 0) line = null;
    _nextBlink -= dt;
    isBlinking = _nextBlink < 0.12;
    if (_nextBlink < 0) _nextBlink = 1.5 + _random.nextDouble() * 4;

    final dragged = w.dragged;
    final isTempting =
        dragged != null && w.net == 0 && (dragged.out || dragged.over);
    _tempted = isTempting ? _tempted + dt : 0;

    final upright = w.isUpright;
    if (!upright && plane == null && cannon == null) {
      _wasSpill = true;
      if (_wasUpright && isHere) {
        look = Look.shocked;
        say(words.shaken());
      }
    } else if (_stunned <= 0) {
      if (look == Look.dizzy) look = _lookBefore;
      if (_script != null && _wish > _rank) _run(null);
      if (!(_script?.moveNext() ?? false)) {
        _script = null;
        _think();
      }
    }
    _wasUpright = upright;
    _bonk();
    _follow(dt);
  }

  /// How urgent the next thing is.
  int get _wish {
    if (_lost.isNotEmpty || w.net > 0 && (_newcomer != null || _isWaitedFor)) {
      return 3;
    }
    if (_tempted > 0.5 && temper > 0.8) return 2;
    return _praise != null ? 1 : 0;
  }

  bool get _isWaitedFor => w.onNet.any((b) => b.vel.distance < 200);

  void _run(Iterable<void>? script, {int rank = _busy}) {
    _script = script?.iterator;
    _rank = rank;
    isWalking = false;
    isSitting = false;
    trampoline = null;
    gear = Gear.none;
    _leftTo = _rightTo = null;
    _crouchTo = 0;
    _leanTo = 0;
    _watched = null;
    lift = 0;
  }

  /// New balls on the ground, and whose fault they are.
  void _count() {
    _known.removeWhere((b) => !b.out || !_exists(b));
    for (final b in w.bodies) {
      if (!b.lost || identical(b, w.dragged) || !_known.add(b)) continue;
      if (w.time - b.thrownAt < 3) {
        throws++;
        temper = min(9, temper + 1);
        lastThrow = w.time;
        _quiet = 0;
        _wasSpill = false;
        _thrown.update(b.orb.id, (n) => n + 1, ifAbsent: () => 1);
      } else {
        temper = min(9, temper + 0.15);
      }
    }
  }

  void _think() {
    // Whatever went wrong, no ball is ever left hanging in the air.
    for (final b in w.bodies) {
      if (b.held) {
        b
          ..held = false
          ..hidden = false
          ..size = 1;
      }
    }
    _carried = null;
    towed.clear();
    cannon = null;

    final lost = _lost;
    if (lost.isNotEmpty) {
      if (isOnNet) {
        _run(_jumpDown());
      } else if (lost.length >= 5) {
        _run(_fireCannon());
      } else if (temper < 1.6 || w.net > 0) {
        _run(_fetch(lost.first));
      } else {
        _run(_fly());
      }
    } else if (w.net > 0) {
      if (_newcomer != null || _isWaitedFor) {
        _run(_openNet());
      } else if (_quiet > 80) {
        _run(_openNet(isGlad: true));
      } else {
        _run(_rest(), rank: 2);
      }
    } else if (temper >= (_hadNet ? 3.2 : 4.4)) {
      _run(_spreadNet());
    } else if (_tempted > 0.5 && temper > 0.8) {
      _run(_warn(), rank: 2);
    } else if (_praise case final orb?) {
      _praise = null;
      _run(_applaud(orb), rank: 1);
    } else if (home != null) {
      _run(_potter(), rank: 0);
    } else if (isHere) {
      _run(_leave(), rank: 0);
    } else {
      _nextVisit -= _dt;
      if (_nextVisit < 0) {
        _nextVisit = 100 + _random.nextDouble() * 100;
        _run(_visit(), rank: 0);
      }
    }
  }

  // Small steps that scripts are made of.

  void say(String words, {bool curse = false}) {
    line = words;
    lineAge = 0;
    isCursing = curse;
    _lineLeft = curse ? 1.1 : 1.2 + words.length * 0.05;
  }

  Iterable<void> _wait(double seconds, {bool Function()? until}) sync* {
    for (var t = seconds; t > 0; t -= _dt) {
      if (until != null && until()) return;
      yield null;
    }
  }

  Iterable<void> _walk(
    double Function() to, {
    double? pace,
    bool Function()? until,
    bool backwards = false,
  }) sync* {
    final speed = pace ?? _pace;
    while (until == null || !until()) {
      final d = to() - x;
      final step = speed * _dt;
      if (d.abs() <= step + 1) {
        x += d;
        break;
      }
      _side = backwards ? -d.sign : d.sign;
      x += d.sign * step;
      stride += step / (20 * u);
      isWalking = true;
      if (speed > 520 && _random.nextDouble() < 0.4) _dust(feet, 1);
      yield null;
    }
    isWalking = false;
  }

  double get _offLeft => -50 * u;
  double get _offRight => w.size.width + 50 * u;

  /// Comes in from the side of the screen that is nearest to [to].
  void _appear(double to) {
    if (isHere) return;
    isHere = true;
    isOnNet = false;
    lift = 0;
    final fromLeft = to < w.size.width / 2;
    x = fromLeft ? _offLeft : _offRight;
    _side = turn = fromLeft ? 1 : -1;
  }

  Iterable<void> _leave({double? pace}) sync* {
    if (home != null) return;
    final out = x < w.cx ? _offLeft : _offRight;
    yield* _walk(() => out, pace: pace);
    isHere = false;
  }

  void _hands(Offset? leftTo, [Offset? rightTo]) {
    _leftTo = leftTo;
    _rightTo = rightTo ?? leftTo;
  }

  static const _pushing = Offset(27, -40);

  void _dust(Offset at, int count, {Color? color, double size = 7}) {
    for (var i = 0; i < count && puffs.length < 60; i++) {
      puffs.add(
        Puff(
          at + Offset(_random.nextDouble() * 10 - 5, -3),
          Offset(
            _random.nextDouble() * 80 - 40,
            -20 - _random.nextDouble() * 50,
          ),
          size * u * (0.6 + _random.nextDouble()),
          color ?? const Color(0xFFF2E8D5),
        ),
      );
    }
  }

  void _steam() {
    for (final side in const [-1, 1]) {
      _dust(feet + Offset(side * 26 * u, -86 * u), 4, size: 6);
    }
  }

  void _take(Body b) {
    b
      ..held = true
      ..vel = Offset.zero;
    _carried = b;
    _isRaised = false;
    _holdAt = _hold = b.pos - feet;
  }

  /// Both arms up, with the ball on top.
  void _raise() => _isRaised = true;
  bool _isRaised = false;

  void _throw() {
    final b = _carried;
    if (b == null) return;
    _carried = null;
    w.lob(b, b.pos);
    _hands(const Offset(-14, -112), const Offset(26, -114));
  }

  /// Follows a thrown ball with its eyes until it is in.
  Iterable<void> _watch(Body b) sync* {
    _watched = () => w.placeOf(b);
    yield* _wait(2.4, until: () => !b.aimed || !_exists(b));
  }

  Iterable<void> _cheer() sync* {
    look = Look.happy;
    say(words.yes(rescues));
    _hands(const Offset(-24, -112), const Offset(24, -112));
    for (var hop = 0; hop < 2; hop++) {
      for (var t = 0.0; t < 1; t += _dt * 3.6) {
        lift = sin(t * pi) * 26 * u;
        yield null;
      }
      lift = 0;
      _dust(feet, 2);
    }
    _hands(null);
    yield* _wait(0.5);
  }

  // The tricks.

  /// On foot, with a lot to say about it.
  Iterable<void> _fetch(Body b) sync* {
    final isSpill = _wasSpill;
    if (isSpill) {
      // Let them all come down first.
      yield* _wait(0.8);
      if (_lost.length >= 5 || !_isLost(b)) return;
    }
    look = Look.annoyed;
    _appear(b.pos.dx);
    if (isSpill) {
      say(words.spilled(_lost.length));
    } else {
      say(words.curse(), curse: true);
    }
    _watched = () => b.pos;
    double beside() {
      // Never between the ball and the edge of the screen.
      final reach = b.r * 0.75 + 17 * u;
      final edge = 30 * u;
      final fromLeft =
          b.pos.dx - reach >= edge &&
          (b.pos.dx + reach > w.size.width - edge || x < b.pos.dx);
      return b.pos.dx + (fromLeft ? -reach : reach);
    }

    for (var t = 0.0; t < 8; t += _dt) {
      yield* _walk(beside, until: () => !_isLost(b));
      if (!_isLost(b)) break;
      if (b.pos.dy > w.ground - b.r - 6 && b.vel.distance < 120) break;
      yield null;
    }
    if (_isLost(b)) {
      _side = b.pos.dx < x ? -1 : 1;
      _crouchTo = 1;
      final reach = (b.pos - feet) / u;
      _hands(
        Offset(reach.dx.abs() - b.r / u * 0.5, reach.dy + 6),
        Offset(reach.dx.abs() + b.r / u * 0.3, reach.dy + 10),
      );
      yield* _wait(0.24 / _hurry, until: () => !_isLost(b));
    }
    if (!_isLost(b)) {
      yield* _letThem(b);
      return;
    }
    _take(b);
    _crouchTo = 0;
    _raise();
    if (isSpill) {
      yield* _wait(0.45);
    } else {
      say(
        words.about(b.orb, _thrown[b.orb.id] ?? 1, w.ambience, DateTime.now()),
      );
      yield* _wait(1.7 / _hurry);
    }
    if (_carried == null) return;
    _side = w.cx < x ? -1 : 1;
    _watched = () => w.toScreen(Offset(w.cx, w.top));
    _crouchTo = 1;
    yield* _wait(0.2);
    _crouchTo = 0;
    _throw();
    yield* _watch(b);
    if (_isIn(b)) {
      rescues++;
      yield* _cheer();
    }
  }

  /// The ball it came for is in your hand. It waits what you do.
  Iterable<void> _letThem(Body b) sync* {
    look = Look.wary;
    _hands(null);
    _crouchTo = 0;
    _watched = () => w.placeOf(b);
    yield* _wait(4, until: () => !identical(w.dragged, b));
    yield* _wait(1.2, until: () => b.lost);
    if (!_isIn(b)) return;
    look = Look.shocked;
    yield* _wait(0.5);
    look = Look.smug;
    temper = max(0, temper - 1);
    say(words.thanks());
    yield* _wait(1.6);
  }

  Iterable<void> _robbed(Body b) sync* {
    look = Look.shocked;
    say(words.robbed());
    _watched = () => w.placeOf(b);
    _hands(const Offset(14, -84), const Offset(30, -90));
    _hop = 1;
    yield* _wait(1.1);
    look = Look.furious;
    yield* _letThem(b);
  }

  /// An old plane and a very bad mood.
  Iterable<void> _fly() sync* {
    final home = this.home;
    if (!_hasFlown || (temper < 3 && _random.nextDouble() < 0.3)) {
      // A long look at you first.
      _hasFlown = true;
      _appear(_lost.firstOrNull?.pos.dx ?? 0);
      look = Look.furious;
      final stop = x < w.cx ? 34 * u : w.size.width - 34 * u;
      yield* _walk(() => home ?? stop);
      eyes = Offset.zero;
      say(words.again());
      yield* _wait(1);
      _steam();
      yield* _wait(0.2);
      yield* _leave(pace: _pace * 1.5);
    }
    _hands(null);
    isHere = false;
    final wide = w.size.width, edge = 120 * u;
    var isFirst = true;
    while (_lost.isNotEmpty && w.isUpright) {
      final rush = min(3.2, 1 + max(0.0, temper - 1.5) * 0.4);
      final speed = (330 * u + wide * 0.3) * rush;
      // From the workshop it always starts and lands to the right.
      final dir = home != null || _random.nextBool() ? -1.0 : 1.0;
      look = Look.furious;
      if (home != null) {
        planeSide = 1;
        if (isFirst) {
          plane = Offset(home, w.ground - 30 * u);
          planeTilt = 0;
        }
        yield* _glide([
          Offset((home + wide) / 2, w.ground - 60 * u),
          Offset(wide + edge, w.ground - 170 * u),
        ], speed);
      }
      planeSide = dir;
      planeTilt = 0.3;
      plane = Offset(dir > 0 ? -edge : wide + edge, w.ground - 190 * u);
      if (isFirst) say(words.flying(temper));
      isFirst = false;

      final wanted = _lost.take(8).toList()
        ..sort((a, b) => ((a.pos.dx - b.pos.dx) * dir).sign.toInt());
      yield* _glide(
        [
          for (final b in wanted) Offset(b.pos.dx, w.ground - b.r * 2 - 44 * u),
          Offset(dir > 0 ? wide + edge : -edge, w.ground - 250 * u),
        ],
        speed,
        () {
          for (final b in _lost) {
            if (towed.length < 8 &&
                (b.pos.dx - plane!.dx).abs() < 18 * u + speed * _dt) {
              b.held = true;
              towed.add(b);
            }
          }
        },
      );
      if (towed.isEmpty) continue;
      yield* _wait(0.16);

      // Back again, high over the bucket.
      planeSide = -dir;
      planeTilt = 0;
      final big = towed.fold(0.0, (r, b) => max(r, b.r));
      final height = max(
        64 * u,
        w.toScreen(Offset(w.cx, w.top)).dy - big * 2 - 84 * u,
      );
      plane = Offset(plane!.dx, height - 30 * u);
      var next = 0.0;
      final dropped = <Body>[];
      void drop() {
        final b = towed.removeAt(0);
        w.lob(b, b.pos);
        dropped.add(b);
      }

      yield* _glide(
        [
          Offset(w.cx + dir * 150 * u, height),
          Offset(w.cx - dir * 40 * u, height),
          Offset(w.cx - dir * 150 * u, height - 30 * u),
        ],
        speed,
        () {
          next -= _dt;
          if ((plane!.dx - w.cx) * dir < 46 * u &&
              next <= 0 &&
              towed.isNotEmpty) {
            next = 0.07;
            drop();
          }
        },
      );
      while (towed.isNotEmpty) {
        drop();
      }
      rescues += dropped.length;
      look = Look.happy;
      say(words.yes(rescues));
      if (rush < 2) {
        // A victory loop, downwards if there is no sky left above.
        final from = plane!;
        final r = 62 * u;
        final up = from.dy > 2 * r + 50 * u ? 1 : -1;
        yield* _glide([
          for (var i = 1; i <= 8; i++)
            from +
                Offset(
                  -dir * (r * sin(i * pi / 4) + i * 5 * u),
                  up * (r * cos(i * pi / 4) - r),
                ),
        ], speed);
      }
      if (home != null && _lost.isEmpty) {
        yield* _glide([
          Offset((plane!.dx + home) / 2, w.ground - 130 * u),
          Offset(home, w.ground - 30 * u),
        ], speed * 0.8);
        _dust(Offset(home, w.ground), 8);
      } else {
        yield* _glide([
          Offset(dir > 0 ? -edge : wide + edge, height - 60 * u),
        ], speed);
        yield* _wait(0.25);
      }
    }
    plane = null;
    planeTilt = 0;
    if (home != null) {
      isHere = true;
      x = home;
    }
  }

  /// Flies a smooth curve through [via].
  Iterable<void> _glide(
    List<Offset> via,
    double speed, [
    void Function()? each,
  ]) sync* {
    final points = [plane!, ...via];
    var t = 0.0;
    for (var i = 0; i + 1 < points.length; i++) {
      final a = points[max(0, i - 1)], b = points[i], c = points[i + 1];
      final d = points[min(points.length - 1, i + 2)];
      final long = max(1.0, (c - b).distance);
      while ((t += speed * _dt / long) < 1) {
        final at =
            (b * 2 +
                (c - a) * t +
                (a * 2 - b * 5 + c * 4 - d) * (t * t) +
                (b * 3 - a - c * 3 + d) * (t * t * t)) /
            2;
        final move = at - plane!;
        plane = at;
        if (move.distance > 0.01) {
          final to = atan2(move.dy, move.dx * planeSide);
          final by = (to - planeTilt + pi) % (2 * pi) - pi;
          planeTilt += by * min(1, _dt * 14);
        }
        if (temper > 3 && _random.nextDouble() < 0.5) {
          _dust(
            at - Offset(planeSide * 50 * u, 0),
            1,
            color: const Color(0xFF8A86A6),
          );
        }
        each?.call();
        yield null;
      }
      t = (t - 1) * 0.5;
    }
    plane = points.last;
  }

  /// Too many to carry: in one end, out of the other.
  Iterable<void> _fireCannon() sync* {
    final count = _lost.length;
    final home = this.home;
    final isRight = home != null || x > w.cx;
    final s = isRight ? 1.0 : -1.0;
    final away = isRight ? w.size.width + 110 * u : -110 * u;
    // Out of the workshop, or from behind the edge of the screen.
    if (isHere) yield* _walk(() => home ?? away, pace: _pace * 1.4);
    isHere = true;
    if (home == null) x = away;
    look = Look.furious;
    say(_wasSpill ? words.spilled(count) : words.many(count));
    cannonSide = -s;
    cannonTilt = -0.9;
    final park = home == null
        ? (isRight ? w.size.width - 56 * u : 56 * u)
        : w.cx + w.topHalf + 130 * u;
    _hands(_pushing);
    Offset place() => Offset(x - s * 48 * u, w.ground);
    if (home != null) _dust(place(), 8, size: 12);
    yield* _push(_walk(() => park, pace: _pace * 1.3), place, -s);
    yield* _wait(0.25);

    Offset mouth() =>
        cannon! +
        Offset(-s * cos(cannonTilt) * 52, sin(cannonTilt) * 52 - 24) * u;
    final loaded = <Body>[];
    final flying = <Body, ({Offset from, double t})>{};
    var gap = 0.0;
    for (var t = 0.0; t < 12; t += _dt) {
      gap -= _dt;
      final lost = _lost;
      if (lost.isEmpty && flying.isEmpty) break;
      if (lost.isNotEmpty && gap <= 0) {
        gap = min(0.07, 1.4 / count);
        final b = lost.first..held = true;
        flying[b] = (from: b.pos, t: 0);
      }
      for (final MapEntry(key: b, :value) in [...flying.entries]) {
        if (!b.held || identical(b, w.dragged)) {
          flying.remove(b);
          continue;
        }
        final t = value.t + _dt / 0.36;
        b
          ..pos = Offset.lerp(value.from, mouth(), min(1, t * t))!
          ..size = 1 - 0.75 * min(1, t)
          ..spin += _dt * 12;
        if (t >= 1) {
          b.hidden = true;
          flying.remove(b);
          loaded.add(b);
          recoil = 0.25;
        } else {
          flying[b] = (from: value.from, t: t);
        }
      }
      yield null;
    }
    yield* _wait(0.3);
    look = Look.smug;
    final pause = (2.6 / max(1, loaded.length)).clamp(0.05, 0.28);
    for (final b in loaded) {
      if (!_exists(b) || !b.held) continue;
      w.lob(b, mouth(), extra: _random.nextDouble() * 40);
      cannonTilt = atan2(b.vel.dy, b.vel.dx.abs()).clamp(-1.35, -0.6);
      recoil = 1;
      _dust(mouth(), 3, size: 9);
      rescues++;
      yield* _wait(pause);
    }
    if (loaded.isNotEmpty) yield* _watch(loaded.last);
    yield* _cheer();
    _hands(_pushing);
    yield* _push(
      _walk(
        () => home ?? away,
        pace: _pace * 1.2,
        until: () => _lost.isNotEmpty,
      ),
      place,
      -s,
    );
    cannon = null;
    if (home == null && _lost.isEmpty) isHere = false;
  }

  /// Walks with the cannon in front of it, facing [side].
  Iterable<void> _push(
    Iterable<void> walk,
    Offset Function() place,
    double side,
  ) sync* {
    final steps = walk.iterator;
    cannon = place();
    while (steps.moveNext()) {
      _side = side;
      cannon = place();
      yield null;
    }
    _side = side;
    cannon = place();
  }

  /// It was there before the ball was.
  Iterable<void> _foresee(Body b, double spot) sync* {
    final hasGlove = _random.nextBool();
    final toLeft = spot >= w.cx;
    look = Look.smug;
    _appear(spot);
    _watched = () => w.placeOf(b);
    final edge = 34 * u;
    if (hasGlove) {
      gear = Gear.glove;
      _hands(const Offset(-20, -40), const Offset(10, -128));
    }
    for (var t = 0.0; t < 3; t += _dt) {
      if (!_exists(b) || identical(b, w.dragged) || b.held) return;
      if (!b.out && !b.over) return;
      final under = (b.out ? b.pos.dx : spot).clamp(edge, w.size.width - edge);
      final to = hasGlove ? under : under + (toLeft ? -76 : 76) * u;
      if (!hasGlove) trampoline = under;
      final d = to - x;
      x += d.sign * min(d.abs(), max(_pace, 1500 * u) * _dt);
      isWalking = d.abs() > 3;
      stride += _dt * 14;
      if (isWalking) {
        _side = d.sign;
        _dust(feet, 1);
      } else if (!hasGlove) {
        _side = toLeft ? 1 : -1;
        _hands(const Offset(6, -30), const Offset(24, -56));
      }
      final low = hasGlove ? 132 * u - b.r : b.r + 24 * u;
      if (b.out && b.vel.dy > 0 && b.pos.dy > w.ground - low) {
        isWalking = false;
        if (hasGlove) {
          _take(b);
          _hold = Offset(8 * u * _side, -128 * u - b.r * 0.7);
          say(words.foreseen());
          yield* _wait(1);
          if (_carried == null) return;
          gear = Gear.none;
          _throw();
        } else {
          boing = 1;
          w.lob(b, b.pos, extra: 30);
          say(words.physics());
        }
        yield* _watch(b);
        if (!_isIn(b)) return;
        rescues++;
        if (hasGlove) {
          yield* _cheer();
        } else {
          yield* _wait(1.3);
        }
        return;
      }
      yield null;
    }
  }

  /// Enough is enough.
  Iterable<void> _spreadNet() sync* {
    bool isFlying() => w.bodies.any((b) => b.out || b.over);
    yield* _wait(2, until: () => !isFlying());
    if (isFlying()) return;
    look = Look.furious;
    _appear(0);
    _steam();
    gear = Gear.net;
    yield* _walk(
      () => w.cx - w.topHalf - 10 * u,
      until: () => _lost.isNotEmpty,
    );
    if (_lost.isNotEmpty) return;
    say(words.net());
    _side = 1;
    _crouchTo = 1;
    yield* _wait(0.35);
    _crouchTo = 0;
    yield* _leap(-w.topHalf + 6 * u);

    // Along the rim, with the net unrolling behind it.
    look = Look.annoyed;
    for (var t = 0.0; t < 1; t += _dt / 0.95) {
      w.net = t;
      x = -w.topHalf + w.topHalf * 2 * t;
      _side = 1;
      isWalking = true;
      stride += _dt * 13;
      yield null;
    }
    w.net = 1;
    isWalking = false;
    _hadNet = true;
    x = w.topHalf - 12 * u;
    gear = Gear.hammer;
    for (var blow = 0; blow < 3; blow++) {
      _hands(const Offset(8, -50), const Offset(16, -104));
      yield* _wait(0.17);
      _hands(const Offset(8, -40), const Offset(34, -14));
      yield* _wait(0.1);
      w.onKnock?.call(500);
      _dust(feet + Offset(30 * u, -6), 2, size: 5);
      yield* _wait(0.09);
    }
    gear = Gear.none;
    _hands(null);
    yield* _walk(() => 0, pace: 120 * u);
    look = Look.relieved;
    say(words.peace());
    _quiet = 0;
    temper = min(temper, 4);
  }

  /// From the ground onto the rim, at [to] from the middle of the bucket.
  Iterable<void> _leap(double to) sync* {
    final from = feet;
    isOnNet = false;
    for (var t = 0.0; t < 1; t += _dt / 0.5) {
      final goal = w.toScreen(Offset(w.cx + to, netTop(w.cx + to)));
      final at = Offset.lerp(from, goal, t)!;
      x = at.dx;
      lift = w.ground - at.dy + sin(t * pi) * 70 * u;
      yield null;
    }
    isOnNet = true;
    x = to;
    lift = 0;
  }

  Iterable<void> _jumpDown() sync* {
    look = Look.shocked;
    _side = x < 0 ? -1 : 1;
    final from = feet;
    isOnNet = false;
    final to = w.cx + _side * w.topHalf * 0.8;
    for (var t = 0.0; t < 1; t += _dt / 0.5) {
      x = from.dx + (to - from.dx) * t;
      lift = (w.ground - from.dy) * (1 - t) + sin(t * pi) * 60 * u;
      yield null;
    }
    lift = 0;
    _dust(feet, 4);
  }

  /// The best bed it ever had.
  Iterable<void> _rest() sync* {
    if (!isOnNet) {
      _appear(w.size.width);
      yield* _walk(() => w.cx + w.topHalf + 10 * u);
      yield* _leap(w.topHalf - 12 * u);
    }
    yield* _walk(() => 34 * u, pace: 90 * u);
    _side = 1;
    _leanTo = -1.25;
    gear = Gear.cup;
    look = Look.relieved;
    _hands(const Offset(-16, -96), const Offset(26, -62));
    var awake = 7.0;
    // The end of good behaviour is worth waking up for.
    while (w.net > 0 && _quiet < 80) {
      awake -= _dt;
      final pulled = w.dragged;
      if (pulled != null &&
          !pulled.over &&
          pulled.pos.dy - pulled.r < w.netAt(pulled.pos.dx)) {
        look = Look.smug;
        if (_sinceTug > 4) say(words.tug());
        _sinceTug = 0;
        _quiet = 0;
        awake = 3;
      } else if (_praise case final orb?) {
        _praise = null;
        look = Look.proud;
        say(words.proud(orb));
        awake = 5;
      } else if (awake < 0) {
        look = Look.asleep;
        gear = Gear.none;
      }
      yield null;
    }
  }

  Iterable<void> _openNet({bool isGlad = false}) sync* {
    final newcomer = _newcomer ?? w.onNet.firstOrNull;
    if (!isOnNet) {
      _appear(w.size.width);
      look = Look.tired;
      yield* _walk(() => w.cx + w.topHalf + 10 * u, pace: 120 * u);
      yield* _leap(w.topHalf - 12 * u);
    } else {
      look = isGlad ? Look.neutral : Look.shocked;
      _hop = 1;
      yield* _wait(0.25);
    }
    // Out of the way before it lands.
    yield* _walk(() => w.topHalf - 12 * u, pace: 360 * u);
    _side = -1;
    if (isGlad) {
      look = Look.smug;
      say(words.trust());
      yield* _wait(1.8);
    } else {
      look = Look.tired;
      if (newcomer != null) say(words.newcomer(newcomer.orb));
      yield* _wait(2.1);
    }
    // Every heave opens it a little further.
    const heaves = 4;
    for (var i = 0; i < heaves; i++) {
      if (!isGlad) say(words.opening(i));
      _hands(const Offset(34, -34), const Offset(38, -42));
      _crouchTo = 0.8;
      yield* _wait(isGlad ? 0.1 : 0.3);
      final from = w.net, to = 1 - (i + 1) / heaves;
      _hands(const Offset(-2, -44), const Offset(6, -52));
      _crouchTo = 0;
      for (var t = 0.0; t < 1; t += _dt / 0.28) {
        w.net = from + (to - from) * t;
        yield null;
      }
      w.net = to;
      yield* _wait(isGlad ? 0.05 : 0.25);
    }
    _newcomer = null;
    _hands(null);
    yield* _wait(0.6);
    if (!isGlad && newcomer != null && _exists(newcomer)) {
      say(words.welcome(newcomer.orb));
    }
    yield* _wait(1);
    temper = isGlad ? 0 : min(temper, 1);
    _quiet = 0;
    yield* _jumpDown();
    look = isGlad ? Look.neutral : Look.tired;
    gear = Gear.net;
    final away = home ?? _offRight;
    yield* _walk(
      () => away,
      pace: (isGlad ? 170 : 80) * u + w.size.width * 0.05,
      until: () => _lost.isNotEmpty,
    );
    if (home == null && _lost.isEmpty) isHere = false;
  }

  /// You are holding a ball where no ball should be.
  Iterable<void> _warn() sync* {
    final b = w.dragged;
    if (b == null) return;
    look = Look.wary;
    _watched = () => w.placeOf(b);
    if (home == null) {
      // Only its head around the corner.
      _appear(w.size.width - w.placeOf(b).dx);
      yield* _walk(
        () => x < w.cx ? 12 * u : w.size.width - 12 * u,
        pace: 200 * u,
      );
      _side = x < w.cx ? 1 : -1;
    } else {
      yield* _walk(() => w.cx + w.topHalf + 120 * u);
      _side = -1;
    }
    say(words.warning(b.orb));
    yield* _wait(30, until: () => !identical(w.dragged, b));
    yield* _wait(0.9, until: () => b.lost);
    if (_isIn(b)) {
      look = Look.relieved;
      temper = max(0, temper - 0.5);
      say(words.relief());
      yield* _wait(1.4);
    }
  }

  /// A finished plan is the one thing it likes to see leaving.
  Iterable<void> _applaud(Orb o) sync* {
    look = Look.proud;
    if (home == null) {
      _appear(w.size.width);
      yield* _walk(() => w.size.width - 52 * u);
    }
    _side = -1;
    _watched = () => w.starPosition(o);
    say(words.proud(o));
    for (var i = 0; i < 9; i++) {
      final isOpen = i.isEven;
      _hands(Offset(isOpen ? -4 : 12, -66), Offset(isOpen ? 30 : 16, -66));
      yield* _wait(0.15);
    }
    _hands(null);
    yield* _wait(1.6);
  }

  /// On a phone it drops by now and then, with a broom.
  Iterable<void> _visit() sync* {
    look = Look.neutral;
    gear = Gear.broom;
    _appear(_random.nextBool() ? 0 : w.size.width);
    final s = x < w.cx ? 1.0 : -1.0;
    yield* _walk(() => w.cx - s * w.size.width * 0.28, pace: 70 * u);
    _remark();
    yield* _sweep(3.4);
    yield* _leave(pace: 90 * u);
  }

  Iterable<void> _sweep(double seconds) sync* {
    for (var t = 0.0; t < seconds; t += _dt) {
      _hands(const Offset(10, -58), Offset(20 + sin(t * 7) * 9, -40));
      if (_random.nextDouble() < 0.06) {
        _dust(feet + Offset(_side * 30 * u, 0), 1);
      }
      yield null;
    }
  }

  void _remark() {
    if (!_hasGreeted) {
      _hasGreeted = true;
      say(words.hello());
      return;
    }
    if (w.ambience.wonder != null) look = Look.shocked;
    say(
      words.thought(
        [
          for (final b in w.bodies)
            if (!b.out) b.orb,
        ],
        w.ambience,
        DateTime.now(),
      ),
    );
  }

  /// With a workshop, there is always something to do.
  Iterable<void> _potter() sync* {
    if (!isHere || isOnNet) {
      isHere = true;
      isOnNet = false;
      x = home!;
    }
    look = Look.neutral;
    double at(double steps) => (home ?? w.cx) + steps * u;
    final calm = 70 * u + w.size.width * 0.03;
    if (!_hasGreeted) {
      yield* _walk(() => at(-60), pace: calm);
      _side = -1;
      yield* _wait(1.5);
      _remark();
      yield* _wait(3);
      return;
    }
    switch (_random.nextInt(4)) {
      case 0:
        // The paper, in its own chair.
        yield* _walk(() => at(-128), pace: calm);
        _side = -1;
        isSitting = true;
        gear = Gear.paper;
        _hands(const Offset(14, -46), const Offset(32, -46));
        yield* _wait(5);
        if (_random.nextBool()) _remark();
        yield* _wait(6);
        if (_random.nextBool()) {
          look = Look.asleep;
          yield* _wait(7);
        }
      case 1:
        yield* _walk(() => at(78), pace: calm);
        _side = 1;
        gear = Gear.can;
        _hands(const Offset(6, -40), const Offset(30, -56));
        look = Look.relieved;
        yield* _wait(4.5);
      case 2:
        gear = Gear.broom;
        for (final steps in const [-190.0, -80.0, -170.0]) {
          yield* _walk(() => at(steps), pace: calm);
          yield* _sweep(1.8);
        }
        _remark();
        yield* _wait(2);
      default:
        // It likes the view as well.
        yield* _walk(() => at(-70), pace: calm);
        _side = -1;
        _watched = () => Offset(w.size.width * 0.5, w.size.height * 0.2);
        yield* _wait(2);
        _remark();
        yield* _wait(5);
    }
  }

  // The body.

  /// A hard throw can hit it. It will tell you.
  void _bonk() {
    if (!isHere || isOnNet || _sinceBonk < 2.5 || trampoline != null) return;
    if (gear == Gear.glove || cannon != null || lift > 60 * u) return;
    final middle = feet + Offset(0, -56 * u);
    for (final b in w.bodies) {
      if (!b.lost || identical(b, w.dragged) || b.vel.distance < 420) continue;
      if (w.time - b.thrownAt > 3) continue;
      final d = b.pos - middle;
      if (d.dx.abs() > b.r + 16 * u || d.dy.abs() > b.r * 0.6 + 50 * u) {
        continue;
      }
      _sinceBonk = 0;
      _stunned = 1.3;
      lean += b.vel.dx.sign * 0.35;
      b.vel = Offset(-b.vel.dx * 0.5, -260);
      _dust(middle, 4);
      if (_carried case final held?) {
        held.held = false;
        _carried = null;
        _run(null);
      }
      if (look != Look.dizzy) _lookBefore = look;
      look = Look.dizzy;
      say(words.ow());
      return;
    }
  }

  /// The surface of the net, which gives way under balls and pulls.
  double netTop(double at) => w.netAt(at) + dent(at);

  /// How far the net is pushed down, or up when negative.
  double dent(double at) {
    if (w.net <= 0) return 0;
    var sum = 0.0;
    for (final b in w.bodies) {
      if (b.out) continue;
      final y = w.netAt(b.pos.dx);
      final double push;
      if (b.over) {
        if (b.pos.dy + b.r < y - 2) continue;
        push = 9;
      } else {
        push = b.pos.dy - b.r - y;
        if (push >= 0) continue;
      }
      final far = (at - b.pos.dx) / (b.r + 22);
      sum += push * exp(-far * far);
    }
    return sum.clamp(-40.0, 18.0);
  }

  void _follow(double dt) {
    double ease(double rate) => 1 - exp(-dt * rate);
    turn += (_side - turn) * ease(16);
    lean += (_leanTo - lean) * ease(7);
    crouch += (_crouchTo - crouch) * ease(18);

    final swing = isWalking ? sin(stride) * 9 : 0.0;
    final quick = ease(_carried != null ? 26 : 15);
    var l = _leftTo ?? Offset(-21 - swing, -32);
    var r = _rightTo ?? Offset(21 - swing, -32);
    if (_carried case final b?) {
      // Never in front of its eyes.
      if (_isRaised) _hold = Offset(0, -(110 - crouch * 16) * u - b.r * 0.94);
      _holdAt += (_hold - _holdAt) * ease(13);
      if (!_exists(b)) {
        _carried = null;
      } else {
        b.pos = feet + _holdAt;
        final at = Offset(_holdAt.dx * _side, _holdAt.dy) / u;
        final size = b.r / u;
        if (gear == Gear.glove) {
          r = at + Offset(0, size * 0.6);
        } else {
          l = at + Offset(-size * 0.72, size * 0.62);
          r = at + Offset(size * 0.72, size * 0.62);
        }
      }
    }
    left += (l - left) * quick;
    right += (r - right) * quick;

    towed.removeWhere((b) => !b.held || !_exists(b));
    if (plane case final plane?) {
      for (final (i, b) in towed.indexed) {
        final to =
            plane +
            Offset(
              -planeSide * (i * b.r * 0.9 - 6 * u),
              40 * u + b.r + (i.isOdd ? b.r * 0.7 : 0),
            );
        b.pos += (to - b.pos) * ease(20);
        b.spin = sin(w.time * 5 + i) * 0.3;
      }
    }

    var to = Offset.zero;
    if (_watched?.call() case final target?) {
      final d = target - (plane ?? feet + Offset(0, -84 * u));
      to = d / max(60.0, d.distance);
    }
    eyes += (to - eyes) * ease(12);

    for (final p in puffs) {
      p
        ..age += dt
        ..at += p.speed * dt
        ..speed *= exp(-dt * 3);
    }
    puffs.removeWhere((p) => p.age > Puff.life);
  }
}
