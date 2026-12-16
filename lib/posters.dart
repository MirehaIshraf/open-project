import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'model.dart';

const ink = Color(0xFF181A33);
const paper = Color(0xFFF2E8D5);
const _coral = Color(0xFFE8674A);
const _rust = Color(0xFFA8432F);
const _mustard = Color(0xFFE9B44C);
const _teal = Color(0xFF2F6F73);
const _blue = Color(0xFF5F87C4);
const _pink = Color(0xFFEF8E9C);
const _olive = Color(0xFF4B5532);

/// The poster of an orb: the one chosen, or one that always fits its id.
PosterArt posterOf(Orb o) {
  final chosen = o.poster;
  if (chosen != null) return chosen;
  var h = 5;
  for (final c in o.id.codeUnits) {
    h = (h * 33 + c) & 0x3fffffff;
  }
  return PosterArt.values[h % PosterArt.values.length];
}

/// Printed-paper texture, shared by the whole app.
abstract final class Grain {
  static ui.Image? _tile;

  static Future<void> load() async {
    const n = 192;
    final random = Random(3);
    final pixels = Uint8List(n * n * 4);
    for (var i = 0; i < n * n; i++) {
      final a = (pow(random.nextDouble(), 2.2) * 62).round();
      // Premultiplied: white grains carry their alpha, dark ones are zero.
      final v = random.nextBool() ? a : 0;
      pixels.setAll(i * 4, [v, v, v, a]);
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      n,
      n,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    _tile = await done.future;
  }

  static void paint(Canvas canvas, Rect area, {double strength = 1}) {
    final tile = _tile;
    if (tile == null) return;
    canvas.drawRect(
      area,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, strength)
        ..shader = ImageShader(
          tile,
          TileMode.repeated,
          TileMode.repeated,
          (Matrix4.identity()..scaleByDouble(0.6, 0.6, 1, 1)).storage,
        ),
    );
  }
}

class PosterView extends StatelessWidget {
  const PosterView(this.art, {super.key});
  final PosterArt art;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _PosterPainter(art), size: Size.infinite),
  );
}

class _PosterPainter extends CustomPainter {
  _PosterPainter(this.art);
  final PosterArt art;

  @override
  bool shouldRepaint(_PosterPainter old) => old.art != art;

  @override
  void paint(Canvas canvas, Size size) => paintPoster(canvas, size, art);
}

/// A poster as PNG bytes, for notifications.
Future<Uint8List> renderPoster(PosterArt art, Size size) async {
  final recorder = ui.PictureRecorder();
  paintPoster(Canvas(recorder), size, art);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.round(), size.height.round());
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// Someone small, seen from behind, with a long shadow.
void paintFigure(
  Canvas canvas,
  Offset feet,
  double height, {
  Color color = ink,
  Offset shadow = const Offset(1.9, 0.35),
}) {
  final h = height;
  canvas.drawPath(
    Path()..addPolygon([
      feet + Offset(-h * 0.08, 0),
      feet + Offset(h * 0.08, 0),
      feet + shadow * h + Offset(h * 0.05, h * 0.03),
      feet + shadow * h - Offset(h * 0.05, h * 0.03),
    ], true),
    Paint()..color = color.withValues(alpha: 0.4),
  );
  final fill = Paint()..color = color;
  canvas.drawCircle(feet - Offset(0, h * 0.9), h * 0.1, fill);
  canvas.drawPath(
    Path()
      ..moveTo(feet.dx - h * 0.05, feet.dy - h * 0.8)
      ..quadraticBezierTo(
        feet.dx - h * 0.17,
        feet.dy - h * 0.74,
        feet.dx - h * 0.17,
        feet.dy - h * 0.32,
      )
      ..lineTo(feet.dx - h * 0.09, feet.dy - h * 0.32)
      ..lineTo(feet.dx - h * 0.08, feet.dy)
      ..lineTo(feet.dx - h * 0.01, feet.dy)
      ..lineTo(feet.dx, feet.dy - h * 0.3)
      ..lineTo(feet.dx + h * 0.01, feet.dy)
      ..lineTo(feet.dx + h * 0.08, feet.dy)
      ..lineTo(feet.dx + h * 0.09, feet.dy - h * 0.32)
      ..lineTo(feet.dx + h * 0.17, feet.dy - h * 0.32)
      ..quadraticBezierTo(
        feet.dx + h * 0.17,
        feet.dy - h * 0.74,
        feet.dx + h * 0.05,
        feet.dy - h * 0.8,
      )
      ..close(),
    fill,
  );
}

