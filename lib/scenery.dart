import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'ambience.dart';
import 'posters.dart';

/// Sky colours through the day: top, middle, low, horizon.
const _skies = [
  (
    0.0,
    [
      Color(0xFF0B0D22),
      Color(0xFF171A42),
      Color(0xFF2C2A5E),
      Color(0xFF54407A),
    ],
  ),
  (
    4.5,
    [
      Color(0xFF101233),
      Color(0xFF2A2A62),
      Color(0xFF5A4480),
      Color(0xFFA5668C),
    ],
  ),
  (
    6.0,
    [
      Color(0xFF2B3A78),
      Color(0xFF7A5C96),
      Color(0xFFE08A7E),
      Color(0xFFF7C07A),
    ],
  ),
  (
    8.0,
    [
      Color(0xFF2F6396),
      Color(0xFF5C93BE),
      Color(0xFFA9CBD2),
      Color(0xFFF3DDB4),
    ],
  ),
  (
    12.0,
    [
      Color(0xFF2A6AA6),
      Color(0xFF4C92C6),
      Color(0xFF8CC3DC),
      Color(0xFFD6E7DF),
    ],
  ),
  (
    16.0,
    [
      Color(0xFF2F639B),
      Color(0xFF6A97BC),
      Color(0xFFD9C19C),
      Color(0xFFF2BE7C),
    ],
  ),
  (
    18.0,
    [
      Color(0xFF2A2A66),
      Color(0xFF7B3F73),
      Color(0xFFD9644F),
      Color(0xFFF4A65A),
    ],
  ),
  (
    19.5,
    [
      Color(0xFF14163C),
      Color(0xFF3A2A62),
      Color(0xFF7E3F66),
      Color(0xFFD0714F),
    ],
  ),
  (
    21.5,
    [
      Color(0xFF0B0D22),
      Color(0xFF1B1C48),
      Color(0xFF3A2C60),
      Color(0xFF7A4468),
    ],
  ),
  (
    24.0,
    [
      Color(0xFF0B0D22),
      Color(0xFF171A42),
      Color(0xFF2C2A5E),
      Color(0xFF54407A),
    ],
  ),
];

/// Land colours of a season, from the horizon towards you.
List<Color> _land(Season s) => switch (s) {
  Season.winter => const [
    Color(0xFFC3CCE0),
    Color(0xFFA3AFCF),
    Color(0xFF7F8CB5),
    Color(0xFF59648F),
  ],
  Season.spring => const [
    Color(0xFFE79AA4),
    Color(0xFF8DB580),
    Color(0xFF4F8F78),
    Color(0xFF2F6468),
  ],
  Season.summer => const [
    Color(0xFFD9B050),
    Color(0xFF6FA06A),
    Color(0xFF39806F),
    Color(0xFF265A60),
  ],
  Season.autumn => const [
    Color(0xFFE9A04C),
    Color(0xFFCB6440),
    Color(0xFFA0443F),
    Color(0xFF6E3048),
  ],
};

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t.clamp(0, 1))!;

/// Paints everything around the bucket except the stars.
class Scenery {
  Scenery(this.canvas, this.size, this.a, this.time, this.tilt);

  final Canvas canvas;
  final Size size;
  final Ambience a;
  final double time;
  final Offset tilt;

  double get w => size.width;
  double get h => size.height;

  /// Where wonders walk: just above the far rim of the bucket.
  static double ridge(Size size, double x) =>
      size.height * (0.392 + 0.009 * sin(x / size.width * 5 + 0.6));

  /// The small one on the hill who watches it all.
  static Offset watcher(Size size, Offset tilt) => Offset(
    size.width * 0.94 + tilt.dx * 10,
    size.height * (0.645 + 0.02 * sin(0.94 * 3.6 + 0.4)) + 3,
  );

  /// Trees on the horizon: place, height, kind, and whether a cyclone
  /// pulls them out. The gaps leave room for wonders to stand.
  static const treeSpots = [
    (0.02, 44.0, 0, false),
    (0.085, 58.0, 1, true),
    (0.15, 34.0, 2, false),
    (0.205, 27.0, 0, true),
    (0.43, 22.0, 2, false),
    (0.505, 29.0, 0, true),
    (0.56, 20.0, 2, true),
    (0.80, 30.0, 0, false),
    (0.855, 46.0, 2, true),
    (0.91, 60.0, 1, false),
    (0.975, 40.0, 0, true),
  ];

