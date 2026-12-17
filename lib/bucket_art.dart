import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'glow.dart';
import 'mesh.dart';
import 'posters.dart';
import 'world.dart';

const _coral = Color(0xFFE8674A);
const _brass = Color(0xFFEDBB55);
const _darkBrass = Color(0xFFA9772F);
const _paleBrass = Color(0xFFFFE7A8);
const _teal = Color(0xFF2F6F73);
const _leaf = Color(0xFF6FA98B);
const _pink = Color(0xFFF2849A);
const _blue = Color(0xFF6C97DB);

/// The bucket: half carousel, half lantern, and always night inside.
class BucketArt {
  BucketArt(this.canvas, this.w)
    : rimH = w.topHalf * 0.22 * (0.85 + 0.3 * w.gravity.dy.clamp(0, 1));

  final Canvas canvas;
  final BucketWorld w;

  /// How far the opening reaches to the front and to the back.
  final double rimH;

  static const foot = 26.0;

  late final Rect rim = Rect.fromCenter(
    center: Offset(w.cx, w.top),
    width: w.topHalf * 2 + 10,
    height: rimH * 2,
  );
  late final Rect base = Rect.fromCenter(
    center: Offset(w.cx, w.bottom),
    width: w.bottomHalf * 2 + 10,
    height: rimH * 1.2,
  );

  double get _night => w.ambience.night;
  bool get _isFine => w.ambience.detail > 0;

  /// Gold for the sizes of small things on a phone or a big screen.
  double get _unit => (w.topHalf / 164).clamp(0.8, 1.5);

  static final _lights = Glow();
  static final _rainbow = Mesh();

