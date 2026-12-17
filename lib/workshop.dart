import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'glow.dart';
import 'posters.dart';
import 'robot_art.dart';
import 'scenery.dart';
import 'world.dart';

const _coral = Color(0xFFE8674A);
const _brass = Color(0xFFEDBB55);
const _paleBrass = Color(0xFFFFE7A8);
const _teal = Color(0xFF3C8A8C);
const _deepTeal = Color(0xFF245A5E);
const _wood = Color(0xFFB98255);
const _darkWood = Color(0xFF7E5138);
const _leaf = Color(0xFF6FA98B);
const _pink = Color(0xFFF2849A);

/// Where the robot lives, if the window is wide enough: its workshop on one
/// side of the bucket, its sign and the garden of finished plans on the other.
class Workshop {
  Workshop(this.canvas, this.w) : u = w.robot.u;

  final Canvas canvas;
  final BucketWorld w;
  final double u;

  static final _lights = Glow();

  double get _night => w.ambience.night;

  /// Darker at night, like everything the lamps do not reach.
  Color _tone(Color c) => Color.lerp(c, const Color(0xFF1B1D45), _night * 0.2)!;

  Paint _fill(Color c) => Paint()..color = _tone(c);
  Paint _line(Color c, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width
    ..color = _tone(c);

  void paint() {
    if (w.robot.beside < 200) return;
    final y = w.ground - 14 * u;
    final home = w.robot.home;
    if (home == null) {
      _garden(w.robot.beside / 2, y);
      _lights.draw(canvas);
      return;
    }
    final sign = 2 * w.cx - home;
    _chain(
      Offset(-10, y - 250 * u),
      Offset(sign - 112 * u, y - 214 * u),
      34 * u,
    );
    _chain(
      Offset(sign - 112 * u, y - 214 * u),
      Offset(home - 74 * u, y - 150 * u),
      96 * u,
    );
    _chain(
      Offset(home + 74 * u, y - 150 * u),
      Offset(w.size.width + 10, y - 230 * u),
      30 * u,
    );
    _lights.draw(canvas);
    _at(Offset(sign - 112 * u, y), () {
      canvas
        ..drawLine(Offset.zero, const Offset(0, -214), _line(_darkWood, 5))
        ..drawCircle(const Offset(0, -216), 5, _fill(_brass));
    });
    _at(Offset(sign, y), _sign);
    _garden(sign, y);
    _at(Offset(home, y), _hangar);
    _at(Offset(home - 128 * u, y + 6 * u), _chair);
    _at(Offset(home + 122 * u, y + 4 * u), _sunflower);
    _lights.draw(canvas);
  }

  /// A funfair far away on the horizon, behind the first hill.
  void far() {
    if (w.robot.beside < 200) return;
    final size = w.size;
    // Far things take the colour of the air.
    Color air(Color c) => Color.lerp(
      c,
      Color.lerp(const Color(0xFFCFC3C9), const Color(0xFF4A3A78), _night)!,
      0.42,
    )!;
    Paint fill(Color c) => Paint()..color = air(c);
    Paint line(Color c, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width
      ..color = air(c);

    final r = size.height * 0.088;
    final wheelX = size.width * 0.27;
    final ground = Scenery.ridge(size, wheelX) + 6;
    final hub = Offset(wheelX, ground - r * 1.42);
    final turn = w.time * 0.11;
    canvas
      ..drawLine(hub, Offset(wheelX - r * 0.62, ground), line(_wood, 4))
      ..drawLine(hub, Offset(wheelX + r * 0.62, ground), line(_wood, 4))
      ..drawCircle(hub, r, line(paper, 2.6))
      ..drawCircle(hub, r * 0.86, line(paper, 1.2));
    const cabins = 12;
    for (var i = 0; i < cabins; i++) {
      final at = hub + Offset.fromDirection(turn + i * 2 * pi / cabins, r);
      final color = const [_coral, _brass, _teal, _pink][i % 4];
      canvas
        ..drawLine(hub, at, line(paper, 1))
        ..drawArc(
          Rect.fromCircle(center: at + Offset(0, r * 0.09), radius: r * 0.11),
          0,
          pi,
          true,
          fill(color),
        )
        ..drawLine(
          at + Offset(-r * 0.12, r * 0.02),
          at + Offset(r * 0.12, r * 0.02),
          line(color, 2.4),
        );
      for (final t in const [0.5, 1.0]) {
        _lights.add(
          hub + (at - hub) * t,
          t == 1 ? 11 : 7,
          t == 1 ? color : _paleBrass,
          (0.35 + 0.65 * max(0, sin(w.time * 2.4 - i * pi / 3 + t * 3))) *
              _night,
        );
      }
    }
    canvas.drawCircle(hub, r * 0.1, fill(_coral));

    // Two striped tents beside it.
    for (final (dx, s) in const [(1.5, 0.62), (2.15, 0.42), (-1.4, 0.5)]) {
      final x = wheelX + dx * r;
      final y = Scenery.ridge(size, x) + 5;
      final high = r * s;
      for (var i = 0; i < 6; i++) {
        final a = -high * 0.8 + i * high * 0.8 / 3;
        canvas.drawPath(
          Path()
            ..moveTo(x, y - high)
            ..lineTo(x + a, y - high * 0.42)
            ..lineTo(x + a * 0.92, y)
            ..lineTo(x + (a + high * 0.8 / 3) * 0.92, y)
            ..lineTo(x + a + high * 0.8 / 3, y - high * 0.42)
            ..close(),
          fill(i.isEven ? _coral : paper),
        );
      }
      canvas.drawLine(
        Offset(x, y - high),
        Offset(x + 7 + w.ambience.wind * 5, y - high - 8),
        line(_brass, 2.4),
      );
      _lights.add(Offset(x, y - high * 0.3), high * 1.1, _brass, 0.22 * _night);
    }

    // And a windmill that tells how windy it is.
    final millX = size.width * 0.735;
    final millY = Scenery.ridge(size, millX) + 5;
    final top = Offset(millX, millY - r * 1.25);
    canvas
      ..drawPath(
        Path()
          ..moveTo(millX - r * 0.34, millY)
          ..lineTo(millX - r * 0.2, top.dy)
          ..lineTo(millX + r * 0.2, top.dy)
          ..lineTo(millX + r * 0.34, millY)
          ..close(),
        fill(paper),
      )
      ..drawArc(
        Rect.fromCircle(center: top, radius: r * 0.24),
        pi,
        pi,
        true,
        fill(_coral),
      )
      ..drawRect(
        Rect.fromCenter(
          center: Offset(millX, millY - r * 0.55),
          width: r * 0.13,
          height: r * 0.19,
        ),
        Paint()..color = Color.lerp(air(_teal), _paleBrass, _night)!,
      );
    final spin = w.ambience.drift * 0.02 + w.time * 0.25;
    for (var i = 0; i < 4; i++) {
      canvas
        ..save()
        ..translate(top.dx, top.dy)
        ..rotate(spin + i * pi / 2)
        ..drawLine(Offset.zero, Offset(r * 0.86, 0), line(_darkWood, 2.2))
        ..drawRect(
          Rect.fromLTRB(r * 0.2, 0, r * 0.84, r * 0.17),
          fill(const Color(0xFFE3BE7C)),
        )
        ..restore();
    }
    _lights
      ..add(Offset(millX, millY - r * 0.55), r * 0.4, _paleBrass, 0.4 * _night)
      ..draw(canvas);
  }

  void _at(Offset at, void Function() draw) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(u);
    draw();
    canvas.restore();
  }

  /// Coloured bulbs on a wire that hangs through by [sag].
  void _chain(Offset a, Offset b, double sag) {
    final move = Offset(w.ambience.wind * 6 + sin(w.time * 0.9) * 2, 0);
    Offset at(double t) =>
        Offset.lerp(a, b, t)! +
        Offset(0, 4 * sag * t * (1 - t)) +
        move * (4 * t * (1 - t));
    final middle = at(0.5);
    canvas.drawPath(
      Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(
          2 * middle.dx - (a.dx + b.dx) / 2,
          2 * middle.dy - (a.dy + b.dy) / 2,
          b.dx,
          b.dy,
        ),
      _line(const Color(0xFF39406E), 1.6),
    );
    final count = ((b - a).distance / (36 * u)).round();
    for (var i = 1; i < count; i++) {
      final p = at(i / count) + Offset(0, 6 * u);
      final color = const [_paleBrass, _coral, _pink, Color(0xFF7FD1C0)][i % 4];
      final on = 0.75 + 0.25 * sin(w.time * 1.5 + i * 2.2);
      _lights
        ..add(p, 26 * u, color, 0.5 * on * (0.15 + 0.85 * _night))
        ..add(p, 5.4 * u, color, 1, ring: true)
        ..add(p, 3 * u, Colors.white, 0.8 * on);
    }
  }

  // Its workshop.

  static Path _arch(double inset) => Path()
    ..moveTo(-104 + inset, 0)
    ..lineTo(-104 + inset, -44)
    ..arcToPoint(
      Offset(104 - inset, -44),
      radius: Radius.elliptical(104 - inset, 84 - inset),
    )
    ..lineTo(104 - inset, 0)
    ..close();

  static final _roof = _arch(0);
  static final _door = _arch(15);

  void _hangar() {
    _sock();
    canvas.drawPath(_roof, _fill(_teal));
    final rib = _line(_deepTeal, 2.2);
    for (var i = 1; i < 18; i++) {
      final a = pi + pi * i / 18;
      canvas.drawLine(
        Offset(cos(a) * 90, -44 + sin(a) * 70),
        Offset(cos(a) * 103, -44 + sin(a) * 83),
        rib,
      );
    }
    for (final s in const [-1, 1]) {
      for (final y in const [-12.0, -28.0]) {
        canvas.drawLine(Offset(s * 90.0, y), Offset(s * 103.0, y), rib);
      }
    }
    // Inside it is always evening.
    canvas.drawPath(
      _door,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, -110),
          Offset.zero,
          const [Color(0xFF2A2350), Color(0xFF5A3A5C), Color(0xFFB0644A)],
          const [0, 0.55, 1],
        ),
    );
    _tools();
    if (w.robot.plane == null) {
      RobotArt(canvas, w).parked(const Offset(-6, -31), 0.92);
    }
    // One warm lamp, swinging a little.
    final lamp = Offset(sin(w.time * 0.8) * 5, -84);
    canvas
      ..drawLine(const Offset(0, -113), lamp, _line(ink, 1.6))
      ..drawPath(
        Path()
          ..moveTo(lamp.dx - 11, lamp.dy + 7)
          ..quadraticBezierTo(lamp.dx, lamp.dy - 12, lamp.dx + 11, lamp.dy + 7)
          ..close(),
        _fill(_coral),
      );
    Glow.paint(
      canvas,
      lamp + const Offset(0, 10),
      62,
      _paleBrass,
      0.36 + 0.2 * _night,
    );
    canvas
      ..drawCircle(
        lamp + const Offset(0, 8),
        4,
        Paint()..color = const Color(0xFFFFF6DC),
      )
      ..drawPath(_door, _line(_brass, 3));
    _board();
  }

  /// A wall of things that may be needed again.
  void _tools() {
    canvas
      ..drawLine(
        const Offset(-80, -52),
        const Offset(-34, -52),
        _line(_wood, 4),
      )
      ..drawLine(const Offset(38, -58), const Offset(80, -58), _line(_wood, 4));
    for (final (x, y, r, color) in const [
      (-72.0, -61.0, 7.0, _pink),
      (-56.0, -60.0, 6.0, _brass),
      (-43.0, -61.5, 7.5, _teal),
    ]) {
      canvas
        ..drawCircle(Offset(x, y), r, _fill(color))
        ..drawCircle(Offset(x - 2, y - 1), 0.9, _fill(ink))
        ..drawCircle(Offset(x + 2, y - 1), 0.9, _fill(ink));
    }
    canvas
      ..drawRRect(
        RRect.fromLTRBR(44, -74, 56, -60, const Radius.circular(2)),
        _fill(_coral),
      )
      ..drawRRect(
        RRect.fromLTRBR(60, -69, 76, -60, const Radius.circular(2)),
        _fill(paper),
      );
  }

  void _board() {
    canvas
      ..drawLine(
        const Offset(-40, -120),
        const Offset(-40, -138),
        _line(_darkWood, 4),
      )
      ..drawLine(
        const Offset(40, -120),
        const Offset(40, -138),
        _line(_darkWood, 4),
      )
      ..drawRRect(
        RRect.fromLTRBR(-76, -164, 76, -133, const Radius.circular(7)),
        _fill(_coral),
      )
      ..drawRRect(
        RRect.fromLTRBR(-72, -160, 72, -137, const Radius.circular(5)),
        _fill(paper),
      );
    _write('LOST & FOUND', const Offset(0, -148.5), 17, ink);
  }

  /// Shows which way the wind would carry a ball.
  void _sock() {
    canvas.drawLine(
      const Offset(92, -78),
      const Offset(92, -184),
      _line(_darkWood, 3),
    );
    final wind = (w.ambience.wind + w.ambience.blow).clamp(-1.0, 1.0);
    final angle =
        pi / 2 - wind * 1.35 + sin(w.time * 3) * 0.07 * (1 + wind.abs());
    canvas
      ..save()
      ..translate(92, -182)
      ..rotate(angle);
    for (var i = 0; i < 4; i++) {
      final a = 7.0 - i * 1.2, b = 7.0 - (i + 1) * 1.2;
      canvas.drawPath(
        Path()
          ..moveTo(i * 10.0, -a)
          ..lineTo(i * 10.0 + 10, -b)
          ..lineTo(i * 10.0 + 10, b)
          ..lineTo(i * 10.0, a)
          ..close(),
        _fill(i.isEven ? _coral : paper),
      );
    }
    canvas.restore();
  }

  void _chair() {
    final cloth = Path()
      ..moveTo(27, -52)
      ..quadraticBezierTo(8, -14, -20, -22);
    canvas
      ..drawLine(
        const Offset(29, -54),
        const Offset(-16, 0),
        _line(_darkWood, 3.4),
      )
      ..drawLine(const Offset(-24, -24), const Offset(24, 0), _line(_wood, 3.4))
      ..drawPath(cloth, _line(_coral, 8)..strokeCap = StrokeCap.butt)
      ..drawPath(cloth, _line(paper, 3)..strokeCap = StrokeCap.butt);
  }

  /// Turns with the sun, and sleeps when it is gone.
  void _sunflower() {
    final day = ((w.ambience.hour - 12) / 6).clamp(-1.0, 1.0);
    final sway = sin(w.time * 0.9) * 3 + w.ambience.wind * 5 + day * 6;
    final head = Offset(sway, -78 + _night * 5);
    canvas
      ..drawPath(
        Path()
          ..moveTo(0, -8)
          ..quadraticBezierTo(0, -44, head.dx, head.dy),
        _line(const Color(0xFF4C8A73), 4),
      )
      ..drawOval(const Rect.fromLTRB(1, -44, 20, -34), _fill(_leaf))
      ..drawOval(const Rect.fromLTRB(-19, -34, -1, -24), _fill(_leaf));
    for (var i = 0; i < 12; i++) {
      canvas.drawCircle(
        head + Offset.fromDirection(i * pi / 6 + sway * 0.01, 12),
        4.6,
        _fill(_brass),
      );
    }
    final look = Offset(day * 2, _night * 2);
    canvas
      ..drawCircle(head, 10, _fill(_darkWood))
      ..drawPath(
        Path()
          ..moveTo(-13, -14)
          ..lineTo(13, -14)
          ..lineTo(9, 4)
          ..lineTo(-9, 4)
          ..close(),
        _fill(_coral),
      )
      ..drawRect(const Rect.fromLTRB(-14.5, -18, 14.5, -12), _fill(_coral));
    for (final x in const [-3.6, 3.6]) {
      final eye = head + look + Offset(x, -1);
      if (_night > 0.6) {
        canvas.drawLine(
          eye + const Offset(-1.8, 0),
          eye + const Offset(1.8, 0),
          _line(paper, 1.3),
        );
      } else {
        canvas.drawCircle(eye, 1.5, _fill(paper));
      }
    }
    canvas.drawArc(
      Rect.fromCenter(
        center: head + look + const Offset(0, 2.4),
        width: 6,
        height: 4,
      ),
      0.2,
      pi - 0.4,
      false,
      _line(paper, 1.2),
    );
  }

  // Its sign, and the garden.

  void _sign() {
    for (final x in const [-58.0, 58.0]) {
      canvas.drawLine(Offset(x, 2), Offset(x, -70), _line(_darkWood, 6));
    }
    canvas
      ..drawRRect(
        RRect.fromLTRBR(-90, -166, 90, -52, const Radius.circular(9)),
        _fill(_teal),
      )
      ..drawRRect(
        RRect.fromLTRBR(-85, -161, 85, -57, const Radius.circular(6)),
        _fill(paper),
      );
    final robot = w.robot;
    final minutes = (w.time - robot.lastThrow) ~/ 60;
    _write('MINUTES WITHOUT', const Offset(0, -149), 12.5, _deepTeal);
    _write('A FLYING BALL', const Offset(0, -135), 12.5, _deepTeal);
    final digits = '$minutes'.padLeft(3, '0');
    for (var i = 0; i < 3; i++) {
      final x = (i - 1) * 33.0;
      canvas
        ..drawRRect(
          RRect.fromLTRBR(
            x - 14.5,
            -125,
            x + 14.5,
            -84,
            const Radius.circular(4),
          ),
          _fill(ink),
        )
        ..drawLine(
          Offset(x - 14.5, -104.5),
          Offset(x + 14.5, -104.5),
          _line(const Color(0xFF39406E), 1.4),
        );
      _write(digits[digits.length - 3 + i], Offset(x, -105), 31, _paleBrass);
    }
    _write(
      robot.throws == 0
          ? 'KEEP IT THAT WAY'
          : 'RESCUES SO FAR: ${robot.rescues}',
      const Offset(0, -71),
      11.5,
      _coral,
    );
    for (final x in const [-80.0, 80.0]) {
      for (final y in const [-156.0, -62.0]) {
        canvas.drawCircle(Offset(x, y), 2, _fill(const Color(0xFF8A7C6A)));
      }
    }
  }

  /// Every finished plan is a star above, and a flower down here.
  void _garden(double sign, double y) {
    final from = 26 * u, to = w.cx - w.topHalf - 30 * u;
    final grass = _line(const Color(0xFF4C8A73), 2 * u);
    final blades = Path();
    for (var i = 0; i < 34; i++) {
      final x = from + (to - from) * ((i * 0.618034) % 1);
      final sway = sin(w.time * 1.4 + x * 0.02) * 2 + w.ambience.wind * 5;
      for (final dx in const [-4.0, 0.0, 4.0]) {
        blades
          ..moveTo(x + dx * u, y + 8 * u)
          ..lineTo(x + (dx * 1.7 + sway) * u, y - (3 + (i % 3) * 3) * u);
      }
    }
    canvas.drawPath(blades, grass);

    final done = w.stars;
    final count = min(done.length, 40);
    for (var i = 0; i < max(count, 3); i++) {
      final isSprout = i >= count;
      final x = isSprout
          ? sign + (i - 1) * 46 * u
          : from + (to - from) * ((0.31 + i * 0.618034) % 1);
      final high = isSprout ? 11.0 : 26.0 + (i * 7 % 5) * 7;
      final sway = sin(w.time * 1.1 + i) * 2 + w.ambience.wind * 7;
      final root = Offset(x, y + (4 + i % 4 * 3) * u);
      final head = root + Offset(sway, -high) * u;
      canvas.drawPath(
        Path()
          ..moveTo(root.dx, root.dy)
          ..quadraticBezierTo(
            root.dx,
            (root.dy + head.dy) / 2,
            head.dx,
            head.dy,
          ),
        grass,
      );
      if (isSprout) {
        for (final s in const [-1, 1]) {
          canvas.drawOval(
            Rect.fromCenter(
              center: head + Offset(s * 4 * u, -1 * u),
              width: 8 * u,
              height: 4 * u,
            ),
            _fill(_leaf),
          );
        }
        continue;
      }
      final color = done[done.length - 1 - i].kind.color;
      final r = (5 + i % 3) * u;
      _lights.add(head, r * 3.6, color, 0.5 * _night);
      for (var k = 0; k < 6; k++) {
        canvas.drawCircle(
          head + Offset.fromDirection(k * pi / 3 + i, r * 0.75),
          r * 0.5,
          Paint()..color = color,
        );
      }
      canvas.drawCircle(head, r * 0.42, Paint()..color = _paleBrass);
    }
  }

  static final Map<(String, double), TextPainter> _texts = {};

  void _write(String text, Offset middle, double size, Color color) {
    if (_texts.length > 40) {
      for (final t in _texts.values) {
        t.dispose();
      }
      _texts.clear();
    }
    final painter = _texts.putIfAbsent(
      (text, size),
      () => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'DM Serif Display',
            fontSize: size,
            height: 1,
            letterSpacing: size < 20 ? 0.8 : 0,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
    painter.paint(
      canvas,
      middle - Offset(painter.width / 2, painter.height / 2),
    );
  }
}