  void trees() {
    for (final (i, (x, height, kind, loose)) in treeSpots.indexed) {
      if (loose && a.blow > 0) continue;
      final at = Offset(x * w, ridge(size, x * w) + 3);
      canvas.save();
      canvas.translate(at.dx, at.dy);
      tree(canvas, a, time, i, height * h / 850, kind);
      canvas.restore();
    }
  }

  /// One tree with its roots at the origin, leaning with the wind.
  static void tree(
    Canvas c,
    Ambience a,
    double time,
    int seed,
    double height,
    int kind,
  ) {
    final bend =
        a.wind * 0.55 +
        sin(time * (1.1 + a.wind.abs() * 5) + seed) *
            (0.02 + 0.09 * a.wind.abs());
    Color lit(Color color) {
      final snowy = a.weather == Weather.snow ? a.amount * 0.45 : 0.0;
      return _mix(
        _mix(color, Colors.white, snowy),
        const Color(0xFF1D1A42),
        a.night * 0.55,
      );
    }

    final leaves = switch (a.season) {
      Season.winter => const [Color(0xFF5E8A86), Color(0xFF47706F)],
      Season.spring => const [Color(0xFFF08FA0), Color(0xFF5C9C76)],
      Season.summer => const [Color(0xFF3F8C62), Color(0xFF2C6E5B)],
      Season.autumn => const [Color(0xFFE0863C), Color(0xFFB94A37)],
    };
    final leaf = Paint()..color = lit(leaves[seed % 2]);
    final shade = Paint()
      ..color = _mix(lit(leaves[seed % 2]), const Color(0xFF181A33), 0.22);
    final wood = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = height * 0.075
      ..color = lit(const Color(0xFF6E4638));
    // The trunk curves, so the crown moves most.
    Offset up(double t) => Offset(sin(bend * t) * height * t, -height * t);
    void trunk(double to) {
      final path = Path()..moveTo(0, 0);
      for (var i = 1; i <= 5; i++) {
        final p = up(to * i / 5);
        path.lineTo(p.dx, p.dy);
      }
      c.drawPath(path, wood);
    }

    switch (kind) {
      case 0:
        trunk(0.6);
        for (final (dx, t, r) in const [
          (-0.2, 0.62, 0.21),
          (0.2, 0.6, 0.22),
          (0.0, 0.8, 0.26),
        ]) {
          c.drawCircle(up(t) + Offset(dx * height, 0), r * height, leaf);
        }
        c.drawCircle(up(0.58) + Offset(height * 0.08, 0), height * 0.15, shade);
      case 1:
        // A palm: long fronds that stream in the wind.
        wood.strokeWidth = height * 0.05;
        trunk(0.85);
        final crown = up(0.85);
        for (var i = 0; i < 7; i++) {
          final angle = -pi * (0.02 + 0.96 * i / 6) + bend * 1.1;
          final tip =
              crown +
              Offset(cos(angle), sin(angle) * 0.55 + 0.16) * height * 0.36;
          final mid =
              crown + Offset(cos(angle), sin(angle) - 0.35) * height * 0.22;
          c.drawPath(
            Path()
              ..moveTo(crown.dx, crown.dy)
              ..quadraticBezierTo(
                mid.dx,
                mid.dy - height * 0.03,
                tip.dx,
                tip.dy,
              )
              ..quadraticBezierTo(
                mid.dx,
                mid.dy + height * 0.07,
                crown.dx,
                crown.dy,
              ),
            i.isEven ? leaf : shade,
          );
        }
      default:
        // A slim poplar.
        trunk(0.4);
        final low = up(0.14), mid = up(0.5), top = up(1);
        c.drawPath(
          Path()
            ..moveTo(low.dx, low.dy)
            ..quadraticBezierTo(mid.dx - height * 0.3, mid.dy, top.dx, top.dy)
            ..quadraticBezierTo(mid.dx + height * 0.3, mid.dy, low.dx, low.dy),
          leaf,
        );
    }
  }

