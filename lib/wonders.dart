import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'ambience.dart';
import 'posters.dart';
import 'scenery.dart';

const _coral = Color(0xFFE8674A);
const _mustard = Color(0xFFEDBB55);
const _teal = Color(0xFF3C8A8C);
const _blue = Color(0xFF6C97DB);
const _pink = Color(0xFFF2849A);
const _firefly = Color(0xFFFFE48A);

/// Where the current wonder stands or walks, at its feet on the horizon.
Offset wonderSpot(Ambience a, Size size) {
  final t = a.wonderProgress;
  final across = _walks(a.wonder) ? -0.22 + 1.44 * t : 0.3;
  final x = size.width * (a.fromLeft ? across : 1 - across);
  return Offset(x, Scenery.ridge(size, x));
}

bool _walks(Wonder? w) => switch (w) {
  Wonder.cyclist ||
  Wonder.schoolKid ||
  Wonder.deer ||
  Wonder.rickshaw ||
  Wonder.boatman ||
  Wonder.cityWalker ||
  Wonder.fish ||
  Wonder.tram => true,
  _ => false,
};

/// Draws the passing wonder. Called before the land, so things can rise from
/// behind the horizon and sink again.
void paintWonder(Canvas canvas, Size size, Ambience a, double time) {
  final wonder = a.wonder;
  if (wonder == null) return;
  final spot = wonderSpot(a, size);
  final t = a.wonderProgress;
  final scale = size.height / 850 * 1.2;
  canvas.save();
  canvas.translate(spot.dx, spot.dy + 1.5);
  if (_walks(wonder)) {
    // Long things lie along the slope they cross.
    final rise =
        Scenery.ridge(size, spot.dx + 50) - Scenery.ridge(size, spot.dx - 50);
    canvas.rotate(atan2(rise, 100));
  }
  canvas.scale(a.fromLeft ? scale : -scale, scale);
  _Stage(canvas, a, time, t).play(wonder);
  canvas.restore();
}

/// Centre of the cyclone, wandering along the horizon.
double _eye(Size size, double time) =>
    size.width * (0.5 + 0.15 * sin(time * 0.33));

/// Where something caught by the cyclone is: [k] is how high it rides.
({Offset at, double near}) _orbit(Size size, double time, int i, double k) {
  final x = _eye(size, time);
  final angle = time * (1.9 - k * 0.7) + i * 2.4;
  return (
    at: Offset(
      x + cos(angle) * size.width * (0.15 + 0.24 * k),
      Scenery.ridge(size, x) -
          size.height * (0.05 + 0.27 * k) +
          sin(angle) * size.height * 0.03,
    ),
    near: sin(angle),
  );
}

/// The cyclone takes the horizon with it: houses, cattle, trees, people.
/// All of it is set down again when the wind drops.
void paintCyclone(Canvas canvas, Size size, Ambience a, double time) {
  final blow = a.blow;
  if (blow <= 0) return;
  final unit = size.height / 850 * 1.15;
  final stage = _Stage(canvas, a, time, 0.5);

  // Home on the horizon, scale, height of the ride, and what it is.
  final things = <(double, double, double, void Function())>[
    (0.25, 0.8, 0.55, stage._house),
    (0.34, 0.95, 0.3, () => stage._cow(const Color(0xFFA9603F))),
    (0.7, 0.85, 0.8, () => stage._cow(paper)),
    (0.62, 1, 0.45, stage._cyclist),
    (0.47, 1, 0.95, stage._umbrellaMan),
    (0.12, 0.75, 0.15, () => stage._deer(0, 1, 0, _blue)),
    (0.77, 0.7, 0.68, stage._boat),
    (0.55, 0.9, 0.22, () => stage._fish(0, -10, 0.8, _coral, 1)),
    for (final (i, (x, height, kind, loose)) in Scenery.treeSpots.indexed)
      if (loose)
        (
          x,
          1,
          0.1 + (i * 0.37) % 0.9,
          () => Scenery.tree(canvas, a, time, i, height, kind),
        ),
  ];

  void draw({required bool near}) {
    for (final (i, (home, scale, k, paint)) in things.indexed) {
      final orbit = _orbit(size, time, i, k);
      if (orbit.near > 0 != near) continue;
      final isTree = i >= 8;
      final lift = (blow * 1.5 - (i % 8) * 0.07).clamp(0.0, 1.0);
      final x = home * size.width;
      // Everything but the trees waits hidden behind the hill.
      final from = Offset(
        x,
        Scenery.ridge(size, x) + 3 + (isTree ? 0 : 64 * unit * (1 - lift)),
      );
      final at = Offset.lerp(from, orbit.at, lift)!;
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(sin(time * (1.1 + i % 3 * 0.5) + i) * 1.9 * lift);
      canvas.scale(
        scale *
            (isTree ? size.height / 850 : unit) *
            (1 + 0.22 * orbit.near * lift),
      );
      // Turn around its middle, not its feet.
      canvas.translate(0, 16 * lift);
      paint();
      canvas.restore();
    }
  }

  draw(near: false);
  _funnel(canvas, size, a, time);
  draw(near: true);
}

