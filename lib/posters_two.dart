part of 'posters.dart';

/// The part that shows is fed by the part that does not.
void _bloom(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [paper, Color(0xFFDDE3C8)]);
  final soil = h * 0.64;
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = s * 0.018;
  c.drawRect(Rect.fromLTRB(0, soil, w, h), _fill(const Color(0xFF4A2A2A)));
  const roots = [(-0.2, 0.2), (-0.08, 0.28), (0.07, 0.3), (0.21, 0.19)];
  for (final (x, y) in roots) {
    c.drawPath(
      Path()
        ..moveTo(w / 2, soil)
        ..quadraticBezierTo(
          w / 2 + s * x * 0.2,
          soil + s * y * 0.7,
          w / 2 + s * x,
          soil + s * y,
        ),
      line..color = _mustard,
    );
  }
  final top = Offset(w / 2, soil - s * 0.36);
  c.drawLine(Offset(w / 2, soil), top, line..color = _olive);
  for (final side in const [-1.0, 1.0]) {
    final tip = Offset(w / 2 + side * s * 0.21, soil - s * 0.21);
    c.drawPath(
      Path()
        ..moveTo(w / 2, soil - s * 0.06)
        ..quadraticBezierTo(
          w / 2 + side * s * 0.04,
          soil - s * 0.2,
          tip.dx,
          tip.dy,
        )
        ..quadraticBezierTo(
          w / 2 + side * s * 0.17,
          soil - s * 0.05,
          w / 2,
          soil - s * 0.06,
        ),
      _fill(side < 0 ? _teal : _olive),
    );
  }
  for (var k = 0; k < 8; k++) {
    final a = k * pi / 4;
    c.drawCircle(
      top + Offset(cos(a), sin(a)) * (s * 0.1),
      s * 0.062,
      _fill(_coral),
    );
  }
  c.drawCircle(top, s * 0.065, _fill(_mustard));
}

/// Someone stands here because they kept going.
void _summit(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [_blue, Color(0xFFF3C9B4)]);
  c.drawCircle(Offset(w * 0.5, h * 0.4), s * 0.27, _fill(_mustard));
  void peak(double x, double y, double half, Color light, Color dark) {
    final tip = Offset(w * x, h * y);
    final left = Offset(tip.dx - s * half, h);
    final fold = Offset(tip.dx + s * half * 0.2, h);
    final right = Offset(tip.dx + s * half, h);
    c.drawPath(Path()..addPolygon([tip, left, right], true), _fill(light));
    c.drawPath(Path()..addPolygon([tip, fold, right], true), _fill(dark));
  }

  peak(0.2, 0.58, 0.5, _pink, _coral);
  peak(0.84, 0.53, 0.55, _teal, const Color(0xFF1F4D55));
  peak(0.5, 0.37, 0.52, const Color(0xFF3A3560), ink);
  paintFigure(c, Offset(w * 0.5, h * 0.378), s * 0.13, shadow: Offset.zero);
}

/// Less of it shows tonight. None of it is gone.
void _phases(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [Color(0xFF14163A), Color(0xFF3A2C5E)]);
  Path disc(Offset o, double r) =>
      Path()..addOval(Rect.fromCircle(center: o, radius: r));
  for (var t = -2; t <= 2; t++) {
    final o = Offset(w / 2 + t * s * 0.185, h * 0.43 + t * t * s * 0.045);
    final r = s * (0.105 - t.abs() * 0.016);
    c.drawCircle(o, r, _fill(const Color(0xFF4E4580)));
    // Crescents outside, nearly full next to the middle.
    final lit = switch (t.abs()) {
      0 => disc(o, r),
      1 => Path.combine(
        PathOperation.intersect,
        disc(o, r),
        disc(o - Offset(t * r * 0.45, 0), r),
      ),
      _ => Path.combine(
        PathOperation.difference,
        disc(o, r),
        disc(o + Offset(t.sign * r * 0.6, 0), r),
      ),
    };
    c.drawPath(lit, _fill(t == 0 ? _mustard : paper));
  }
  c.drawPath(
    Path()
      ..moveTo(0, h * 0.84)
      ..quadraticBezierTo(w * 0.5, h * 0.7, w, h * 0.84)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close(),
    _fill(_coral),
  );
  paintFigure(
    c,
    Offset(w * 0.5, h * 0.775),
    s * 0.13,
    shadow: const Offset(0.3, 0.7),
  );
}

