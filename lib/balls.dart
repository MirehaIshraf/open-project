import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'faces.dart';
import 'glow.dart';
import 'laptop.dart';
import 'model.dart';
import 'posters.dart';
import 'world.dart';

/// Everything that decides how a ball's print looks.
typedef _Look = ({
  String title,
  Color color,
  double fade,
  ui.Image? picture,
  bool isPhoto,
  bool labelled,
  bool blush,
  Mood mood,
  bool blink,
  int letters,
});

class _Print {
  _Print(this.look, this.radius, this.image);
  final _Look look;

  /// Radius of the ball inside [image], in its pixels.
  final double radius;
  final ui.Image image;
}

/// Draws the balls. Poster, name and face are printed to a picture once, and
/// after that only turned and placed. A ball without a print yet is drawn the
/// long way, so nothing ever flickers.
class Balls {
  final Map<String, _Print> _prints = {};
  final Map<String, (String, double, TextPainter)> _labels = {};
  final Set<String> _printing = {};
  int _letters = 0;
  bool _cannotPrint = false;
  bool _disposed = false;

  final _halos = Glow();

  /// Forgets balls that left the bucket.
  void keep(Set<String> ids) {
    _prints.removeWhere((key, print) {
      if (ids.contains(key.substring(0, key.length - 2))) return false;
      print.image.dispose();
      return true;
    });
    _labels.removeWhere((id, label) {
      if (ids.contains(id)) return false;
      label.$3.dispose();
      return true;
    });
  }

  /// A font arrived late, as they do in a browser. Every name is written anew.
  void rewrite() {
    _letters++;
    for (final label in _labels.values) {
      label.$3.dispose();
    }
    _labels.clear();
  }

  void dispose() {
    _disposed = true;
    keep(const {});
  }

  /// Lub-dub, then rest: 0 to 1.
  static double _heartbeat(double time) {
    final t = time % 1.15;
    double bump(double at) => exp(-pow((t - at) / 0.06, 2).toDouble());
    return max(bump(0.12), 0.7 * bump(0.36));
  }