void paintPoster(Canvas canvas, Size size, PosterArt art) {
  canvas.save();
  canvas.clipRect(Offset.zero & size);
  switch (art) {
    case PosterArt.dunes:
      _dunes(canvas, size);
    case PosterArt.doorway:
      _doorway(canvas, size);
    case PosterArt.eclipse:
      _eclipse(canvas, size);
    case PosterArt.orbit:
      _orbit(canvas, size);
    case PosterArt.arches:
      _arches(canvas, size);
    case PosterArt.twoSelves:
      _twoSelves(canvas, size);
    case PosterArt.stairs:
      _stairs(canvas, size);
    case PosterArt.voyage:
      _voyage(canvas, size);
  }
  Grain.paint(canvas, Offset.zero & size, strength: 0.65);
  canvas.restore();
}

Paint _fill(Color c) => Paint()..color = c;

void _ground(Canvas c, Size z, List<Color> colors) {
  c.drawRect(
    Offset.zero & z,
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, z.height), colors, [
        for (var i = 0; i < colors.length; i++) i / (colors.length - 1),
      ]),
  );
}

/// You have already come this far.
void _dunes(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [Color(0xFFF3C9B4), Color(0xFFF7E3C8)]);
  c.drawCircle(Offset(w * 0.64, h * 0.5), s * 0.25, _fill(_coral));
  c.drawCircle(Offset(w * 0.24, h * 0.2), s * 0.05, _fill(ink));
  c.drawPath(
    Path()
      ..moveTo(0, h * 0.62)
      ..cubicTo(w * 0.3, h * 0.46, w * 0.55, h * 0.62, w, h * 0.56)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close(),
    _fill(_mustard),
  );
  c.drawPath(
    Path()
      ..moveTo(0, h * 0.86)
      ..cubicTo(w * 0.35, h * 0.86, w * 0.6, h * 0.62, w, h * 0.74)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close(),
    _fill(_teal),
  );
  // Footprints leading up to where they stand.
  for (var i = 0; i < 9; i++) {
    final t = i / 9;
    c.drawCircle(
      Offset(
        w * (0.02 + 0.25 * t),
        h * (0.79 - 0.215 * t) + (i.isEven ? 2 : 0),
      ),
      s * 0.006,
      _fill(ink.withValues(alpha: 0.6)),
    );
  }
  paintFigure(c, Offset(w * 0.28, h * 0.568), s * 0.12);
}

/// The light is for you.
void _doorway(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [Color(0xFF12142B), Color(0xFF2B2A55)]);
  c.drawRect(Rect.fromLTRB(0, h * 0.68, w, h), _fill(const Color(0xFF0E1024)));
  final door = Rect.fromLTRB(
    w / 2 - s * 0.13,
    h * 0.68 - s * 0.46,
    w / 2 + s * 0.13,
    h * 0.68,
  );
  c.drawRect(
    door.inflate(s * 0.14),
    Paint()
      ..color = _mustard.withValues(alpha: 0.3)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.1),
  );
  c.drawPath(
    Path()..addPolygon([
      door.bottomLeft,
      door.bottomRight,
      Offset(w / 2 + s * 0.42, h),
      Offset(w / 2 - s * 0.42, h),
    ], true),
    Paint()
      ..shader = ui.Gradient.linear(door.bottomCenter, Offset(w / 2, h), [
        _mustard,
        _coral.withValues(alpha: 0.35),
      ]),
  );
  c.drawRect(
    door,
    Paint()
      ..shader = ui.Gradient.linear(
        door.topCenter,
        door.bottomCenter,
        const [_coral, _mustard, paper],
        const [0, 0.55, 1],
      ),
  );
  paintFigure(
    c,
    Offset(w / 2, h * 0.75),
    s * 0.2,
    shadow: const Offset(0, 1.3),
  );
}