/// Let something go and see what happens.
void _balloon(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [Color(0xFF8FB4DC), paper]);
  void cloud(double x, double y, double k) {
    for (final (dx, r) in const [(-0.1, 0.05), (0.0, 0.075), (0.1, 0.05)]) {
      c.drawCircle(
        Offset(w * x + s * dx * k, h * y),
        s * r * k,
        _fill(Colors.white),
      );
    }
  }

  cloud(0.16, 0.32, 0.9);
  cloud(0.86, 0.66, 1.2);
  final o = Offset(w / 2, h * 0.39);
  final r = s * 0.25;
  final neck = o.dy + r * 1.35;
  c.save();
  c.clipPath(
    Path()
      ..moveTo(o.dx - r * 0.28, neck)
      ..cubicTo(
        o.dx - r * 0.5,
        o.dy + r * 0.9,
        o.dx - r,
        o.dy + r * 0.6,
        o.dx - r,
        o.dy,
      )
      ..arcToPoint(Offset(o.dx + r, o.dy), radius: Radius.circular(r))
      ..cubicTo(
        o.dx + r,
        o.dy + r * 0.6,
        o.dx + r * 0.5,
        o.dy + r * 0.9,
        o.dx + r * 0.28,
        neck,
      )
      ..close(),
  );
  const stripes = [_coral, _mustard, paper, _pink, _teal];
  for (var k = 0; k < 5; k++) {
    c.drawRect(
      Rect.fromLTWH(o.dx - r + r * 0.4 * k, o.dy - r, r * 0.41, r * 2.4),
      _fill(stripes[k]),
    );
  }
  c.restore();
  final rope = Paint()
    ..strokeWidth = s * 0.006
    ..color = ink;
  for (final side in const [-1.0, 1.0]) {
    c.drawLine(
      Offset(o.dx + side * r * 0.26, neck),
      Offset(o.dx + side * r * 0.18, o.dy + r * 1.62),
      rope,
    );
  }
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(o.dx - r * 0.22, o.dy + r * 1.62, r * 0.44, r * 0.32),
      Radius.circular(r * 0.07),
    ),
    _fill(_rust),
  );
}

/// Every ring has a way through.
void _labyrinth(Canvas c, Size z) {
  final s = z.shortestSide;
  c.drawRect(Offset.zero & z, _fill(_teal));
  final o = z.center(Offset.zero);
  c.drawCircle(o, s * 0.43, _fill(paper));
  const gaps = [1.2, -0.6, 2.6, 0.3, -2.2];
  for (var k = 0; k < 5; k++) {
    final r = s * (0.39 - k * 0.067);
    final gap = 0.075 * s / r;
    c.drawArc(
      Rect.fromCircle(center: o, radius: r),
      gaps[k] + gap,
      2 * pi - gap * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = s * 0.022
        ..color = ink,
    );
  }
  c.drawCircle(o, s * 0.055, _fill(_coral));
  c.drawCircle(
    o + Offset(cos(1.2), sin(1.2)) * (s * 0.39),
    s * 0.026,
    _fill(_mustard),
  );
}