void _funnel(Canvas canvas, Size size, Ambience a, double time) {
  final x = _eye(size, time);
  final ground = Scenery.ridge(size, x) + 4;
  final color = Color.lerp(
    const Color(0xFFD8D2C4),
    const Color(0xFF8F8AB8),
    a.night,
  )!;
  const rings = 17;
  for (var i = 0; i < rings; i++) {
    final f = i / (rings - 1);
    final wide = 9 + pow(f, 1.5) * size.width * 0.25;
    final ring = Rect.fromCenter(
      center: Offset(
        x + sin(time * 2 - f * 3.4) * 15 * f,
        ground - f * size.height * 0.345,
      ),
      width: wide * 2,
      height: wide * 0.42 + 4,
    );
    canvas.drawOval(
      ring,
      Paint()..color = color.withValues(alpha: 0.13 * a.blow),
    );
    canvas.drawArc(
      ring,
      time * (7 - 3 * f) + i * 0.9,
      pi * 1.25,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.4 + f * 1.6
        ..color = color.withValues(alpha: 0.62 * a.blow),
    );
  }
}

/// The one who watches from the hill does not get to only watch.
void paintTheLiftedOne(
  Canvas canvas,
  Size size,
  Ambience a,
  double time,
  Offset tilt,
) {
  if (a.blow <= 0) return;
  final lift = (a.blow * 1.4 - 0.4).clamp(0.0, 1.0);
  final at = Offset.lerp(
    Scenery.watcher(size, tilt),
    _orbit(size, time, 5, 0.72).at,
    lift,
  )!;
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(sin(time * 1.4) * 2.2 * lift);
  paintFigure(canvas, Offset(0, 15 * lift), 30, shadow: Offset.zero);
  canvas.restore();
}

/// A tiny theatre: the origin is the ground, everyone faces right.
class _Stage {
  _Stage(this.c, this.a, this.time, this.t)
    : body = Color.lerp(ink, const Color(0xFFE6DAEE), a.night * 0.9)!;

  final Canvas c;
  final Ambience a;
  final double time;
  final double t;

  /// Dark by day, moonlit by night.
  final Color body;

  /// Rises at the start, sinks at the end.
  double get up {
    final e = (min(t, 1 - t) * 8).clamp(0.0, 1.0);
    return e * e * (3 - 2 * e);
  }

  void play(Wonder wonder) {
    switch (wonder) {
      case Wonder.cyclist:
        _cyclist();
      case Wonder.schoolKid:
        _schoolKid();
      case Wonder.deer:
        _deerWalk();
      case Wonder.ship:
        _ship();
      case Wonder.starMaker:
        _starMaker();
      case Wonder.policeman:
        _policeman();
      case Wonder.rickshaw:
        _rickshaw();
      case Wonder.boatman:
        _boatman();
      case Wonder.scarecrow:
        _scarecrow();
      case Wonder.cottage:
        _cottage();
      case Wonder.cityWalker:
        _cityWalker();
      case Wonder.birdHeart:
        _birdHeart();
      case Wonder.fish:
        _fishFamily();
      case Wonder.kite:
        _kite();
      case Wonder.tram:
        _tram();
    }
  }

  // Building blocks.

  Paint _fill(Color color) => Paint()..color = color;

  void _line(Offset p, Offset q, double width, [Color? color]) => c.drawLine(
    p,
    q,
    Paint()
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = color ?? body,
  );

  void _dot(double x, double y, double r, [Color? color]) =>
      c.drawCircle(Offset(x, y), r, _fill(color ?? body));

  void _box(
    double l,
    double top,
    double r,
    double b,
    double radius,
    Color color,
  ) => c.drawRRect(
    RRect.fromLTRBR(l, top, r, b, Radius.circular(radius)),
    _fill(color),
  );

  void _shape(List<Offset> points, Color color) =>
      c.drawPath(Path()..addPolygon(points, true), _fill(color));

