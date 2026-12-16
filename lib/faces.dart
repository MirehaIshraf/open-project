import 'dart:math';

import 'package:flutter/material.dart';

import 'model.dart';
import 'posters.dart';

enum Mood { calm, held, asleep, wild }

/// Every orb has its own face, worked out from its id. [r] is the ball's
/// radius, [gaze] where it looks (length up to 1).
void paintFace(
  Canvas canvas,
  double r, {
  required String id,
  required Mood mood,
  required bool blink,
  required Offset gaze,
  bool blush = false,
}) {
  final h = stableHash('face $id');
  final eyes = h % 6;
  final mouth = h ~/ 6 % 6;
  final extra = h ~/ 36 % 6;
  final apart = r * (0.25 + 0.09 * (h ~/ 216 % 5) / 4);
  final big = r * (0.14 + 0.05 * (h ~/ 1080 % 5) / 4);

  // Light under dark, so a face reads on any poster.
  void stroke(Path path, [double width = 0.065]) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      path,
      line
        ..strokeWidth = r * (width + 0.075)
        ..color = paper.withValues(alpha: 0.9),
    );
    canvas.drawPath(
      path,
      line
        ..strokeWidth = r * width
        ..color = ink,
    );
  }

  void dot(Offset p, double radius, Color color) =>
      canvas.drawCircle(p, radius, Paint()..color = color);

  void oval(Offset p, double width, double height, Color color) =>
      canvas.drawOval(
        Rect.fromCenter(center: p, width: width, height: height),
        Paint()..color = color,
      );

  Path arc(Offset p, double width, double height, double from, double sweep) =>
      Path()..addArc(
        Rect.fromCenter(center: p, width: width, height: height),
        from,
        sweep,
      );

  if (blush || extra == 0 || extra == 3) {
    for (final side in const [-1.0, 1.0]) {
      oval(
        Offset(side * (apart + r * 0.17), r * 0.17),
        r * 0.24,
        r * 0.14,
        const Color(0xCCEF8E9C),
      );
    }
  }

  for (final side in const [-1.0, 1.0]) {
    final eye = Offset(side * apart, 0);
    // One eye a little larger, for the odd ones.
    final e = big * (eyes == 4 && side > 0 ? 1.45 : 1);
    final winks = eyes == 5 && side < 0;
    if (mood == Mood.held) {
      stroke(arc(eye, e * 1.9, e * 1.7, pi, pi));
    } else if (mood == Mood.asleep) {
      stroke(arc(eye, e * 1.9, e * 1.3, 0, pi));
    } else if (mood == Mood.wild) {
      dot(eye, e * 1.45, ink);
      dot(eye, e * 1.25, Colors.white);
      dot(eye + gaze * (e * 0.4), e * 0.5, ink);
    } else if (blink || winks) {
      stroke(arc(eye, e * 1.8, e * 0.9, winks ? pi : 0, pi));
    } else if (eyes == 1) {
      // Small bright buttons.
      dot(eye, e * 1.02, paper);
      dot(eye, e * 0.76, ink);
      dot(eye + Offset(e * 0.22, -e * 0.26), e * 0.24, Colors.white);
    } else {
      dot(eye, e * 1.32, ink);
      dot(eye, e * 1.12, Colors.white);
      dot(eye + gaze * (e * 0.42), e * 0.64, ink);
      if (eyes == 2) {
        // Half-closed and unbothered.
        canvas.drawPath(
          arc(eye, e * 2.64, e * 2.64, pi, pi)..close(),
          Paint()..color = ink,
        );
      }
      if (eyes == 3) {
        for (final k in const [0.0, 0.5, 1.0]) {
          final a = -pi / 2 + side * k;
          final d = Offset(cos(a), sin(a));
          final from = eye + d * (e * 1.3), to = eye + d * (e * 1.95);
          stroke(
            Path()
              ..moveTo(from.dx, from.dy)
              ..lineTo(to.dx, to.dy),
            0.035,
          );
        }
      }
    }
  }

  final m = Offset(0, r * 0.2);
  if (mood == Mood.wild) {
    oval(m, r * 0.28, r * 0.32, paper);
    oval(m, r * 0.2, r * 0.24, ink);
  } else if (mood == Mood.asleep) {
    oval(m, r * 0.17, r * 0.17, paper);
    oval(m, r * 0.11, r * 0.11, ink);
  } else {
    switch (mood == Mood.held ? 1 : mouth) {
      case 0:
        stroke(arc(m, r * 0.26, r * 0.2, 0.1 * pi, 0.8 * pi));
      case 1:
        // A big open laugh.
        final laugh = arc(m - Offset(0, r * 0.06), r * 0.4, r * 0.38, 0, pi)
          ..close();
        stroke(laugh);
        canvas.drawPath(laugh, Paint()..color = const Color(0xFFA8432F));
      case 2:
        // A crooked little smirk.
        stroke(
          Path()
            ..moveTo(-r * 0.12, r * 0.22)
            ..quadraticBezierTo(r * 0.08, r * 0.28, r * 0.17, r * 0.12),
        );
      case 3:
        // Cat.
        stroke(
          arc(Offset(-r * 0.075, r * 0.17), r * 0.15, r * 0.14, 0, pi)..addPath(
            arc(Offset(r * 0.075, r * 0.17), r * 0.15, r * 0.14, 0, pi),
            Offset.zero,
          ),
        );
      case 4:
        // Tongue out.
        stroke(arc(m, r * 0.3, r * 0.14, 0, pi));
        oval(
          Offset(r * 0.06, r * 0.3),
          r * 0.13,
          r * 0.15,
          const Color(0xFFEF6F86),
        );
      default:
        // Thinking about it.
        stroke(
          Path()
            ..moveTo(-r * 0.11, r * 0.22)
            ..lineTo(r * 0.11, r * 0.2),
        );
    }
  }

  if (extra == 1 && mood != Mood.wild) {
    // Eyebrows, one always a bit raised.
    for (final side in const [-1.0, 1.0]) {
      stroke(
        Path()
          ..moveTo(side * (apart - big), -big * 1.9)
          ..lineTo(side * (apart + big), -big * (side > 0 ? 2.5 : 1.9)),
        0.05,
      );
    }
  } else if (extra == 2) {
    // Glasses.
    final lens = big * 1.75;
    stroke(
      Path()
        ..addOval(Rect.fromCircle(center: Offset(-apart, 0), radius: lens))
        ..addOval(Rect.fromCircle(center: Offset(apart, 0), radius: lens)),
      0.04,
    );
  } else if (extra == 4) {
    // Freckles.
    for (final side in const [-1.0, 1.0]) {
      for (final k in const [-1.0, 0.0, 1.0]) {
        dot(
          Offset(side * (apart + r * 0.12) + k * r * 0.07, r * 0.18),
          r * 0.024,
          const Color(0xFFA8432F),
        );
      }
    }
  }
}