/// Dark things pass. The light was behind them.
void _eclipse(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [Color(0xFF173F46), Color(0xFF2F7F7C)]);
  final o = Offset(w / 2, h * 0.42);
  final r = s * 0.27;
  c.drawCircle(
    o,
    r * 1.6,
    Paint()
      ..shader = ui.Gradient.radial(
        o,
        r * 1.6,
        [_coral.withValues(alpha: 0.85), _coral.withValues(alpha: 0)],
        [0.5, 1],
      ),
  );
  c.drawCircle(
    o,
    r,
    Paint()
      ..shader = ui.Gradient.radial(
        o,
        r,
        const [paper, _mustard, _coral],
        const [0, 0.6, 1],
      ),
  );
  c.drawCircle(o + Offset(r * 0.24, -r * 0.14), r * 0.84, _fill(ink));
  c.drawRect(Rect.fromLTRB(0, h * 0.74, w, h), _fill(const Color(0xFF102C33)));
  for (var i = 0; i < 6; i++) {
    final half = r * (1.05 - i * 0.15);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center:
              Offset(w / 2 + (i.isEven ? -1 : 1) * s * 0.02, 0) +
              Offset(0, h * (0.77 + i * 0.038)),
          width: half * 2,
          height: h * 0.014,
        ),
        Radius.circular(h * 0.01),
      ),
      _fill(Color.lerp(_mustard, _coral, i / 5)!),
    );
  }
}

/// Small things keep circling what matters.
void _orbit(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  c.drawRect(Offset.zero & z, _fill(paper));
  final o = Offset(w / 2, h / 2);
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(1, s * 0.005)
    ..color = ink;
  for (final r in const [0.24, 0.335, 0.43]) {
    c.drawCircle(o, s * r, line);
  }
  c.drawCircle(o, s * 0.16, _fill(_olive));
  c.drawCircle(o, s * 0.105, _fill(paper));
  c.drawCircle(o, s * 0.075, _fill(_coral));
  void planet(double r, double turn, double size, Color color) {
    final p = o + Offset(cos(turn), sin(turn)) * (s * r);
    c.drawCircle(p, s * (size + 0.014), _fill(paper));
    c.drawCircle(p, s * size, _fill(color));
  }

  planet(0.24, -0.7, 0.034, _pink);
  planet(0.335, 2.5, 0.05, _mustard);
  planet(0.43, 0.65, 0.04, _teal);
  planet(0.43, -2.2, 0.022, ink);
}

/// One more door inside every door.
void _arches(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  c.drawRect(Offset.zero & z, _fill(_coral));
  final floor = h * 0.8;
  const colors = [ink, _mustard, _teal, _pink, paper, _rust, ink];
  for (var i = 0; i < colors.length; i++) {
    final half = s * (0.37 - i * 0.05);
    final top = floor - s * (0.68 - i * 0.075);
    c.drawPath(
      Path()
        ..moveTo(w / 2 - half, floor)
        ..lineTo(w / 2 - half, top + half)
        ..arcToPoint(
          Offset(w / 2 + half, top + half),
          radius: Radius.circular(half),
        )
        ..lineTo(w / 2 + half, floor)
        ..close(),
      _fill(colors[i]),
    );
  }
  c.drawRect(Rect.fromLTRB(0, floor, w, h), _fill(const Color(0xFF7C2F27)));
  final ball = Offset(w / 2, floor + s * 0.02);
  c.drawOval(
    Rect.fromCenter(
      center: ball + Offset(s * 0.07, s * 0.05),
      width: s * 0.24,
      height: s * 0.025,
    ),
    _fill(ink.withValues(alpha: 0.5)),
  );
  c.drawCircle(
    ball,
    s * 0.052,
    Paint()
      ..shader = ui.Gradient.radial(
        ball - Offset(s * 0.02, s * 0.02),
        s * 0.08,
        const [paper, _mustard],
      ),
  );
}