  void _glow(double x, double y, double r, Color color, double alpha) =>
      c.drawCircle(
        Offset(x, y),
        r,
        Paint()
          ..shader = ui.Gradient.radial(Offset(x, y), r, [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ]),
      );

  void _wheel(double x, double r) {
    final at = Offset(x, -r);
    c.drawCircle(
      at,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = body,
    );
    for (var i = 0; i < 3; i++) {
      final d = Offset.fromDirection(time * 5 + i * pi / 3, r);
      _line(at - d, at + d, 0.6);
    }
  }

  void _person(
    double x,
    double y,
    double h, {
    required Color coat,
    bool walking = false,
    double pace = 7,
  }) {
    for (final side in const [1, -1]) {
      final swing = walking ? sin(time * pace) * side * 0.2 : side * 0.06;
      final lift = walking ? max(0.0, cos(time * pace) * side) * 0.06 : 0.0;
      _line(
        Offset(x, y - h * 0.42),
        Offset(x + h * swing, y - h * lift),
        h * 0.1,
      );
    }
    _box(x - h * 0.14, y - h * 0.8, x + h * 0.14, y - h * 0.34, h * 0.1, coat);
    _dot(x, y - h * 0.9, h * 0.12);
  }

  /// A small bird; [flap] null means it sits.
  void _bird(double x, double y, double s, Color color, {double? flap}) {
    _shape([
      Offset(x - s * 1.7, y - s * 0.2),
      Offset(x - s * 0.5, y - s * 0.5),
      Offset(x - s * 0.5, y + s * 0.4),
    ], color);
    c.drawOval(
      Rect.fromCenter(center: Offset(x, y), width: s * 2, height: s * 1.3),
      _fill(color),
    );
    _dot(x + s * 0.85, y - s * 0.6, s * 0.5, color);
    _shape([
      Offset(x + s * 1.25, y - s * 0.8),
      Offset(x + s * 1.85, y - s * 0.55),
      Offset(x + s * 1.25, y - s * 0.4),
    ], _mustard);
    _dot(x + s * 0.95, y - s * 0.7, s * 0.12, ink);
    if (flap != null) {
      final reach = sin(flap) * s * 1.7;
      _shape([
        Offset(x - s * 0.6, y - s * 0.2),
        Offset(x + s * 0.5, y - s * 0.2),
        Offset(x - s * 0.5, y - reach),
      ], Color.lerp(color, Colors.white, 0.25)!);
    }
  }

  void _butterfly(double x, double y, double s, Color color, double phase) {
    final open = 0.35 + 0.65 * sin(time * 11 + phase).abs();
    for (final side in const [-1, 1]) {
      c.drawOval(
        Rect.fromCenter(
          center: Offset(x + side * s * 0.6 * open, y),
          width: s * 1.2 * open,
          height: s * 1.5,
        ),
        _fill(color),
      );
    }
  }

  void _fireflies(double x, double y, double spread, int count) {
    for (var i = 0; i < count; i++) {
      final blink = 0.5 + 0.5 * sin(time * 2.4 + i * 2.1);
      final fx = x + sin(time * 0.5 + i * 1.7) * spread;
      final fy = y + sin(time * 0.7 + i * 2.9) * spread * 0.45;
      _glow(fx, fy, 5, _firefly, 0.7 * blink);
      _dot(fx, fy, 0.9, _firefly.withValues(alpha: blink));
    }
  }

  // The wonders.

  void _cow(Color coat) {
    final patch = coat == paper ? ink : paper;
    for (final (x, k) in const [
      (-9.0, 0.0),
      (-5.0, 2.0),
      (7.0, 1.0),
      (10.0, 3.0),
    ]) {
      _line(Offset(x, -10), Offset(x + sin(time * 7 + k) * 4, 0), 2.6, coat);
    }
    _box(-14, -22, 13, -8, 6, coat);
    c.drawOval(
      Rect.fromCenter(center: const Offset(-4, -17), width: 10, height: 6),
      _fill(patch),
    );
    _line(const Offset(11, -18), const Offset(18, -23), 6, coat);
    _box(15, -27, 25, -19, 3.5, coat);
    _line(const Offset(17, -27), const Offset(15, -32), 1.5, _mustard);
    _line(const Offset(21, -27), const Offset(23, -32), 1.5, _mustard);
    _box(22, -23, 26, -19, 1.8, _pink);
    _dot(20, -24, 1, coat == paper ? ink : Colors.white);
    _line(
      const Offset(-14, -20),
      Offset(-21, -15 + sin(time * 8) * 4),
      1.4,
      coat,
    );
  }