  void paint(
    Canvas canvas,
    BucketWorld w,
    List<Body> bodies, {
    required double pixelRatio,
    required ui.Image? Function(Orb) photoOf,
    required ({String? id, double progress}) hold,
  }) {
    final now = DateTime.now();
    final beat = _heartbeat(w.time);
    double chargeOf(Orb o) => o.id == hold.id ? hold.progress : 0;
    double beatOf(Orb o) => o.isHeart ? beat : 0;
    double glowOf(Orb o) => w.chosenId == o.id || o.isHeart
        ? 1
        // In small steps, so a print stays good for hours.
        : (o.glow(now) * 40).round() / 40;
    Color colorOf(Orb o) => Color.lerp(
      const Color(0xFF5E6384),
      o.isHeart ? const Color(0xFFF2849A) : o.kind.color,
      0.2 + 0.8 * glowOf(o),
    )!;
    double radiusOf(Body b) =>
        b.r * b.size * (1 + 0.12 * chargeOf(b.orb) + 0.07 * beatOf(b.orb));

    for (final b in bodies) {
      final chosen = w.chosenId == b.orb.id;
      final color = colorOf(b.orb);
      final r = radiusOf(b);
      final beat = beatOf(b.orb);
      _halos.add(
        b.pos,
        r * (1.32 + chargeOf(b.orb) + 0.35 * beat + (chosen ? 0.5 : 0)),
        color,
        (0.3 + 0.3 * beat) * glowOf(b.orb),
        ring: true,
      );
      final isFalling = b.vel.dy > 420 && b.pos.dy < w.top;
      if (!b.held && (isFalling || b.out && b.vel.distance > 640)) {
        _tail(canvas, b, r, color);
      }
      if (b.out) {
        // The lower it is, the darker its shadow on the ground.
        final high = max(0.0, w.ground - b.pos.dy - r);
        final wide = r * (1.7 - min(1.0, high / 260));
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(b.pos.dx, w.ground + 1),
            width: wide,
            height: wide * 0.2,
          ),
          Paint()
            ..color = const Color(
              0xFF140C22,
            ).withValues(alpha: 0.4 / (1 + high * 0.02)),
        );
      }
    }
    _halos.draw(canvas);

    for (final b in bodies) {
      final orb = b.orb;
      final charge = chargeOf(orb);
      final glow = glowOf(orb);
      final photo = photoOf(orb);
      // Lying outside is great fun. Flying back less so.
      final mood = charge > 0 || identical(w.dragged, b)
          ? Mood.held
          : b.out && (b.held || b.aimed)
          ? Mood.wild
          : b.lost && b.vel.distance < 300
          ? Mood.held
          : w.gravity.dy < -0.2 || b.vel.distance > 520
          ? Mood.wild
          : glow < 0.5
          ? Mood.asleep
          : Mood.calm;
      final look = (
        title: orb.title,
        color: colorOf(orb),
        fade: 0.4 + 0.6 * glow,
        picture: photo ?? PosterPrints.of(posterOf(orb)),
        isPhoto: photo != null,
        labelled: b.r > 21,
        blush: orb.isHeart,
        mood: photo == null ? mood : Mood.calm,
        blink:
            photo == null &&
            mood == Mood.calm &&
            (w.time + b.seed) % 4.3 < 0.13,
        letters: _letters,
      );
      _ball(canvas, w, b, look, radiusOf(b), pixelRatio);
      if (charge > 0) _charge(canvas, b.pos, radiusOf(b), charge);
    }
  }

  /// New arrivals fall in like meteors.
  void _tail(Canvas canvas, Body b, double r, Color color) {
    final tail = b.pos - b.vel * 0.16;
    canvas.drawLine(
      tail,
      b.pos,
      Paint()
        ..strokeWidth = r * 1.2
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(tail, b.pos, [
          color.withValues(alpha: 0),
          color.withValues(alpha: 0.6),
        ]),
    );
  }

  static final _sprite = Paint()..filterQuality = FilterQuality.low;

  /// Light from the upper left, so the flat print still reads as a ball.
  /// Made for a ball of radius 1.
  static final _shade = Paint()
    ..shader = ui.Gradient.radial(
      const Offset(-0.35, -0.45),
      1.75,
      const [Color(0x40FFFFFF), Color(0x00FFFFFF), Color(0x73140C22)],
      const [0, 0.45, 1],
    );

  void _ball(
    Canvas canvas,
    BucketWorld w,
    Body b,
    _Look look,
    double r,
    double pixelRatio,
  ) {
    canvas.save();
    canvas.translate(b.pos.dx, b.pos.dy);
    if (b.squash > 0.005) {
      final a = atan2(b.squashAxis.dy, b.squashAxis.dx);
      canvas.rotate(a);
      canvas.scale(1 - b.squash, 1 + b.squash * 0.6);
      canvas.rotate(-a);
    }
    canvas.save();
    canvas.rotate(w.faceAngle + (b.out ? b.spin : -w.lean));
    final print = _printFor(b, look, pixelRatio);
    if (print == null) {
      _paintLook(canvas, b, look, r);
    } else {
      final image = print.image;
      final side = image.width.toDouble();
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, side, side),
        Rect.fromCircle(
          center: Offset.zero,
          radius: r * side / 2 / print.radius,
        ),
        _sprite,
      );
    }
    if (!look.isPhoto) {
      _face(canvas, look, r);
      paintGaze(
        canvas,
        r,
        id: b.orb.id,
        mood: look.mood,
        blink: look.blink,
        gaze: _gaze(w, b),
      );
    }
    canvas.restore();
    canvas.scale(r);
    canvas.drawCircle(Offset.zero, 1, _shade);
    canvas.restore();
  }

  /// Small enough to leave the poster around it in view.
  void _face(Canvas canvas, _Look look, double r) {
    canvas.translate(0, look.labelled ? -r * 0.24 : 0);
    canvas.scale(look.labelled ? 0.72 : 0.9);
  }

  _Print? _printFor(Body b, _Look look, double pixelRatio) {
    final id = b.orb.id;
    final key = '$id ${look.mood.index * 2 + (look.blink ? 1 : 0)}';
    // Sizes go in steps, so adding one ball does not reprint all others.
    const step = 1.12;
    final wanted = pow(
      step,
      (log(b.r * max(pixelRatio, 2)) / log(step)).ceil(),
    ).toDouble();
    final have = _prints[key];
    final fits = have != null && have.look == look;
    if ((!fits || have.radius != wanted) &&
        look.picture != null &&
        !_cannotPrint &&
        _printing.length < 6 &&
        !_printing.contains(key)) {
      unawaited(_print(key, b, look, wanted));
    }
    return fits ? have : null;
  }

  Future<void> _print(String key, Body b, _Look look, double radius) async {
    _printing.add(key);
    final side = (radius * 2).ceil() + 4;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..translate(side / 2, side / 2)
      ..scale(radius / b.r);
    _paintLook(canvas, b, look, b.r);
    final picture = recorder.endRecording();
    final id = b.orb.id;
    try {
      final image = await picture.toImage(side, side);
      if (_disposed || !_labels.containsKey(id)) {
        image.dispose();
      } else {
        _prints[key]?.image.dispose();
        _prints[key] = _Print(look, radius, image);
      }
    } catch (e) {
      // No room for pictures on this phone: keep drawing the long way.
      _cannotPrint = true;
      debugPrint('Balls are drawn live: $e');
    } finally {
      picture.dispose();
      _printing.remove(key);
    }
  }

  void _paintLook(Canvas canvas, Body b, _Look look, double r) {
    final color = Paint()..color = look.color;
    final ball = Rect.fromCircle(center: Offset.zero, radius: r);
    canvas.drawCircle(Offset.zero, r, color);
    canvas.save();
    canvas.clipPath(Path()..addOval(ball));
    if (look.picture case final picture?) {
      final side = min(picture.width, picture.height).toDouble();
      canvas.drawImageRect(
        picture,
        Rect.fromCenter(
          center: Offset(picture.width / 2, picture.height / 2),
          width: side,
          height: side,
        ),
        // Sits a little high, above the name.
        Rect.fromCircle(center: Offset(0, -r * 0.16), radius: r * 1.16),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, look.fade),
      );
    }
    final label = _label(b);
    if (look.labelled) {
      canvas.drawPath(
        Path()
          ..moveTo(-r, r * 0.2)
          ..quadraticBezierTo(-r * 0.2, r * 0.02, r, r * 0.22)
          ..lineTo(r, r)
          ..lineTo(-r, r)
          ..close(),
        color,
      );
      label.paint(
        canvas,
        Offset(-label.width / 2, b.r * 0.49 - label.height / 2),
      );
    }
    if (!look.isPhoto) {
      canvas.save();
      _face(canvas, look, r);
      paintFace(
        canvas,
        r,
        id: b.orb.id,
        mood: look.mood,
        blink: look.blink,
        blush: look.blush,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  TextPainter _label(Body b) {
    final cached = _labels[b.orb.id];
    if (cached != null && cached.$1 == b.orb.title && cached.$2 == b.r) {
      return cached.$3;
    }
    cached?.$3.dispose();
    final painter = TextPainter(
      text: TextSpan(
        text: b.orb.title,
        style: TextStyle(
          fontFamily: 'Roboto',
          fontFamilyFallback: fallbackFonts,
          fontSize: b.r * 0.29,
          height: 1.05,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: b.r * 1.45);
    _labels[b.orb.id] = (b.orb.title, b.r, painter);
    return painter;
  }

  void _charge(Canvas canvas, Offset at, double r, double charge) {
    canvas.drawArc(
      Rect.fromCircle(center: at, radius: r + 7),
      -pi / 2,
      2 * pi * charge,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3
        ..color = Colors.white,
    );
  }

  /// Looks at the ball being dragged, or at the robot at work, or else drifts
  /// around.
  Offset _gaze(BucketWorld w, Body b) {
    final robot = w.robot;
    final dragged = w.dragged;
    final target = dragged != null && dragged != b
        ? w.placeOf(dragged)
        : robot.isFree
        ? null
        : robot.plane ?? robot.feet - const Offset(0, 60);
    if (target != null) {
      final d = target - w.placeOf(b);
      if (d.distance > 1) {
        final a = d.direction - w.faceAngle - (b.out ? b.spin : 0);
        return Offset(cos(a), sin(a));
      }
    }
    return Offset(
      sin(w.time * 0.6 + b.seed),
      0.4 * sin(w.time * 0.43 + b.seed),
    );
  }
}