  static Paint _fill(Color c) => Paint()..color = c;
  static Paint _line(Color c, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width
    ..color = c;

  /// A point on the front of the glass: [k] from -1 to 1 across, and [t] from
  /// 0 at the rim to 1 at the floor.
  Offset _on(double k, double t) => Offset(
    w.cx + k * ui.lerpDouble(rim.width, base.width, t)! / 2,
    ui.lerpDouble(w.top, w.bottom, t)! +
        sqrt(max(0, 1 - k * k)) *
            ui.lerpDouble(rim.height, base.height, t)! /
            2,
  );

  /// Moves the canvas into the bucket's own frame. Restore it afterwards.
  void enter() {
    final at = Offset(w.cx, w.bottom + foot);
    canvas
      ..save()
      ..translate(at.dx + w.shift.dx, at.dy + w.shift.dy)
      ..rotate(w.lean)
      ..translate(-at.dx, -at.dy);
  }

  /// On the ground, where the bucket throws its shadow and its light.
  void ground() {
    final r = base.shift(Offset(w.shift.dx, 0));
    final y = r.bottom + foot - 4;
    // Two thin layers make a soft edge, without a costly blur.
    for (final out in const [2.0, -1.5]) {
      canvas.drawPath(
        Path()
          ..moveTo(r.left + 12 - out * 2, y - 8 - out)
          ..lineTo(r.right - 8, y - 12 - out)
          ..lineTo(r.right + r.width * 0.42 + out * 2, y + 14)
          ..lineTo(r.right + r.width * 0.1, y + 26 + out)
          ..close(),
        _fill(const Color(0x40140C22)),
      );
    }
    if (_night < 0.05) return;
    canvas
      ..save()
      ..translate(r.center.dx, y + 4)
      ..scale(1, 0.2);
    _lights
      ..add(Offset.zero, w.topHalf * 1.9, _pink, 0.22 * _night)
      ..add(Offset.zero, w.topHalf * 1.25, _brass, 0.4 * _night)
      ..draw(canvas);
    canvas.restore();
  }

  // Behind the balls.

  void back() {
    _handle();
    final inside = Path()
      ..moveTo(rim.left, w.top)
      ..quadraticBezierTo(
        (rim.left + base.left) / 2 - 5,
        (w.top + w.bottom) / 2,
        base.left,
        w.bottom,
      )
      ..arcTo(base, pi, -pi, false)
      ..quadraticBezierTo(
        (rim.right + base.right) / 2 + 5,
        (w.top + w.bottom) / 2,
        rim.right,
        w.top,
      )
      ..arcTo(rim, 0, -pi, false)
      ..close();
    canvas.drawPath(
      inside,
      Paint()
        ..shader = ui.Gradient.linear(
          rim.topCenter,
          base.bottomCenter,
          const [
            Color(0xEB12123A),
            Color(0xF0272259),
            Color(0xF0543A7C),
            Color(0xF2A0567F),
          ],
          const [0, 0.42, 0.78, 1],
        ),
    );
    _space();
    _dipper();
    // The far side of the rim, with its own small lights.
    canvas
      ..drawArc(rim, pi, pi, false, _line(_darkBrass, 5 * _unit))
      ..drawArc(rim, pi, pi, false, _line(_brass, 2 * _unit));
    for (var i = 0; i < 9; i++) {
      final a = pi + pi * (i + 0.5) / 9;
      _bulb(
        rim.center + Offset(cos(a) * rim.width / 2, sin(a) * rimH),
        2.1 * _unit,
        i,
        0.6,
      );
    }
    _lights.draw(canvas);
  }

  /// A small sky of its own, deep behind the glass.
  void _space() {
    final tilt = w.gravity.dx.clamp(-1.0, 1.0);
    final high = w.bottom - w.top;
    final breath = 0.5 + 0.5 * sin(w.time * 1.1);
    if (_isFine) {
      for (final (i, color) in const [
        _blue,
        Color(0xFF9B6BE0),
        _pink,
        _blue,
      ].indexed) {
        final a = w.time * 0.09 + i * 1.7;
        _lights.add(
          Offset(
            w.cx + cos(a) * w.topHalf * 0.3 + tilt * 16,
            w.top + high * (0.2 + i * 0.19) + sin(a * 1.3) * high * 0.05,
          ),
          w.topHalf * 0.5,
          color,
          0.2,
        );
      }
    }
    _lights.add(
      Offset(w.cx, w.bottom - high * 0.04),
      w.bottomHalf * 0.95,
      _brass,
      0.3 + 0.16 * breath,
    );
    for (var i = 0; i < (_isFine ? 54 : 20); i++) {
      final isNear = i % 5 == 0;
      final t = 0.02 + 0.93 * ((i * 0.7548777) % 1);
      final k = ((i * 0.618034) % 1) * 2 - 1;
      final half = ui.lerpDouble(w.topHalf, w.bottomHalf, t)!;
      final slide = tilt * (isNear ? 22 : 9) + sin(w.time * 0.12 + i) * 3;
      _lights.add(
        Offset(
          w.cx + (k * half * 0.93 + slide).clamp(-half + 4, half - 4),
          w.top + high * t,
        ),
        isNear ? 2.6 : 1.4,
        i % 3 == 0 ? _paleBrass : Colors.white,
        (isNear ? 0.95 : 0.6) * (0.45 + 0.55 * sin(w.time * 1.4 + i * 2.1)),
      );
    }
    _lights.draw(canvas);
  }

  /// A brass arch that a vine has found. It blooms with every finished plan.
  void _handle() {
    final sway =
        (w.gravity.dx * 0.1 - w.lean) * w.topHalf * 1.9 + w.gravity.dx * 18;
    final rise = w.topHalf * 1.22 * (w.gravity.dy < 0 ? 0.8 : 1);
    final a = Offset(rim.left + 2, w.top);
    final b = Offset(rim.left + 10 + sway, w.top - rise);
    final c = Offset(rim.right - 10 + sway, w.top - rise);
    final d = Offset(rim.right - 2, w.top);
    final arch = Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(b.dx, b.dy, c.dx, c.dy, d.dx, d.dy);
    canvas
      ..drawPath(arch, _line(_darkBrass, 7.5 * _unit))
      ..drawPath(arch, _line(_brass, 4.4 * _unit))
      ..drawPath(
        arch.shift(Offset(-0.8, -1.2 * _unit)),
        _line(_paleBrass, 1.2 * _unit),
      );

    (Offset, Offset) at(double t) {
      final s = 1 - t;
      final p =
          a * (s * s * s) +
          b * (3 * s * s * t) +
          c * (3 * s * t * t) +
          d * (t * t * t);
      final run = (b - a) * (s * s) + (c - b) * (2 * s * t) + (d - c) * (t * t);
      return (p, Offset(-run.dy, run.dx) / max(0.01, run.distance));
    }

    final vine = Path();
    final leaves = <(Offset, double, Color)>[];
    for (final isLeft in const [true, false]) {
      for (var i = 0; i <= 26; i++) {
        final along = i / 26 * 0.43;
        final (p, n) = at(isLeft ? along : 1 - along);
        final wave = sin(i * 0.85 + (isLeft ? 0 : 1)) * 6 * _unit;
        final q = p + n * wave;
        i == 0 ? vine.moveTo(q.dx, q.dy) : vine.lineTo(q.dx, q.dy);
        if (i % 3 == 1) {
          final out = wave > 0 ? 1.0 : -1.0;
          leaves.add((
            q,
            (n * out).direction + 0.5 * sin(w.time * 1.3 + i),
            i.isEven ? _leaf : const Color(0xFF4C8A73),
          ));
        }
      }
    }
    canvas.drawPath(vine, _line(const Color(0xFF3F7A66), 2.1 * _unit));
    // All of one colour in a single step: this is painted on every frame.
    final greens = <Color, Path>{};
    for (final (p, angle, color) in leaves) {
      _add(greens[color] ??= Path(), _leafShape, p, _unit, _unit, angle);
    }
    greens.forEach((color, path) => canvas.drawPath(path, _fill(color)));
    const places = [0.13, 0.86, 0.3, 0.72, 0.05, 0.94, 0.22, 0.79, 0.37, 0.64];
    final blossoms = min(places.length, 4 + w.stars.length);
    final petals = [Path(), Path(), Path()];
    final hearts = Path();
    for (var i = 0; i < blossoms; i++) {
      final (p, n) = at(places[i]);
      final middle = p + n * (i.isEven ? 5 : -4) * _unit;
      final r = (i < 4 ? 6.4 : 5.2) * _unit;
      final turn = i * 1.3 + 0.12 * sin(w.time + i);
      _add(petals[i % 3], _petals, middle, r, r, turn);
      hearts.addOval(Rect.fromCircle(center: middle, radius: r * 0.34));
    }
    for (final (i, color) in const [_pink, paper, _coral].indexed) {
      canvas.drawPath(petals[i], _fill(color));
    }
    canvas.drawPath(hearts, _fill(_brass));
    _moon(at(0.5).$1);
    for (final p in [a, d]) {
      canvas
        ..drawCircle(p, 8 * _unit, _fill(_darkBrass))
        ..drawCircle(p, 6 * _unit, _fill(_brass))
        ..drawCircle(p, 2.4 * _unit, _fill(_teal));
    }
  }

  static final _leafShape = Path()
    ..moveTo(0, 0)
    ..quadraticBezierTo(5, -6, 13, -1)
    ..quadraticBezierTo(7, 5, 0, 0)
    ..close();

  static final _petals = () {
    final path = Path();
    for (var i = 0; i < 5; i++) {
      path.addOval(
        Rect.fromCircle(
          center: Offset.fromDirection(i * 2 * pi / 5, 0.62),
          radius: 0.5,
        ),
      );
    }
    return path;
  }();

  /// Adds [shape] to [all]: scaled, then turned, then moved to [at].
  static void _add(
    Path all,
    Path shape,
    Offset at,
    double sx,
    double sy,
    double turn,
  ) {
    final c = cos(turn), s = sin(turn);
    all.addPath(
      shape,
      Offset.zero,
      matrix4: Float64List(16)
        ..[0] = c * sx
        ..[1] = s * sx
        ..[4] = -s * sy
        ..[5] = c * sy
        ..[10] = 1
        ..[12] = at.dx
        ..[13] = at.dy
        ..[15] = 1,
    );
  }

  /// The grip is a sleeping moon, with one star on a thread.
  void _moon(Offset at) {
    final r = w.topHalf * 0.13;
    final shine = 0.35 + 0.65 * _night;
    Glow.paint(canvas, at, r * 3.4, _paleBrass, 0.34 * shine);
    // Hangs straight down, wherever down is.
    final swing =
        atan2(-w.gravity.dx, max(0.15, w.gravity.dy)) * 0.8 -
        w.lean * 2.4 +
        sin(w.time * 1.2) * 0.07;
    final long = w.topHalf * 0.34;
    final end = at + Offset(sin(swing), cos(swing)) * (long + r * 0.8);
    canvas
      ..drawLine(at + Offset(0, r * 0.8), end, _line(_brass, 1.1))
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(w.lean * 2 - 0.42)
      ..scale(r)
      ..drawPath(_crescent.shift(const Offset(0.05, 0.07)), _fill(_darkBrass))
      ..drawPath(_crescent, _fill(_paleBrass))
      ..drawArc(
        const Rect.fromLTRB(-0.78, -0.2, -0.5, 0),
        0.2,
        pi - 0.4,
        false,
        _line(_darkBrass, 0.07),
      )
      ..drawArc(
        const Rect.fromLTRB(-0.62, 0.16, -0.36, 0.36),
        0.3,
        pi - 0.9,
        false,
        _line(_darkBrass, 0.07),
      )
      ..drawCircle(
        const Offset(-0.74, 0.2),
        0.1,
        _fill(const Color(0x66E8674A)),
      )
      ..restore();
    final pulse = 0.5 + 0.5 * sin(w.time * 1.7);
    Glow.paint(canvas, end, r * 1.5, _paleBrass, (0.4 + 0.3 * pulse) * shine);
    canvas
      ..save()
      ..translate(end.dx, end.dy)
      ..rotate(swing * -0.6 + w.time * 0.2)
      ..scale(r * (0.34 + 0.03 * pulse))
      ..drawPath(_star, _fill(_paleBrass))
      ..restore();
  }

  static final _crescent = Path()
    ..moveTo(0.25, -0.97)
    ..arcToPoint(
      const Offset(0.25, 0.97),
      radius: const Radius.circular(1),
      clockwise: false,
      largeArc: true,
    )
    ..arcToPoint(
      const Offset(0.25, -0.97),
      radius: const Radius.circular(1.06),
      largeArc: false,
    )
    ..close();

  static final _star = Path()
    ..addPolygon([
      for (var i = 0; i < 10; i++)
        Offset.fromDirection(-pi / 2 + i * pi / 5, i.isEven ? 1.5 : 0.66),
    ], true);

  // In front of the balls.

  void front() {
    _glass();
    _foot();
    _awning();
    _rim();
  }

  void _glass() {
    final body = Path()
      ..moveTo(rim.left, w.top)
      ..quadraticBezierTo(
        (rim.left + base.left) / 2 - 5,
        (w.top + w.bottom) / 2,
        base.left,
        w.bottom,
      )
      ..arcTo(base, pi, -pi, false)
      ..quadraticBezierTo(
        (rim.right + base.right) / 2 + 5,
        (w.top + w.bottom) / 2,
        rim.right,
        w.top,
      )
      ..arcTo(rim, 0, pi, false)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          rim.centerLeft,
          rim.centerRight,
          const [
            Color(0x80DCC8FF),
            Color(0x2EF2849A),
            Color(0x00F2E8D5),
            Color(0x00F2E8D5),
            Color(0x206C97DB),
            Color(0x78BFE6F2),
          ],
          const [0, 0.13, 0.28, 0.72, 0.88, 1],
        ),
    );