  void _umbrellaMan() {
    _person(0, 0, 26, coat: _teal);
    _line(const Offset(3, -18), const Offset(9, -34), 1.5);
    c.drawArc(
      Rect.fromCircle(center: const Offset(10, -33), radius: 14),
      pi,
      pi,
      true,
      _fill(_coral),
    );
  }

  void _boat() => c.drawPath(
    Path()
      ..moveTo(-34, -14)
      ..quadraticBezierTo(0, -4, 36, -16)
      ..quadraticBezierTo(22, 5, 0, 5)
      ..quadraticBezierTo(-24, 5, -34, -14)
      ..close(),
    _fill(_mustard),
  );

  void _house() {
    _box(-21, -27, 19, 5, 1, paper);
    _shape(const [Offset(-28, -25), Offset(-1, -47), Offset(26, -25)], _coral);
    _box(-15, -18, -6, 5, 1, _teal);
    _box(1, -21, 15, -8, 1, ink);
  }

  void _cyclist() {
    const r = 7.5;
    _wheel(-12, r);
    _wheel(12, r);
    const seat = Offset(-5, -19), crank = Offset(-1, -8);
    for (final (p, q) in const [
      (Offset(-12, -r), crank),
      (Offset(-12, -r), seat),
      (crank, seat),
      (crank, Offset(9, -18)),
      (seat, Offset(9, -18)),
      (Offset(12, -r), Offset(8, -22)),
    ]) {
      _line(p, q, 1.5, _coral);
    }
    for (final side in const [0.0, pi]) {
      final foot = crank + Offset.fromDirection(time * 5 + side, 4);
      final knee = Offset(4, (foot.dy + seat.dy) / 2 - 2);
      _line(seat, knee, 2.6);
      _line(knee, foot, 2.4);
    }
    _line(seat + const Offset(0, -1), const Offset(1, -31), 6, _mustard);
    _line(const Offset(1, -30), const Offset(8, -22), 2, _mustard);
    _dot(3.5, -37, 3.6);
    // A scarf longer than the rider.
    final scarf = Path()..moveTo(1, -33);
    for (var i = 1; i <= 12; i++) {
      scarf.lineTo(1 - i * 2.6, -33 + sin(time * 6 - i * 0.6) * i * 0.28);
    }
    c.drawPath(
      scarf,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = _pink,
    );
  }

  void _schoolKid() {
    final bob = sin(time * 14).abs() * 0.8;
    _box(-10, -20 - bob, -2, -8 - bob, 2.5, _coral);
    _person(0, -bob, 25, coat: _blue, walking: true);
    _line(Offset(2, -18 - bob), Offset(7, -12 - bob), 2, _blue);
    // The bird is far too big, and completely at ease.
    final hop = max(0.0, sin(time * 1.1) - 0.85) * 40;
    _line(
      Offset(-1.2, -26 - bob),
      Offset(-1.2, -29 - bob - hop),
      0.9,
      _mustard,
    );
    _line(Offset(1.2, -26 - bob), Offset(1.2, -29 - bob - hop), 0.9, _mustard);
    _bird(
      0,
      -33 - bob - hop,
      7,
      _mustard.withValues(alpha: 1),
      flap: hop > 0.5 ? time * 26 : null,
    );
  }

  void _deer(double x, double s, double phase, Color bird) {
    c.save();
    c.translate(x, 0);
    c.scale(s);
    const coat = Color(0xFFC98650);
    for (final (hip, k) in const [
      (-9.0, 0.0),
      (-7.0, pi),
      (7.0, pi),
      (9.0, 0.0),
    ]) {
      _line(
        Offset(hip, -13),
        Offset(hip + sin(time * 3.4 + phase + k) * 3.4, 0),
        1.9,
        coat,
      );
    }
    c.drawOval(
      Rect.fromCenter(center: const Offset(0, -16), width: 26, height: 11),
      _fill(coat),
    );
    _line(const Offset(10, -18), const Offset(16, -29), 4.4, coat);
    _line(const Offset(16, -30), const Offset(21, -28.5), 4, coat);
    for (final k in const [-1.0, 1.0]) {
      _line(const Offset(15.5, -32), Offset(15 + k * 4, -40), 1.1);
      _line(Offset(15 + k * 2.4, -37), Offset(15 + k * 6, -38.5), 0.9);
    }
    for (final (dx, dy) in const [
      (-8.0, -18.0),
      (-4.0, -15.0),
      (0.0, -18.5),
      (4.0, -15.5),
      (8.0, -18.0),
    ]) {
      _dot(dx, dy, 1, paper);
    }
    _dot(17.5, -30.5, 0.7, ink);
    _bird(-3, -24.5 + sin(time * 3.4 + phase) * 0.6, 3.6, bird);
    c.restore();
  }