  List<Color> get _sky {
    var i = 0;
    while (a.hour > _skies[i + 1].$1) {
      i++;
    }
    final (from, below) = _skies[i];
    final (to, above) = _skies[i + 1];
    final t = (a.hour - from) / (to - from);
    final grey = switch (a.weather) {
      Weather.cyclone => 0.8,
      Weather.storm => 0.6,
      Weather.thunder => 0.5,
      Weather.rain => 0.45,
      Weather.snow || Weather.mist => 0.25,
      _ => 0.0,
    };
    final cloud = _mix(
      a.weather == Weather.cyclone
          ? const Color(0xFF66756E)
          : const Color(0xFF6C7C93),
      const Color(0xFF23243F),
      a.night,
    );
    return [
      for (var k = 0; k < 4; k++)
        _mix(_mix(below[k], above[k], t), cloud, grey * a.amount),
    ];
  }

  void sky() {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h * 0.42),
          _sky,
          const [0, 0.42, 0.78, 1],
        ),
    );
  }

  void sunAndMoon() {
    Offset path(double t) => Offset(
      w * (-0.05 + 1.1 * t) + tilt.dx * 8,
      h * (0.41 - 0.29 * sin(pi * t)),
    );
    // Storm clouds cover most of their light.
    final light = a.isOvercast ? 1 - 0.72 * a.amount : 1.0;
    if (a.hour > 5.6 && a.hour < 18.4) {
      final p = path((a.hour - 5.6) / 12.8);
      final low = (a.hour - 12).abs() / 6.4;
      final color = _mix(
        const Color(0xFFFFE3A0),
        const Color(0xFFEF7A4F),
        low * low * low,
      );
      _glow(p, 90, color, 0.55 * light);
      canvas.drawCircle(p, 23, Paint()..color = color.withValues(alpha: light));
    } else {
      final t = ((a.hour - 18.4) % 24) / 11.2;
      final p = path(t);
      const r = 19.0;
      _glow(p, 70, const Color(0xFFDCD6FF), 0.3 * light);
      canvas.drawCircle(
        p,
        r,
        Paint()..color = const Color(0xFF34345F).withValues(alpha: light),
      );
      canvas.drawPath(
        _moon(p, r, a.moonPhase),
        Paint()..color = const Color(0xFFF6EDD9).withValues(alpha: light),
      );
    }
  }

  /// The lit part of the moon, as it looks tonight.
  static Path _moon(Offset c, double r, double phase) {
    final edge = cos(2 * pi * phase);
    final waxing = phase < 0.5;
    const n = 24;
    Offset at(double k, double angle) =>
        c + Offset(k * cos(angle), sin(angle)) * r;
    return Path()..addPolygon([
      for (var i = 0; i <= n; i++) at(waxing ? 1 : -1, pi * (i / n - 0.5)),
      for (var i = n; i >= 0; i--)
        at(waxing ? edge : -edge, pi * (i / n - 0.5)),
    ], true);
  }

  void _glow(Offset p, double r, Color color, double alpha) =>
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..shader = ui.Gradient.radial(p, r, [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ]),
      );

  void clouds() {
    final heavy = switch (a.weather) {
      Weather.storm || Weather.thunder || Weather.cyclone => 0.95,
      Weather.rain => 0.85,
      Weather.snow => 0.6,
      Weather.wind => 0.35,
      Weather.mist => 0.5,
      _ => 0.0,
    };
    final quiet = a.weather == Weather.still ? 1 - a.amount : 1;
    final alpha = (0.16 + heavy * a.amount * 0.6) * quiet;
    final color = _mix(
      _mix(const Color(0xFFF7F0E4), const Color(0xFF7D8BA3), heavy * a.amount),
      const Color(0xFF3A3A66),
      a.night * 0.85,
    );
    final paint = Paint()..color = color.withValues(alpha: alpha);
    for (var i = 0; i < 5; i++) {
      final s = 0.7 + (i * 0.37) % 0.6;
      final span = w + 220;
      final x =
          (i * 0.618 * span +
                  (a.drift * (30 + 12 * i) + a.away * 60) +
                  tilt.dx * 12 * s) %
              span -
          110;
      final y = h * (0.12 + 0.2 * ((i * 0.755) % 1));
      final cloud = Path()..fillType = PathFillType.nonZero;
      for (final (dx, dy, r) in const [
        (-38.0, 2.0, 14.0),
        (-16.0, -8.0, 21.0),
        (12.0, -5.0, 18.0),
        (36.0, 3.0, 13.0),
      ]) {
        cloud.addOval(
          Rect.fromCircle(
            center: Offset(x + dx * s, y + dy * s),
            radius: r * s,
          ),
        );
      }
      cloud.addRRect(
        RRect.fromLTRBR(
          x - 52 * s,
          y,
          x + 49 * s,
          y + 16 * s,
          Radius.circular(8 * s),
        ),
      );
      canvas.drawPath(cloud, paint);
    }
    if (a.flash > 0.02) _lightning();
  }

  void _lightning() {
    // One soft glow and a bolt: never a strobe.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Color.fromRGBO(220, 220, 255, 0.2 * a.flash),
    );
    final random = Random(a.boltSeed);
    var p = Offset(w * (0.15 + 0.7 * random.nextDouble()), h * 0.16);
    final bolt = Path()..moveTo(p.dx, p.dy);
    while (p.dy < h * 0.4) {
      p += Offset(
        (random.nextDouble() - 0.5) * 44,
        14 + random.nextDouble() * 16,
      );
      bolt.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      bolt,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round
        ..color = Color.fromRGBO(255, 244, 214, min(1, a.flash * 1.4)),
    );
  }

  List<Color> get _ground {
    final snow = a.weather == Weather.snow ? a.amount * 0.35 : 0.0;
    final dusk =
        exp(-pow((a.hour - 18) / 1.6, 2)) + exp(-pow((a.hour - 6) / 1.2, 2));
    return [
      for (final (i, c) in _land(a.season).indexed)
        _mix(
          _mix(
            _mix(c, const Color(0xFFF4F1EC), snow),
            const Color(0xFFC2533F),
            dusk * 0.45,
          ),
          const Color(0xFF1C1840),
          a.night * (0.5 + i * 0.07),
        ),
    ];
  }

  void land() {
    final colors = _ground;
    Path hill(double Function(double x) y) {
      final path = Path()..moveTo(-12, h);
      for (var i = 0; i <= 28; i++) {
        final x = -12 + (w + 24) * i / 28;
        path.lineTo(x, y(x));
      }
      return path
        ..lineTo(w + 12, h)
        ..close();
    }

    double wave(double x, double at, double size, double turns, double shift) =>
        h * (at + size * sin(x / w * turns + shift));
    canvas.drawPath(hill((x) => ridge(size, x)), Paint()..color = colors[0]);
    // Nearer hills slide further, so the land has depth when you tilt.
    final layers = <(double Function(double), double)>[
      ((x) => wave(x, 0.505, 0.018, 4.2, 2.4), 5),
      ((x) => wave(x, 0.645, 0.02, 3.6, 0.4), 10),
      ((x) => wave(x, 0.77, 0.018, 3.8, 3.2), 15),
    ];
    for (final (i, (y, slide)) in layers.indexed) {
      canvas.drawPath(
        hill((x) => y(x - tilt.dx * slide)),
        Paint()..color = colors[i + 1],
      );
      if (i == 1 && a.blow == 0) {
        paintFigure(
          canvas,
          watcher(size, tilt),
          30,
          shadow: const Offset(-1.2, 0.5),
        );
      }
    }
    _growth(layers);
    canvas.drawPath(
      hill((x) => wave(x, 0.872, 0.014, 4, 1.2)),
      Paint()..color = _mix(const Color(0xFF2A1B38), colors[3], 0.12),
    );
  }

  /// What the season grows: bare twigs, flowers, or tall white grass.
  void _growth(List<(double Function(double), double)> layers) {
    for (var i = 0; i < 26; i++) {
      final (y, slide) = layers[i % 3];
      final x = (i * 0.618034 % 1) * w;
      final foot = Offset(x + tilt.dx * slide, y(x) + 6 + (i * 7) % 18);
      final size = 5.0 + i % 3 * 2 + (i % 3) * 1.5;
      final sway =
          sin(time * (1.3 + a.wind.abs() * 5) + i) * (1.6 + a.wind.abs() * 2) +
          tilt.dx * 3 +
          a.wind * size;
      final tip = foot + Offset(sway, -size * 1.7);
      final stem = Paint()
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round
        ..color = _mix(
          const Color(0xFF2D4B45),
          const Color(0xFF15132E),
          a.night * 0.6,
        );
      Color lit(Color c) => _mix(c, const Color(0xFF2A2650), a.night * 0.5);
      switch (a.season) {
        case Season.winter:
          if (i % 3 != 0) continue;
          canvas.drawLine(foot, tip, stem);
          canvas.drawLine(
            foot + (tip - foot) * 0.5,
            tip + Offset(size * 0.6, 3),
            stem,
          );
        case Season.spring:
          canvas.drawLine(foot, tip, stem);
          canvas.drawCircle(
            tip,
            size * 0.42,
            Paint()
              ..color = lit(
                i.isEven ? const Color(0xFFF2849A) : const Color(0xFFF2E8D5),
              ),
          );
        case Season.summer:
          // Mustard flowers.
          canvas.drawLine(foot, tip, stem);
          canvas.drawCircle(
            tip,
            size * 0.34,
            Paint()..color = lit(const Color(0xFFF4CB4E)),
          );
        case Season.autumn:
          // Kash grass.
          canvas.drawLine(foot, tip, stem);
          canvas.drawLine(
            foot + (tip - foot) * 0.55,
            tip + Offset(sway * 1.4, -4),
            Paint()
              ..strokeWidth = size * 0.42
              ..strokeCap = StrokeCap.round
              ..color = lit(const Color(0xFFF6EFE2)),
          );
      }
    }
  }

  /// Leaves and straw racing sideways.
  void _blown(int count, int from) {
    const colors = [Color(0xFFEDBB55), Color(0xFF7FA86B), Color(0xFFC9744C)];
    for (var k = from; k < from + count; k++) {
      final x = (k * 0.618034 * 7919 + a.drift * (330 + k % 5 * 70)) % (w + 60);
      final y =
          (k * 0.7548777 * 6311) % (h * 0.9) +
          sin(time * 2.2 + k * 1.7) * (18 + k % 4 * 8);
      final r = 2.6 + k % 3;
      canvas.save();
      canvas.translate(x - 30, y);
      canvas.rotate(time * (3 + k % 4) + k);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: r * 2.6,
          height: r * (0.5 + cos(time * 5 + k).abs() * 0.7),
        ),
        Paint()..color = colors[k % 3].withValues(alpha: 0.9 * a.amount),
      );
      canvas.restore();
    }
  }

  /// The wind itself, as long drawn lines that curl at the end.
  void _gusts(int count) {
    final side = a.wind < 0 ? -1.0 : 1.0;
    for (var i = 0; i < count; i++) {
      final t = (a.drift.abs() * (0.36 + i % 3 * 0.08) + i * 0.381966) % 1;
      final light = sin(pi * t) * a.amount;
      if (light < 0.03) continue;
      final y = h * (0.1 + 0.62 * ((i * 0.618034 + 0.2) % 1));
      final long = 70.0 + i % 3 * 34;
      final x = -long + (w + long * 2) * t;
      canvas.save();
      canvas.translate(side > 0 ? x : w - x, y);
      canvas.scale(side, 1);
      final path = Path()..moveTo(-long, 5 * sin(i + 0.0));
      path.cubicTo(-long * 0.6, -8, -long * 0.3, 8, 0, 0);
      // A curl, like on an old map.
      path.cubicTo(17, -5, 17, -22, 3, -20);
      path.cubicTo(-6, -18, -4, -8, 4, -10);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.6
          ..color = paper.withValues(alpha: 0.6 * light),
      );
      canvas.restore();
    }
  }

  /// Rain, snow, petals, leaves or mist. The thin [front] layer passes
  /// before the bucket; the rest stays behind it.
  void weather({required bool front}) {
    final amount = a.amount;
    if (amount <= 0.01) return;
    Offset drop(int i, double speed) {
      const pad = 30.0;
      final f = a.fall * speed;
      return Offset(
        (i * 0.618034 * 7919 + f.dx) % (w + pad * 2) - pad,
        (i * 0.7548777 * 6311 + f.dy) % (h + pad * 2) - pad,
      );
    }

    final still = tilt.distance < 0.3
        ? const Offset(0, 1)
        : tilt / tilt.distance;
    final down = still + Offset(a.wind * 0.8, 0);
    switch (a.weather) {
      case Weather.clear || Weather.still || Weather.thunder:
        return;
      case Weather.wind:
        _blown(front ? 5 : 20, front ? 60 : 0);
        if (!front) _gusts(7);
      case Weather.rain || Weather.storm || Weather.cyclone:
        final storm = a.weather != Weather.rain;
        if (a.weather == Weather.cyclone) {
          _blown(front ? 9 : 34, front ? 60 : 0);
          if (!front) _gusts(9);
        }
        final count = front ? 22 : (storm ? 130 : 85);
        final points = <Offset>[
          for (var i = 0; i < count; i++) ...[
            drop(i, 640 + i % 5 * 70),
            drop(i, 640 + i % 5 * 70) - down * (front ? 20 : 13),
          ],
        ];
        canvas.drawPoints(
          ui.PointMode.lines,
          points,
          Paint()
            ..strokeWidth = front ? 1.5 : 1.1
            ..strokeCap = StrokeCap.round
            ..color = Color.fromRGBO(
              214,
              228,
              250,
              (front ? 0.28 : 0.42) * amount,
            ),
        );
      case Weather.snow:
        for (var layer = 0; layer < (front ? 1 : 3); layer++) {
          final near = front ? 3 : layer;
          canvas.drawPoints(
            ui.PointMode.points,
            [
              for (var i = 0; i < (front ? 16 : 45); i++)
                drop(i * 4 + near, 26.0 + near * 20) +
                    Offset(sin(time * 0.8 + i) * 9, 0),
            ],
            Paint()
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 2.0 + near * 1.3
              ..color = Color.fromRGBO(
                255,
                255,
                255,
                (front ? 0.7 : 0.8) * amount,
              ),
          );
        }
      case Weather.petals || Weather.leaves:
        final petal = a.weather == Weather.petals;
        final colors = petal
            ? const [Color(0xFFF6B4BF), Color(0xFFF2849A), Color(0xFFFBE3E0)]
            : const [Color(0xFFEDBB55), Color(0xFFE8674A), Color(0xFFA8432F)];
        for (var i = 0; i < (front ? 7 : 26); i++) {
          final k = front ? i + 40 : i;
          final p =
              drop(k, 34.0 + k % 4 * 12) + Offset(sin(time * 0.7 + k) * 26, 0);
          final r = (petal ? 3.2 : 4.6) * (front ? 1.3 : 1);
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(time * (0.6 + k % 3 * 0.4) + k);
          canvas.drawPath(
            Path()
              ..moveTo(-r * 1.4, 0)
              ..quadraticBezierTo(0, -r * 1.3, r * 1.4, 0)
              ..quadraticBezierTo(0, r * 1.3 * cos(time + k), -r * 1.4, 0),
            Paint()..color = colors[k % 3].withValues(alpha: 0.9 * amount),
          );
          canvas.restore();
        }
      case Weather.mist:
        if (front) return;
        for (var i = 0; i < 4; i++) {
          final centre = Offset(
            w * (0.5 + 0.5 * sin(time * 0.05 + i * 1.9)),
            h * (0.39 + i * 0.1),
          );
          canvas.save();
          canvas.translate(centre.dx, centre.dy);
          canvas.scale(1, 0.16);
          canvas.translate(-centre.dx, -centre.dy);
          _glow(
            centre,
            w * 0.9,
            _mix(paper, const Color(0xFF8C8CB8), a.night),
            0.5 * amount,
          );
          canvas.restore();
        }
    }
  }
}