/// It does not chase the boats.
void _lighthouse(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [Color(0xFF14163A), Color(0xFF2F5F73)]);
  final lamp = Offset(w * 0.5, h * 0.3);
  for (final side in const [-1.0, 1.0]) {
    final far = w * (0.5 + side * 0.62);
    c.drawPath(
      Path()
        ..addPolygon([lamp, Offset(far, h * 0.1), Offset(far, h * 0.46)], true),
      Paint()
        ..shader = ui.Gradient.linear(lamp, Offset(far, h * 0.28), [
          _mustard.withValues(alpha: 0.9),
          _mustard.withValues(alpha: 0.06),
        ]),
    );
  }
  final top = lamp.dy + s * 0.05, base = h * 0.8;
  for (var k = 0; k < 6; k++) {
    double y(int i) => top + (base - top) * i / 6;
    double half(int i) => s * (0.068 + 0.042 * i / 6);
    c.drawPath(
      Path()..addPolygon([
        Offset(lamp.dx - half(k), y(k)),
        Offset(lamp.dx + half(k), y(k)),
        Offset(lamp.dx + half(k + 1), y(k + 1) + 0.5),
        Offset(lamp.dx - half(k + 1), y(k + 1) + 0.5),
      ], true),
      _fill(k.isEven ? paper : _coral),
    );
  }
  c.drawRect(
    Rect.fromCenter(center: lamp, width: s * 0.1, height: s * 0.1),
    _fill(_mustard),
  );
  c.drawPath(
    Path()..addPolygon([
      lamp + Offset(-s * 0.08, -s * 0.05),
      lamp + Offset(s * 0.08, -s * 0.05),
      lamp + Offset(0, -s * 0.13),
    ], true),
    _fill(_rust),
  );
  c.drawPath(
    Path()
      ..moveTo(0, h * 0.82)
      ..quadraticBezierTo(w * 0.5, h * 0.72, w, h * 0.84)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close(),
    _fill(ink),
  );
}

/// Still walking. That counts.
void _rain(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [Color(0xFF7E97B8), Color(0xFFC9D3DC)]);
  final drop = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = s * 0.008
    ..color = const Color(0xCCFFFFFF);
  for (var k = 0; k < 60; k++) {
    final p = Offset(
      w * ((k * 0.618034) % 1),
      h * 0.84 * ((k * 0.7548777) % 1),
    );
    c.drawLine(p, p + Offset(-s * 0.018, s * 0.06), drop);
  }
  c.drawRect(Rect.fromLTRB(0, h * 0.82, w, h), _fill(const Color(0xFF3A4668)));
  final feet = Offset(w / 2, h * 0.86);
  final edge = feet.dy - s * 0.38;
  final r = s * 0.24;
  c.drawLine(
    Offset(w / 2, edge),
    feet - Offset(0, s * 0.16),
    Paint()
      ..strokeWidth = s * 0.012
      ..color = ink,
  );
  final shade = Path()
    ..moveTo(w / 2 - r, edge)
    ..arcToPoint(Offset(w / 2 + r, edge), radius: Radius.circular(r));
  for (var k = 2; k >= 0; k--) {
    shade.arcToPoint(
      Offset(w / 2 - r + r * 2 / 3 * k, edge),
      radius: Radius.circular(r * 0.42),
      clockwise: false,
    );
  }
  c.drawPath(shade..close(), _fill(_coral));
  paintFigure(c, feet, s * 0.32, shadow: const Offset(0, 0.35));
}

/// The one below is taller than you think.
void _mirror(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  final line = h * 0.46;
  final o = Offset(w / 2, line);
  c.drawRect(Offset.zero & z, _fill(_pink));
  c.drawCircle(o, s * 0.3, _fill(paper));
  c.save();
  c.clipRect(Rect.fromLTRB(0, line, w, h));
  c.drawRect(Offset.zero & z, _fill(const Color(0xFF2B2A55)));
  c.drawCircle(o, s * 0.3, _fill(const Color(0xFF6C62A8)));
  c.translate(o.dx, o.dy);
  c.scale(1, -1);
  paintFigure(c, Offset.zero, s * 0.44, color: _mustard, shadow: Offset.zero);
  c.restore();
  paintFigure(c, o, s * 0.22, shadow: Offset.zero);
}