  void _deerWalk() {
    _deer(26, 1, 0, _blue);
    _deer(-12, 0.85, 1.3, _pink);
    _deer(-42, 0.62, 2.6, _teal);
    _fireflies(0, -30, 60, 7);
  }

  void _ship() {
    // Seen only while the fireflies shine.
    final lit = pow(0.5 + 0.5 * sin(time * 1.5), 1.5) * up;
    final wood = body.withValues(alpha: 0.12 + 0.8 * lit);
    c.save();
    c.translate(0, 34 * (1 - up));
    c.rotate(-0.07);
    c.drawPath(
      Path()
        ..moveTo(-42, -20)
        ..quadraticBezierTo(0, -10, 46, -26)
        ..quadraticBezierTo(36, 4, 20, 6)
        ..lineTo(-26, 6)
        ..quadraticBezierTo(-40, -2, -42, -20)
        ..close(),
      _fill(wood),
    );
    for (final (x, top) in const [
      (-20.0, -58.0),
      (6.0, -72.0),
      (28.0, -56.0),
    ]) {
      _line(Offset(x, -15), Offset(x, top), 1.6, wood);
      c.drawPath(
        Path()
          ..moveTo(x, top + 4)
          ..quadraticBezierTo(x + 20, (top - 18) / 2, x + 1, -22)
          ..close(),
        _fill(paper.withValues(alpha: 0.08 + 0.55 * lit)),
      );
    }
    for (var i = 0; i < 4; i++) {
      _dot(
        -22.0 + i * 14,
        -8,
        1.8,
        _firefly.withValues(alpha: 0.2 + 0.8 * lit),
      );
    }
    _glow(0, -30, 75, _firefly, 0.28 * lit);
    c.restore();
    _fireflies(0, -42, 62, 16);
  }

  void _starMaker() {
    final top = -118 * up;
    for (final x in const [-5.0, 5.0]) {
      _line(Offset(x, 0), Offset(x * 0.6, top), 1.5, _mustard);
    }
    for (var y = -8.0; y > top; y -= 9) {
      _line(Offset(-4.6, y), Offset(4.6, y), 1.1, _mustard);
    }
    _person(0, top + 6, 24, coat: _teal);
    final hammer = sin(time * 4);
    final hand = Offset(11, top - 16 + hammer * 3);
    _line(Offset(2, top - 11), hand, 2, _teal);
    _line(hand, hand + const Offset(3, -5), 1.4);
    // One more hole in the dark every second or so.
    final made = (t * 22).floor();
    for (var i = 0; i < made; i++) {
      final p = Offset.fromDirection(
        -pi * (0.04 + 0.92 * ((i * 0.618) % 1)),
        26 + (i * 17) % 44,
      );
      final x = p.dx, y = top - 12 + p.dy;
      final young = i == made - 1 ? 1.0 : 0.0;
      final fade = min(1.0, (1 - t) * 6);
      final r = 1.6 + i % 3 * 0.6 + young * 2 * (1 - (t * 22) % 1);
      _glow(x, y, r * 4, paper, 0.5 * fade);
      _line(
        Offset(x - r, y),
        Offset(x + r, y),
        0.9,
        paper.withValues(alpha: fade),
      );
      _line(
        Offset(x, y - r),
        Offset(x, y + r),
        0.9,
        paper.withValues(alpha: fade),
      );
    }
  }

  void _policeman() {
    c.save();
    c.translate(0, 40 * (1 - up));
    _box(-9, -5, 9, 4, 1.5, _coral);
    _person(0, -5, 30, coat: paper);
    _box(-4.5, -37, 4.5, -33.5, 1.5, _blue);
    final wave = sin(time * 1.6);
    _line(const Offset(-3, -26), Offset(-14, -27 - wave * 8), 2.4, paper);
    _line(const Offset(3, -26), Offset(14, -27 + wave * 8), 2.4, paper);
    c.restore();
    // The traffic: people, drifting like waves.
    const coats = [_pink, _mustard, _teal, _blue, _coral];
    for (var i = 0; i < 7; i++) {
      final x = (i * 41 + time * 13) % 290 - 110;
      final y = -62 + sin(x * 0.045 + i) * 14;
      final fade = (1 - ((x - 35).abs() / 145)).clamp(0.0, 1.0) * up;
      c.save();
      c.translate(x, y);
      c.rotate(sin(time + i) * 0.5 + 0.5);
      c.saveLayer(
        const Rect.fromLTRB(-12, -26, 12, 4),
        Paint()..color = Color.fromRGBO(0, 0, 0, 0.85 * fade),
      );
      _person(0, 0, 20, coat: coats[i % 5]);
      c.restore();
      c.restore();
    }
  }