/// Who you are, who you could be, and where they meet.
void _twoSelves(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  c.drawRect(Offset.zero & z, _fill(const Color(0xFFE6E0EA)));
  final r = s * 0.29;
  final left = Offset(w / 2 - r * 0.56, h / 2);
  final right = Offset(w / 2 + r * 0.56, h / 2);
  c.drawCircle(left, r, _fill(_coral));
  c.drawCircle(
    right,
    r,
    Paint()
      ..color = _blue
      ..blendMode = BlendMode.multiply,
  );
  // Two closed eyes and one shared smile: the circles form a face.
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = s * 0.011
    ..color = ink;
  for (final side in const [-1.0, 1.0]) {
    c.drawArc(
      Rect.fromCenter(
        center: Offset(w / 2 + side * r * 0.95, h / 2 - r * 0.08),
        width: r * 0.36,
        height: r * 0.26,
      ),
      0,
      pi,
      false,
      line,
    );
  }
  c.drawCircle(Offset(w / 2, h / 2), s * 0.032, _fill(_mustard));
}

/// Nobody jumps to the moon.
void _stairs(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [Color(0xFFE9B44C), Color(0xFFEFCB80)]);
  c.drawCircle(Offset(w * 0.78, h * 0.24), s * 0.15, _fill(paper));
  const steps = 8;
  final path = Path()..moveTo(0, h);
  for (var i = 0; i < steps; i++) {
    final y = h * (0.93 - i * 0.073);
    path
      ..lineTo(w * i / steps, y)
      ..lineTo(w * (i + 1) / steps, y);
  }
  c.drawPath(
    path
      ..lineTo(w, h)
      ..close(),
    _fill(ink),
  );
  for (var i = 0; i < steps; i++) {
    c.drawRect(
      Rect.fromLTWH(
        w * i / steps,
        h * (0.93 - i * 0.073),
        w / steps,
        h * 0.014,
      ),
      _fill(i.isEven ? _coral : _pink),
    );
  }
  paintFigure(
    c,
    Offset(w * 2.5 / steps, h * (0.93 - 2 * 0.073)),
    s * 0.17,
    color: _rust,
    shadow: Offset.zero,
  );
}

/// A paper boat is still a boat.
void _voyage(Canvas c, Size z) {
  final w = z.width, h = z.height, s = z.shortestSide;
  _ground(c, z, const [Color(0xFFF2E8D5), Color(0xFFE6CDB8)]);
  c.drawCircle(Offset(w * 0.5, h * 0.36), s * 0.23, _fill(_pink));
  void wave(double y, Color color, double phase) {
    final path = Path()..moveTo(0, h);
    for (var i = 0; i <= 40; i++) {
      final t = i / 40;
      path.lineTo(w * t, h * (y + 0.022 * sin(t * 2.6 * pi + phase)));
    }
    c.drawPath(
      path
        ..lineTo(w, h)
        ..close(),
      _fill(color),
    );
  }

  wave(0.6, _blue, 0);
  final b = Offset(w * 0.5, h * 0.68);
  Path poly(List<Offset> points) =>
      Path()..addPolygon([for (final p in points) b + p * s], true);
  c.drawPath(
    poly(const [Offset(0, -0.25), Offset(0.12, -0.06), Offset(-0.12, -0.06)]),
    _fill(Colors.white),
  );
  c.drawPath(
    poly(const [Offset(0, -0.25), Offset(0.12, -0.06), Offset(0, -0.06)]),
    _fill(const Color(0xFFDCD3C4)),
  );
  c.drawPath(
    poly(const [
      Offset(-0.22, -0.1),
      Offset(0, -0.06),
      Offset(0.22, -0.1),
      Offset(0.13, 0.04),
      Offset(-0.13, 0.04),
    ]),
    _fill(paper),
  );
  c.drawPath(
    poly(const [
      Offset(0, -0.06),
      Offset(0.22, -0.1),
      Offset(0.13, 0.04),
      Offset(0, 0.04),
    ]),
    _fill(const Color(0xFFCDBFA8)),
  );
  wave(0.71, _teal, 2);
  wave(0.84, ink, 4);
}