    // A rainbow in the glass that wanders as the bucket is tilted.
    final from =
        -0.5 + 0.55 * w.gravity.dx.clamp(-1.0, 1.0) + 0.12 * sin(w.time * 0.23);
    if (_isFine) {
      for (final (i, color) in const [
        0x00F2849A,
        0x33F2849A,
        0x2EEDBB55,
        0x2E7FD1C0,
        0x336C97DB,
        0x006C97DB,
      ].indexed) {
        final k = from + i * 0.13;
        final a = _on(k.clamp(-0.98, 0.98), 0.02);
        final b = _on((k - 0.12).clamp(-0.98, 0.98), 1);
        final at = _rainbow.point(a.dx, a.dy, color);
        _rainbow.point(b.dx, b.dy, color);
        if (i > 0) {
          _rainbow
            ..triangle(at - 2, at - 1, at)
            ..triangle(at - 1, at, at + 1);
        }
      }
      _rainbow.draw(canvas);
    }

    // The light of a window that is not there.
    final pane = _fill(const Color(0x2BFFFFFF));
    for (final (l, r) in const [(-0.84, -0.74), (-0.71, -0.58)]) {
      for (final (t, b) in const [(0.13, 0.22), (0.235, 0.35)]) {
        canvas.drawPath(
          Path()
            ..addPolygon([_on(l, t), _on(r, t), _on(r, b), _on(l, b)], true),
          pane,
        );
      }
    }
    Path edge(double k, double t, double b) => Path()
      ..moveTo(_on(k, t).dx, _on(k, t).dy)
      ..quadraticBezierTo(
        _on(k, (t + b) / 2).dx + 4 * k.sign,
        _on(k, (t + b) / 2).dy,
        _on(k, b).dx,
        _on(k, b).dy,
      );
    canvas
      ..drawPath(edge(-0.955, 0.16, 0.93), _line(const Color(0xB3FFFFFF), 2.4))
      ..drawPath(edge(0.96, 0.2, 0.5), _line(const Color(0x8CFFFFFF), 2))
      ..drawPath(edge(0.96, 0.56, 0.64), _line(const Color(0x8CFFFFFF), 2));
  }

  /// The oldest bucket in the sky shines inside this one. Each finished plan
  /// lights another of its stars.
  void _dipper() {
    const stars = [
      (-0.46, 0.2),
      (-0.28, 0.17),
      (-0.12, 0.21),
      (0.06, 0.24),
      (0.1, 0.37),
      (0.36, 0.38),
      (0.4, 0.22),
    ];
    final at = [for (final (k, t) in stars) _on(k, t)];
    canvas.drawPath(
      Path()
        ..addPolygon(at, false)
        ..moveTo(at[6].dx, at[6].dy)
        ..lineTo(at[3].dx, at[3].dy),
      _line(const Color(0x59FFE7A8), 1),
    );
    final lit = min(7, w.stars.length);
    for (final (i, p) in at.indexed) {
      final isLit = i < lit;
      final pulse = 0.6 + 0.4 * sin(w.time * 1.9 + i * 1.4);
      if (isLit) _lights.add(p, 11 * _unit, _paleBrass, 0.55 * pulse);
      _lights.add(p, (isLit ? 4.4 : 2.6) * _unit, Colors.white, isLit ? 1 : .5);
    }
    _lights.draw(canvas);
  }

  /// The slice of the front between two heights below the floor.
  Path _band(double from, double to) {
    Rect ring(double drop) => Rect.fromCenter(
      center: base.center + Offset(0, drop),
      width: base.width - drop * 0.38 + 6,
      height: base.height,
    );
    final a = ring(from), b = ring(to);
    return Path()
      ..moveTo(a.left, a.center.dy)
      ..arcTo(a, pi, -pi, false)
      ..lineTo(b.right, b.center.dy)
      ..arcTo(b, 0, pi, false)
      ..close();
  }

  static final _phases = [
    for (var i = 0; i < 12; i++)
      () {
        // The lit part: half a circle, and half an oval back.
        final p = i / 12;
        final isWaxing = p < 0.5;
        final turn = cos(p * 2 * pi);
        final path = Path()..moveTo(0, -1);
        path.arcTo(
          const Rect.fromLTRB(-1, -1, 1, 1),
          -pi / 2,
          isWaxing ? pi : -pi,
          false,
        );
        final bulge = isWaxing ? turn : -turn;
        path
          ..cubicTo(bulge * 1.33, 0.75, bulge * 1.33, -0.75, 0, -1)
          ..close();
        return path;
      }(),
  ];

  /// Enamel and brass, with the moon going around it for ever.
  void _foot() {
    for (final a in const [0.52, pi / 2, pi - 0.52]) {
      final p =
          base.center +
          Offset(
            cos(a) * (base.width / 2 - 6),
            foot + 4 + sin(a) * base.height / 2,
          );
      canvas
        ..drawCircle(p, 6.5 * _unit, _fill(_darkBrass))
        ..drawCircle(p - Offset(1.5, 1.5) * _unit, 4.4 * _unit, _fill(_brass));
    }
    canvas.drawPath(_band(0, foot), _fill(_teal));
    final ry = base.height / 2;
    final dark = Path(), lit = Path();
    for (var i = 0; i < 24; i++) {
      final a = i * pi / 12 + w.time * 0.05;
      final depth = sin(a);
      if (depth < 0.1) continue;
      final p = Offset(
        w.cx + cos(a) * (base.width / 2 - 2),
        w.bottom + foot * 0.5 + depth * ry,
      );
      dark.addOval(
        Rect.fromCenter(center: p, width: 11.2 * depth, height: 11.2),
      );
      _add(lit, _phases[i % 12], p, 5.6 * depth, 5.6, 0);
    }
    canvas
      ..drawPath(dark, _fill(const Color(0x553C8A8C)))
      ..drawPath(lit, _fill(_paleBrass));
    for (final (from, to) in const [(-2.0, 4.0), (21.0, foot + 1)]) {
      canvas
        ..drawPath(_band(from, to), _fill(_brass))
        ..drawPath(_band(to - 1.4, to), _fill(_darkBrass));
    }
    canvas.drawPath(_band(-2, foot + 1), _shade);
  }

  /// Rounds painted things off at both sides.
  late final _shade = Paint()
    ..shader = ui.Gradient.linear(
      rim.centerLeft,
      rim.centerRight,
      const [
        Color(0x66181A33),
        Color(0x00181A33),
        Color(0x00181A33),
        Color(0x8C181A33),
      ],
      const [0.04, 0.3, 0.56, 0.97],
    );

  /// Striped cloth under the rim, moving in the wind.
  void _awning() {
    const flaps = 13;
    final high = w.topHalf * 0.135;
    final rx = rim.width / 2;
    final wind = w.gravity.dx * 5 + w.ambience.wind * 3;
    Offset at(double a, double drop) =>
        Offset(w.cx + cos(a) * (rx - drop * 0.1), w.top + sin(a) * rimH + drop);
    final cloth = [Path(), Path()];
    final hems = Path();
    for (var i = 0; i < flaps; i++) {
      final a0 = pi - pi * i / flaps, a1 = pi - pi * (i + 1) / flaps;
      final move = Offset(wind + sin(w.time * 1.7 + i * 0.8) * 1.8, 0);
      final p0 = at(a0, 0), p1 = at(a1, 0);
      final q0 = at(a0, high * 0.62) + move, q1 = at(a1, high * 0.62) + move;
      final dip = at((a0 + a1) / 2, high * 1.42) + move;
      cloth[i % 2]
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(q1.dx, q1.dy)
        ..quadraticBezierTo(dip.dx, dip.dy, q0.dx, q0.dy)
        ..close();
      hems
        ..moveTo(q0.dx, q0.dy)
        ..quadraticBezierTo(dip.dx, dip.dy, q1.dx, q1.dy);
    }
    canvas
      ..drawPath(cloth[0], _fill(_coral))
      ..drawPath(cloth[1], _fill(paper))
      ..drawPath(cloth[0], _shade)
      ..drawPath(cloth[1], _shade)
      ..drawPath(hems, _line(_brass, 1.8 * _unit));
  }

  void _rim() {
    canvas
      ..drawArc(rim, -0.03, pi + 0.06, false, _line(_darkBrass, 10 * _unit))
      ..drawArc(rim, -0.03, pi + 0.06, false, _line(_brass, 7 * _unit))
      ..drawArc(
        rim.shift(Offset(0, -2 * _unit)),
        0.5,
        pi - 0.8,
        false,
        _line(_paleBrass, 1.6 * _unit),
      );
    for (var i = 0; i < 17; i++) {
      final a = pi - pi * (i + 0.5) / 17;
      _bulb(
        rim.center + Offset(cos(a) * rim.width / 2, sin(a) * rimH),
        3.2 * _unit,
        i,
        1,
      );
    }
    _lights.draw(canvas);
  }

  /// One light of the chain. They run around, and cheer for a finished plan.
  void _bulb(Offset p, double r, int i, double strength) {
    final isParty = w.flights.isNotEmpty;
    final on = isParty
        ? 0.5 + 0.5 * sin(w.time * 14 - i * 1.1)
        : 0.45 + 0.55 * max(0, sin(w.time * 1.8 - i * 0.74));
    final color = isParty
        ? const [_pink, _paleBrass, Color(0xFF9FE0D0), _blue][i % 4]
        : _paleBrass;
    final glow = strength * on * (0.35 + 0.65 * _night);
    _lights
      ..add(p, r * 5.4, color, 0.55 * glow)
      // A lit glass ball: a solid middle with a soft edge.
      ..add(p, r * 1.5, color, strength, ring: true)
      ..add(p, r, Colors.white, strength * (0.35 + 0.65 * on));
  }

  // The net.

  void net() {
    final share = w.net;
    if (share <= 0) return;
    final half = w.topHalf + 3;
    Offset at(double s, double v) {
      final x = w.cx - half + s * half * 2;
      final k = (x - w.cx) / half;
      return Offset(
        x,
        w.top +
            v * rimH * sqrt(max(0, 1 - k * k)) +
            // Its edges are nailed to the rim.
            (w.robot.netTop(x) - w.top) * (1 - v * v),
      );
    }

    // Every rope runs from the back to the front, half of them each way.
    final ropes = Path();
    const count = 15, wide = 0.2;
    for (final way in const [1, -1]) {
      for (var i = -2; i < count + 2; i++) {
        final start = (i + 0.5) / count - way * wide / 2;
        var isDrawing = false;
        for (var j = 0; j <= 6; j++) {
          final t = j / 6;
          final s = start + way * wide * t;
          if (s < 0 || s > share) {
            isDrawing = false;
            continue;
          }
          final p = at(s, t * 2 - 1);
          isDrawing ? ropes.lineTo(p.dx, p.dy) : ropes.moveTo(p.dx, p.dy);
          isDrawing = true;
        }
      }
    }
    for (final v in const [-0.98, 0.0, 0.98]) {
      for (var j = 0; j <= 24; j++) {
        final p = at(j / 24 * share, v);
        j == 0 ? ropes.moveTo(p.dx, p.dy) : ropes.lineTo(p.dx, p.dy);
      }
    }
    canvas
      ..drawPath(
        ropes.shift(const Offset(0, 2.5)),
        _line(const Color(0x73181A33), 2.4 * _unit),
      )
      ..drawPath(ropes, _line(const Color(0xFFF6E6C2), 1.9 * _unit));
    // Nailed to the rim, for what that is worth.
    for (var i = 0; i < 9; i++) {
      final s = (i + 0.5) / 9;
      if (s > share) break;
      final p = at(s, 1);
      canvas
        ..drawCircle(p, 3.6 * _unit, _fill(_darkBrass))
        ..drawCircle(p - const Offset(0.8, 0.8), 2.2 * _unit, _fill(paper));
    }
    if (share < 1) {
      // The part that is still rolled up.
      canvas.drawLine(
        at(share, -1),
        at(share, 1),
        _line(const Color(0xFF9C8458), 9 * _unit),
      );
      canvas.drawLine(
        at(share, -1),
        at(share, 1),
        _line(const Color(0xFFD9C49A), 6 * _unit),
      );
      final robot = w.robot;
      if (robot.isOnNet) {
        // Pulled by hand, all of it.
        final x = w.cx + robot.x;
        canvas.drawLine(
          at(share, 0),
          Offset(x, robot.netTop(x)) +
              Offset(robot.right.dx * robot.turn, robot.right.dy) * robot.u,
          _line(const Color(0xFFF6E6C2), 2.6 * _unit),
        );
      }
    }
  }
}