  void _rickshaw() {
    _wheel(-12, 9);
    _wheel(24, 8);
    _line(const Offset(-12, -9), const Offset(12, -10), 1.6, _coral);
    _line(const Offset(12, -10), const Offset(24, -8), 1.6, _coral);
    _line(const Offset(24, -8), const Offset(21, -24), 1.6);
    // Seat and painted hood.
    _box(-21, -20, -3, -11, 2, _coral);
    c.drawPath(
      Path()
        ..moveTo(-23, -14)
        ..quadraticBezierTo(-27, -42, -4, -40)
        ..lineTo(0, -34)
        ..quadraticBezierTo(-14, -34, -14, -18)
        ..close(),
      _fill(_teal),
    );
    for (var i = 0; i < 4; i++) {
      _dot(-21.0 + i * 3.6, -25.0 - i * 4.2, 1.3, i.isEven ? _mustard : _pink);
    }
    _person(-9, -11, 19, coat: _pink);
    // The puller pedals standing up.
    for (final side in const [0.0, pi]) {
      _line(
        const Offset(10, -22),
        const Offset(12, -8) + Offset.fromDirection(time * 5 + side, 3.5),
        2.3,
      );
    }
    _line(const Offset(10, -22), const Offset(15, -33), 5.5, _mustard);
    _line(const Offset(15, -32), const Offset(21, -24), 1.9, _mustard);
    _dot(17.5, -38.5, 3.2);
    // The pigeons, freed.
    for (var i = 0; i < 2; i++) {
      _bird(
        -26 - i * 17 + sin(time * 0.9 + i) * 5,
        -54 - i * 9 + sin(time * 1.4 + i * 2) * 5,
        5,
        i == 0 ? _mustard : _blue,
        flap: time * 13 + i,
      );
    }
  }

  void _boatman() {
    final rock = sin(time * 1.7);
    c.save();
    c.translate(0, -4 + rock * 1.2);
    c.rotate(rock * 0.05);
    _person(-8, -6, 25, coat: _mustard);
    c.drawPath(
      Path()
        ..moveTo(-36, -14)
        ..quadraticBezierTo(0, -4, 38, -16)
        ..quadraticBezierTo(22, 5, 0, 5)
        ..quadraticBezierTo(-24, 5, -36, -14)
        ..close(),
      _fill(_coral),
    );
    final oar = sin(time * 1.7) * 9;
    _line(Offset(-2 - oar * 0.3, -24), Offset(-14 + oar, 6), 1.7);
    _line(const Offset(-8, -20), Offset(-3 - oar * 0.2, -20), 2, _mustard);
    c.restore();
    // It carries its own river.
    for (var row = 0; row < 2; row++) {
      final water = Path()..moveTo(-58, 8);
      for (var x = -58.0; x <= 58; x += 4) {
        final fade = 1 - pow(x / 58, 2);
        water.lineTo(
          x,
          -2 + row * 3 - sin(x * 0.16 + time * 3 + row * 2) * 2.4 * fade,
        );
      }
      c.drawPath(
        water
          ..lineTo(58, 8)
          ..close(),
        _fill((row == 0 ? _blue : _teal).withValues(alpha: 0.9)),
      );
    }
    _bird(44, -52 + sin(time) * 4, 5.5, paper, flap: time * 5);
  }