/// The same eight ideas, small enough to live behind a face on a ball.
void paintBallMotif(
  Canvas c,
  double r,
  PosterArt art,
  Color light,
  Color dark,
) {
  final soft = Paint()..color = light.withValues(alpha: 0.4);
  final deep = Paint()..color = dark.withValues(alpha: 0.2);
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = r * 0.035
    ..color = dark.withValues(alpha: 0.28);
  final o = Offset(0, -r * 0.32);
  switch (art) {
    case PosterArt.dunes:
      c.drawCircle(Offset(r * 0.52, -r * 0.58), r * 0.17, soft);
      c.drawPath(
        Path()
          ..moveTo(-r, -r * 0.05)
          ..quadraticBezierTo(-r * 0.3, -r * 0.4, r, r * 0.1)
          ..lineTo(r, r)
          ..lineTo(-r, r)
          ..close(),
        deep,
      );
    case PosterArt.doorway:
      c.drawRect(Rect.fromLTRB(-r * 0.46, -r * 0.74, r * 0.46, r), soft);
    case PosterArt.eclipse:
      c.drawCircle(o, r * 0.6, soft);
      c.drawCircle(Offset(r * 0.14, -r * 0.4), r * 0.5, soft);
    case PosterArt.orbit:
      c.drawCircle(o, r * 0.52, line);
      c.drawCircle(o, r * 0.74, line);
      c.drawCircle(o + Offset(r * 0.42, -r * 0.31), r * 0.08, soft);
    case PosterArt.arches:
      for (final k in const [0.78, 0.54]) {
        c.drawPath(
          Path()
            ..moveTo(-r * k, r)
            ..lineTo(-r * k, o.dy + r * 0.2)
            ..arcToPoint(
              Offset(r * k, o.dy + r * 0.2),
              radius: Radius.circular(r * k),
            )
            ..lineTo(r * k, r)
            ..close(),
          k > 0.6 ? deep : soft,
        );
      }
    case PosterArt.twoSelves:
      c.drawCircle(Offset(-r * 0.36, -r * 0.3), r * 0.5, soft);
      c.drawCircle(Offset(r * 0.36, -r * 0.3), r * 0.5, deep);
    case PosterArt.stairs:
      for (var i = 0; i < 4; i++) {
        c.drawRect(
          Rect.fromLTRB(r * (i * 0.46 - 0.9), -r * (i * 0.2 - 0.02), r, r),
          Paint()..color = dark.withValues(alpha: 0.09),
        );
      }
    case PosterArt.voyage:
      for (var i = 0; i < 3; i++) {
        final path = Path();
        for (var k = 0; k <= 16; k++) {
          final x = r * (k / 8 - 1);
          final y = r * (-0.62 + i * 0.3 + 0.06 * sin(k * 0.9 + i));
          k == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
        }
        c.drawPath(path, line);
      }
  }
}

/// Returns the chosen poster, or null when dismissed.
Future<PosterArt?> pickPoster(BuildContext context, PosterArt current) {
  return showModalBottomSheet<PosterArt>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: ink,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        children: [
          Text(
            'Pick what it feels like',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 18),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
            children: [
              for (final art in PosterArt.values)
                Semantics(
                  button: true,
                  selected: art == current,
                  label: '${art.label} poster',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context, art),
                    child: Container(
                      foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: art == current
                            ? Border.all(color: paper, width: 3)
                            : null,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: PosterView(art),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