  void _scarecrow() {
    c.save();
    c.translate(0, 56 * (1 - up));
    c.rotate(sin(time * 0.8) * 0.03);
    const wood = Color(0xFFB98A55);
    _line(const Offset(0, 4), const Offset(0, -42), 2.6, wood);
    _line(const Offset(-21, -34), const Offset(21, -34), 2.4, wood);
    _shape(const [
      Offset(-18, -38),
      Offset(18, -38),
      Offset(17, -30),
      Offset(9, -29),
      Offset(11, -10),
      Offset(4, -13),
      Offset(-3, -9),
      Offset(-11, -12),
      Offset(-9, -29),
      Offset(-17, -30),
    ], _coral);
    _dot(0, -45, 6, paper);
    _line(const Offset(-10, -49), const Offset(10, -49), 2.4, _mustard);
    _shape(const [Offset(-6, -49), Offset(6, -49), Offset(2, -59)], _mustard);
    _dot(-2, -45.5, 0.9, ink);
    _dot(2.2, -45.5, 0.9, ink);
    // A room of light where the heart would be.
    final pulse = 0.65 + 0.35 * sin(time * 2);
    _glow(0, -25, 30, _firefly, 0.8 * pulse);
    _dot(0, -25, 4.5, _firefly.withValues(alpha: 0.75 * pulse));
    // The philosopher sparrow.
    _bird(16, -38.5, 3, const Color(0xFFA9784F));
    c.restore();
    for (var i = 0; i < 14; i++) {
      final k = (time * 0.13 + i / 14) % 1;
      final from = Offset.fromDirection(-pi * ((i * 0.618) % 1), 74);
      final p = Offset.lerp(from, const Offset(0, -25), k * k)!;
      final glow = sin(pi * k) * up;
      _glow(p.dx, p.dy + sin(time * 2 + i) * 3, 5, _firefly, 0.8 * glow);
      _dot(
        p.dx,
        p.dy + sin(time * 2 + i) * 3,
        1,
        _firefly.withValues(alpha: glow),
      );
    }
  }

  void _cottage() {
    c.save();
    c.translate(0, 52 * (1 - up));
    _house();
    // Someone has been expecting you.
    _dot(7, -14.5, 2.6, const Color(0xFFD9A679));
    _box(3.8, -12, 10.2, -8, 1, _mustard);
    _line(
      const Offset(10, -10),
      Offset(14 + sin(time * 6) * 2, -17),
      1.6,
      _mustard,
    );
    c.restore();
    for (var i = 0; i < 18; i++) {
      final k = (time * 0.11 + i / 18) % 1;
      final x = 8 + k * (55 + i % 4 * 26) + sin(time * 1.6 + i * 2) * 7 * k;
      final y = -14 - k * (34 + i % 5 * 15) + sin(time * 2.1 + i) * 6 * k;
      final fade = min(1.0, (1 - k) * 4) * up;
      _butterfly(
        x,
        y,
        3,
        (i.isEven ? _coral : _blue).withValues(alpha: fade),
        i * 1.3,
      );
    }
  }

  void _cityWalker() {
    _person(44, 0, 27, coat: _pink, walking: true);
    _line(const Offset(42, -18), const Offset(31, -13), 1.9, _pink);
    _line(const Offset(31, -13), const Offset(18, -5), 0.9, _mustard);
    _line(const Offset(-58, -4), const Offset(18, -4), 3, _mustard);
    for (final x in const [-50.0, -20.0, 10.0]) {
      _dot(x, -1.5, 2.8);
    }
    final wall = Color.lerp(
      const Color(0xFF4E5C8C),
      const Color(0xFF6A66A0),
      a.night,
    )!;
    for (final (i, (x, width, tall)) in const [
      (-57.0, 12.0, 22.0),
      (-44.0, 10.0, 39.0),
      (-33.0, 13.0, 29.0),
      (-19.0, 9.0, 52.0),
      (-9.0, 12.0, 34.0),
      (4.0, 11.0, 20.0),
    ].indexed) {
      final sway = sin(time * 3 + i) * 0.6;
      _box(
        x + sway,
        -5 - tall,
        x + width + sway,
        -5,
        0.8,
        i.isEven ? wall : _teal,
      );
      for (var y = -2.0; y < tall - 8; y += 6) {
        for (var k = 0; k < 2; k++) {
          final on = sin(i * 3.1 + y + k * 5 + (time * 0.3).floor()) > -0.3;
          if (!on) continue;
          _box(
            x + sway + 2 + k * (width - 6.5),
            -tall + y,
            x + sway + 4.5 + k * (width - 6.5),
            -tall + y + 3,
            0.4,
            _mustard,
          );
        }
      }
    }
    // Shaliks on the roofs.
    _bird(-14, -59.5, 2.6, ink);
    _bird(-38, -46.5, 2.4, ink);
  }

  void _birdHeart() {
    c.save();
    c.translate(0, 48 * (1 - up));
    _person(0, 0, 40, coat: _blue);
    // A little door, open.
    _box(-3.6, -29, 3.6, -19, 1.2, ink);
    _shape(const [
      Offset(3.6, -29),
      Offset(8.5, -31),
      Offset(8.5, -19.5),
      Offset(3.6, -19),
    ], _mustard);
    c.restore();
    const colors = [paper, _coral, _mustard, _pink];
    for (var i = 0; i < 13; i++) {
      final k = (time * 0.1 + i / 13) % 1;
      final x = k * (110 + i % 4 * 24);
      final y =
          -24 - pow(k, 0.8) * (48 + i % 5 * 16) + sin(time * 2 + i) * 4 * k;
      final fade = min(1.0, (1 - k) * 4) * up;
      _bird(
        x,
        y.toDouble(),
        1.4 + 2.8 * k,
        colors[i % 4].withValues(alpha: fade),
        flap: time * 14 + i * 2,
      );
    }
  }

  void _fish(double x, double y, double s, Color color, double phase) {
    c.save();
    c.translate(x, y + sin(time * 1.6 + phase) * 4);
    c.scale(s);
    final tail = sin(time * 6 + phase) * 4;
    _shape([
      const Offset(-12, 0),
      Offset(-23, -8 + tail),
      const Offset(-19, 0),
      Offset(-23, 8 + tail),
    ], color);
    c.drawPath(
      Path()
        ..moveTo(-15, 0)
        ..quadraticBezierTo(0, -14, 17, 0)
        ..quadraticBezierTo(0, 14, -15, 0),
      _fill(color),
    );
    for (var i = 0; i < 3; i++) {
      _line(
        Offset(-6.0 + i * 5, -4),
        Offset(-6.0 + i * 5, 4),
        1.4,
        paper.withValues(alpha: 0.7),
      );
    }
    _dot(10.5, -2, 2, Colors.white);
    _dot(11, -2, 1, ink);
    c.restore();
  }

  void _fishFamily() {
    _fish(26, -42, 1.25, _coral, 0);
    _fish(-16, -52, 0.95, _teal, 1);
    for (var i = 0; i < 3; i++) {
      _fish(
        -40.0 - i * 19,
        -36.0 - i % 2 * 12,
        0.45,
        [_mustard, _pink, _blue][i],
        i + 2,
      );
    }
    for (var i = 0; i < 7; i++) {
      final k = (time * 0.22 + i / 7) % 1;
      c.drawCircle(
        Offset(50 - i * 17 + sin(time + i) * 3, -46 - k * 46),
        1.2 + i % 3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = paper.withValues(alpha: 1 - k),
      );
    }
  }

  void _kite() {
    c.save();
    c.translate(0, 34 * (1 - up));
    _person(0, 0, 25, coat: _coral);
    _line(const Offset(2, -17), const Offset(9, -22), 1.9, _coral);
    c.restore();
    final kite = Offset(72 + sin(time * 0.7) * 26, -104 + sin(time * 1.4) * 14);
    final at = Offset.lerp(const Offset(9, -22), kite, up)!;
    c.drawPath(
      Path()
        ..moveTo(9, -22)
        ..quadraticBezierTo(at.dx * 0.7, -30, at.dx, at.dy),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = paper,
    );
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(0.5 + sin(time * 1.4) * 0.25);
    c.scale(up);
    _shape(const [Offset(0, -15), Offset(11, 0), Offset(0, 15)], _mustard);
    _shape(const [Offset(0, -15), Offset(-11, 0), Offset(0, 15)], _pink);
    final tail = Path()..moveTo(0, 15);
    for (var i = 1; i <= 10; i++) {
      tail.lineTo(sin(time * 5 - i * 0.7) * i * 0.6, 15 + i * 3.2);
    }
    c.drawPath(
      tail,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = _blue,
    );
    c.restore();
  }

  void _tram() {
    final sway = sin(time * 4) * 0.5;
    c.save();
    c.translate(0, sway);
    _line(const Offset(0, -39), const Offset(8, -50), 1.2);
    _line(
      const Offset(-70, -50),
      const Offset(70, -50),
      0.7,
      paper.withValues(alpha: 0.5),
    );
    _box(-44, -36, 44, -5, 6, _teal);
    _box(-47, -39, 47, -33, 3, paper);
    _box(-44, -13, 44, -10, 0, _mustard);
    for (var i = 0; i < 5; i++) {
      final x = -38.0 + i * 16;
      _box(x, -31, x + 12, -16, 1.5, _firefly);
      // One passenger to a window, all looking out.
      if (i != 3) {
        _dot(x + 6, -22.5, 2.6, ink);
        _box(x + 2.6, -20, x + 9.4, -16, 1.6, ink);
      }
    }
    _glow(48, -12, 34, _firefly, 0.7);
    c.restore();
    for (final x in const [-28.0, -16.0, 16.0, 28.0]) {
      _dot(x, -3.5, 3.6);
    }
    if (sin(time * 2.3) > 0.9) _glow(8, -50, 12, const Color(0xFFBFD9FF), 0.9);
  }
}
