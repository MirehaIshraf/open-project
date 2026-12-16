import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'model.dart';
import 'posters.dart';
import 'world.dart';

const _holdStart = 0.25;
const _holdEnd = 1.0;

/// The living bucket: tap an orb to open it, drag to throw it,
/// hold it to launch it into the sky.
class BucketView extends StatefulWidget {
  const BucketView({
    super.key,
    required this.store,
    required this.world,
    required this.onOpen,
    required this.onLaunch,
  });

  final BucketStore store;
  final BucketWorld world;
  final ValueChanged<Orb> onOpen;
  final ValueChanged<Orb> onLaunch;

  @override
  State<BucketView> createState() => _BucketViewState();
}

class _BucketViewState extends State<BucketView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  int? _pointer;
  Offset _down = Offset.zero;
  Body? _pressed;
  double _held = 0;
  DateTime _lastKnock = DateTime(0);

  final Map<String, ui.Image?> _photos = {};

  BucketWorld get _world => widget.world;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_sync);
    _world.onKnock = _knock;
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    widget.store.removeListener(_sync);
    _world.onKnock = null;
    _ticker.dispose();
    for (final p in _photos.values) {
      p?.dispose();
    }
    super.dispose();
  }

  void _knock(double speed) {
    final now = DateTime.now();
    if (now.difference(_lastKnock).inMilliseconds < 90) return;
    _lastKnock = now;
    HapticFeedback.selectionClick();
  }

  void _sync() {
    _world.sync(widget.store.inBucket, widget.store.inSky);
    final wanted = <String>{};
    for (final b in _world.bodies) {
      for (final a in b.orb.attachments) {
        if (a.kind != AttachmentKind.image) continue;
        wanted.add(a.file);
        if (!_photos.containsKey(a.file)) {
          _photos[a.file] = null;
          unawaited(_loadPhoto(a));
        }
        break;
      }
    }
    _photos.removeWhere((file, image) {
      if (wanted.contains(file)) return false;
      image?.dispose();
      return true;
    });
  }

  Future<void> _loadPhoto(Attachment a) async {
    try {
      final bytes = await File(widget.store.pathOf(a)).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 200);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      if (mounted && _photos.containsKey(a.file)) {
        _photos[a.file] = image;
      } else {
        image.dispose();
      }
    } catch (_) {
      // Unreadable photo: the orb simply stays a plain colour.
    }
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    final pressed = _pressed;
    if (pressed != null && _world.dragged == null) {
      final before = _held;
      _held += min(dt, 1 / 30);
      // Lub-dub under the finger while it charges.
      for (final beat in const [0.3, 0.42, 0.7, 0.82]) {
        if (before < beat && _held >= beat) HapticFeedback.lightImpact();
      }
      if (_held >= _holdEnd) {
        _release();
        HapticFeedback.heavyImpact();
        widget.onLaunch(pressed.orb);
      }
    }
    _world.tick(dt);
  }

  void _release() {
    _pointer = null;
    _pressed = null;
    _held = 0;
    _world.dragged = null;
  }

  void _onDown(PointerDownEvent e) {
    if (_pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _held = 0;
    _pressed = _world.hit(e.localPosition);
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer || _pressed == null) return;
    if (_world.dragged == null &&
        (e.localPosition - _down).distance > kTouchSlop) {
      HapticFeedback.selectionClick();
      _world.dragged = _pressed;
    }
    _world.dragTarget = e.localPosition;
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    final pressed = _pressed;
    final tapped =
        _world.dragged == null &&
        _held < _holdStart &&
        (e.localPosition - _down).distance <= kTouchSlop;
    _release();
    if (!tapped) return;
    final orb = pressed?.orb ?? _world.hitStar(e.localPosition);
    if (orb != null) widget.onOpen(orb);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final first = _world.size == Size.zero;
        _world.layout(box.biggest);
        if (first) _sync();
        return Semantics(
          label:
              'Bucket with ${widget.store.inBucket.length} items. '
              'Use the list button to browse them.',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: (e) {
              if (e.pointer == _pointer) _release();
            },
            child: CustomPaint(
              size: Size.infinite,
              painter: _BucketPainter(
                _world,
                _photos,
                () => (
                  id: _pressed?.orb.id,
                  progress: ((_held - _holdStart) / (_holdEnd - _holdStart))
                      .clamp(0.0, 1.0),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BucketPainter extends CustomPainter {
  _BucketPainter(this.w, this.photos, this.hold) : super(repaint: w);

  final BucketWorld w;
  final Map<String, ui.Image?> photos;
  final ({String? id, double progress}) Function() hold;
  final Map<String, (String, double, TextPainter)> _labels = {};

  @override
  bool shouldRepaint(_BucketPainter old) => true;

  @override
  void paint(Canvas canvas, Size size) {
    _background(canvas, size);
    _sky(canvas);
    _land(canvas, size);
    // Behind the bucket only: the balls stay clean and bright.
    Grain.paint(canvas, Offset.zero & size, strength: 0.55);

    final rimH = w.topHalf * 0.22 * (0.85 + 0.3 * w.gravity.dy.clamp(0, 1));
    final rim = Rect.fromCenter(
      center: Offset(w.cx, w.top),
      width: w.topHalf * 2 + 10,
      height: rimH * 2,
    );
    final baseH = rimH * 0.6;
    final base = Rect.fromCenter(
      center: Offset(w.cx, w.bottom),
      width: w.bottomHalf * 2 + 10,
      height: baseH * 2,
    );
    final body = Path()
      ..moveTo(rim.left, w.top)
      ..lineTo(base.left, w.bottom)
      ..arcTo(base, pi, -pi, false)
      ..lineTo(rim.right, w.top)
      ..arcTo(rim, 0, pi, false)
      ..close();
    final inside = Path()
      ..moveTo(rim.left, w.top)
      ..lineTo(base.left, w.bottom)
      ..arcTo(base, pi, -pi, false)
      ..lineTo(rim.right, w.top)
      ..arcTo(rim, 0, -pi, false)
      ..close();

    _shadow(canvas, base);
    _handle(canvas, rim);
    canvas.drawPath(
      inside,
      Paint()
        ..shader = ui.Gradient.linear(rim.topCenter, base.bottomCenter, [
          const Color(0x99141433),
          const Color(0xCC141433),
        ]),
    );
    canvas.drawArc(
      rim,
      pi,
      pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x66FFFFFF),
    );

    final h = hold();
    for (final b in w.bodies) {
      _orb(canvas, b, b.orb.id == h.id ? h.progress : 0);
    }
    _glass(canvas, body, rim, base);
    for (final f in w.flights) {
      _flight(canvas, f);
    }
  }

  void _background(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const [
            Color(0xFF0B0D22),
            Color(0xFF20204D),
            Color(0xFF6B3A5E),
            Color(0xFFD97B50),
          ],
          const [0, 0.36, 0.58, 0.75],
        ),
    );
    // Two layers of dust that slide at different speeds as the phone tilts.
    for (var i = 0; i < 70; i++) {
      final near = i % 4 == 0;
      final x = (i * 0.618034) % 1 * size.width;
      final p = Offset(
        (x + w.gravity.dx * (near ? 14 : 5)) % size.width,
        size.height * 0.6 * ((i * 0.7548777) % 1),
      );
      final twinkle = 0.5 + 0.5 * sin(w.time * 0.9 + i * 1.7);
      canvas.drawCircle(
        p,
        near ? 1.1 : 0.6,
        Paint()..color = Color.fromRGBO(255, 255, 255, 0.1 + 0.35 * twinkle),
      );
    }
    _galaxy(canvas, size);
    _shootingStar(canvas, size);
  }

  /// Galaxy stars as (distance, angle), in three sizes.
  static final List<List<(double, double)>> _galaxyStars = () {
    final random = Random(7);
    double bell() =>
        (random.nextDouble() + random.nextDouble() + random.nextDouble()) /
            1.5 -
        1;
    return [
      for (final count in const [520, 200, 46])
        [
          for (var i = 0; i < count; i++)
            if (i % 5 == 0)
              // The crowded middle.
              (bell().abs() * 0.3, random.nextDouble() * 2 * pi)
            else
              ...() {
                final d = 0.08 + 0.92 * pow(random.nextDouble(), 0.8);
                return [(d + bell() * 0.1, _arm(i % 2, d) + bell() * 0.55)];
              }(),
        ],
    ];
  }();

  static double _arm(int arm, double d) => arm * pi + 4.6 * sqrt(d);

  /// Turns slowly, and shines brighter with every finished plan.
  void _galaxy(Canvas canvas, Size size) {
    final light = 0.6 + 0.4 * min(w.stars.length, 20) / 20;
    final radius = size.width * 0.47;
    final centre = Offset(
      size.width * 0.54 + w.gravity.dx * 9,
      size.height * 0.225,
    );
    final spin = w.time * 0.025;
    final tiltX = cos(-0.42), tiltY = sin(-0.42);
    Offset at(double d, double a) {
      final x = cos(a + spin) * d * radius;
      final y = sin(a + spin) * d * radius * 0.4;
      return centre + Offset(x * tiltX - y * tiltY, x * tiltY + y * tiltX);
    }

    void glow(Offset p, double r, Color color, double alpha) {
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..shader = ui.Gradient.radial(p, r, [
            color.withValues(alpha: alpha * light),
            color.withValues(alpha: 0),
          ]),
      );
    }

    // Soft dust along both arms.
    for (var arm = 0; arm < 2; arm++) {
      for (var i = 1; i <= 11; i++) {
        final d = i / 12;
        glow(
          at(d, _arm(arm, d)),
          radius * (0.27 - 0.1 * d),
          i.isEven ? const Color(0xFF7C6BFF) : const Color(0xFFE07BB5),
          0.15 * (1.1 - d),
        );
      }
    }
    glow(centre, radius * 0.42, const Color(0xFFFFC9A8), 0.32);
    glow(centre, radius * 0.15, const Color(0xFFFFF3E2), 0.8);

    const widths = [0.9, 1.5, 2.3];
    const alphas = [0.5, 0.65, 0.9];
    const colors = [Color(0xFFD9D6FF), Color(0xFFFFE6DC), Color(0xFFFFFFFF)];
    for (var layer = 0; layer < 3; layer++) {
      canvas.drawPoints(
        ui.PointMode.points,
        [for (final (d, a) in _galaxyStars[layer]) at(d, a)],
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = widths[layer]
          ..color = colors[layer].withValues(alpha: alphas[layer] * light),
      );
    }
  }

  void _shootingStar(Canvas canvas, Size size) {
    const every = 11.0;
    final turn = w.time ~/ every;
    final t = (w.time % every - 4) / 0.9;
    if (t < 0 || t > 1) return;
    final from = Offset(
      size.width * (0.1 + 0.5 * ((turn * 0.618) % 1)),
      size.height * (0.06 + 0.16 * ((turn * 0.382) % 1)),
    );
    final head = from + const Offset(190, 80) * t;
    final tail = head - const Offset(70, 29.5) * sin(t * pi);
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(tail, head + const Offset(0.1, 0), [
          const Color(0x00FFFFFF),
          Color.fromRGBO(255, 255, 255, sin(t * pi)),
        ]),
    );
  }

  void _sky(Canvas canvas) {
    final flying = {for (final f in w.flights) f.orb.id};
    for (final s in w.stars) {
      if (flying.contains(s.id)) continue;
      final pulse = 0.85 + 0.15 * sin(w.time * 1.6 + s.id.hashCode % 7);
      _star(canvas, w.starPosition(s), 5 * pulse, s.kind.color);
    }
  }

  void _star(Canvas canvas, Offset p, double r, Color color) {
    canvas.drawCircle(
      p,
      r * 3,
      Paint()
        ..shader = ui.Gradient.radial(p, r * 3, [
          color.withValues(alpha: 0.5),
          color.withValues(alpha: 0),
        ]),
    );
    final path = Path()..moveTo(p.dx, p.dy - r * 1.6);
    for (var i = 1; i < 8; i++) {
      final a = -pi / 2 + i * pi / 4;
      final d = i.isEven ? r * 1.6 : r * 0.45;
      path.lineTo(p.dx + cos(a) * d, p.dy + sin(a) * d);
    }
    canvas.drawPath(
      path..close(),
      Paint()..color = Color.lerp(color, Colors.white, 0.55)!,
    );
  }

  /// Dunes under the sky, and someone small looking up at it all.
  void _land(Canvas canvas, Size size) {
    final width = size.width, h = size.height;
    final slide = w.gravity.dx * 4;
    Path dune(double left, double c1, double c2, double right) => Path()
      ..moveTo(-10, h * left)
      ..cubicTo(
        width * 0.3,
        h * c1,
        width * 0.62,
        h * c2,
        width + 10,
        h * right,
      )
      ..lineTo(width + 10, h)
      ..lineTo(-10, h)
      ..close();
    canvas.save();
    canvas.translate(slide, 0);
    canvas.drawPath(
      dune(0.735, 0.70, 0.75, 0.715),
      Paint()..color = const Color(0xFFB4513B),
    );
    paintFigure(
      canvas,
      Offset(width * 0.93, h * 0.724),
      30,
      shadow: const Offset(-1.2, 0.5),
    );
    canvas.restore();
    canvas.drawPath(
      dune(0.765, 0.80, 0.735, 0.785),
      Paint()..color = const Color(0xFF7A3346),
    );
    canvas.drawPath(
      dune(0.90, 0.845, 0.885, 0.86),
      Paint()..color = const Color(0xFF2A1B38),
    );
  }

  void _shadow(Canvas canvas, Rect base) {
    // One long shadow, thrown by the light on the horizon.
    final y = base.bottom + _foot - 4;
    canvas.drawPath(
      Path()
        ..moveTo(base.left + 12, y - 8)
        ..lineTo(base.right - 8, y - 12)
        ..lineTo(base.right + base.width * 0.42, y + 14)
        ..lineTo(base.right + base.width * 0.1, y + 26)
        ..close(),
      Paint()
        ..color = const Color(0x70140C22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  void _handle(Canvas canvas, Rect rim) {
    final sway = w.gravity.dx * 30;
    final rise = w.topHalf * 0.95 * (w.gravity.dy < 0 ? 0.8 : 1);
    final path = Path()
      ..moveTo(rim.left + 2, w.top)
      ..cubicTo(
        rim.left + 10 + sway,
        w.top - rise,
        rim.right - 10 + sway,
        w.top - rise,
        rim.right - 2,
        w.top,
      );
    final wire = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.5
      ..color = paper.withValues(alpha: 0.75);
    canvas.drawPath(path, wire);
    // A turned wooden grip.
    final metric = path.computeMetrics().first;
    final grip = metric.extractPath(metric.length * 0.41, metric.length * 0.59);
    canvas.drawPath(
      grip,
      wire
        ..strokeWidth = 10
        ..color = const Color(0xFFB4513B),
    );
    canvas.drawPath(
      grip.shift(const Offset(0, -2.5)),
      wire
        ..strokeWidth = 2
        ..color = const Color(0xFFEDA27F),
    );
  }

  /// Lub-dub, then rest: 0 to 1.
  static double _heartbeat(double time) {
    final t = time % 1.15;
    double bump(double at) => exp(-pow((t - at) / 0.06, 2).toDouble());
    return max(bump(0.12), 0.7 * bump(0.36));
  }

  void _orb(Canvas canvas, Body b, double charge) {
    final orb = b.orb;
    final chosen = w.chosenId == orb.id;
    final held = charge > 0 || identical(w.dragged, b);
    final glow = chosen || orb.isHeart ? 1.0 : orb.glow(DateTime.now());
    final beat = orb.isHeart ? _heartbeat(w.time) : 0.0;
    final color = Color.lerp(
      const Color(0xFF5E6384),
      orb.isHeart ? const Color(0xFFF2849A) : orb.kind.color,
      0.2 + 0.8 * glow,
    )!;
    final r = b.r * (1 + 0.12 * charge + 0.07 * beat);
    final halo = r * (1.32 + charge + 0.35 * beat + (chosen ? 0.5 : 0));

    canvas.save();
    canvas.translate(b.pos.dx, b.pos.dy);
    canvas.drawCircle(
      Offset.zero,
      halo,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          halo,
          [
            color.withValues(alpha: (0.3 + 0.3 * beat) * glow),
            color.withValues(alpha: 0),
          ],
          [0.6, 1],
        ),
    );
    if (b.squash > 0.005) {
      final a = atan2(b.squashAxis.dy, b.squashAxis.dx);
      canvas.rotate(a);
      canvas.scale(1 - b.squash, 1 + b.squash * 0.6);
      canvas.rotate(-a);
    }

    final dark = Color.lerp(color, ink, 0.78)!;
    final ball = Rect.fromCircle(center: Offset.zero, radius: r);
    canvas.drawCircle(Offset.zero, r, Paint()..color = color);
    canvas.save();
    canvas.clipPath(Path()..addOval(ball));
    canvas.rotate(w.faceAngle);
    final photo = _photoOf(orb);
    if (photo == null) {
      paintBallMotif(canvas, r, posterOf(orb), paper, ink);
    } else {
      final side = min(photo.width, photo.height).toDouble();
      canvas.drawImageRect(
        photo,
        Rect.fromCenter(
          center: Offset(photo.width / 2, photo.height / 2),
          width: side,
          height: side,
        ),
        ball,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, 0.35 + 0.65 * glow),
      );
    }
    final labelled = b.r > 21;
    if (labelled) {
      canvas.drawPath(
        Path()
          ..moveTo(-r, r * 0.12)
          ..quadraticBezierTo(-r * 0.2, -r * 0.06, r, r * 0.14)
          ..lineTo(r, r)
          ..lineTo(-r, r)
          ..close(),
        Paint()..color = dark,
      );
      _label(canvas, b);
    }
    if (photo == null) {
      canvas.save();
      canvas.translate(0, labelled ? -r * 0.32 : 0);
      _face(canvas, b, r, glow, held);
      canvas.restore();
    }
    canvas.restore();
    // Light from the upper left, so the flat print still reads as a ball.
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-r * 0.35, -r * 0.45),
          r * 1.75,
          const [Color(0x40FFFFFF), Color(0x00FFFFFF), Color(0x73140C22)],
          const [0, 0.45, 1],
        ),
    );
    canvas.restore();

    if (charge > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: b.pos, radius: r + 7),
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
  }

  void _face(Canvas canvas, Body b, double r, double glow, bool held) {
    const ink = Color(0xFF1A1B3D);
    final fill = Paint()..color = ink;
    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * 0.07;
    final wild = w.gravity.dy < -0.2 || b.vel.distance > 520;
    final asleep = glow < 0.5 && !wild && !held;

    for (final side in const [-1.0, 1.0]) {
      final eye = Offset(side * r * 0.27, -r * 0.16);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(side * r * 0.45, r * 0.03),
          width: r * 0.2,
          height: r * 0.11,
        ),
        Paint()..color = Color.fromRGBO(255, 90, 120, 0.3 * glow),
      );
      final lid = Rect.fromCenter(
        center: eye,
        width: r * 0.22,
        height: r * 0.18,
      );
      if (held) {
        canvas.drawArc(lid, pi, pi, false, line);
      } else if (asleep) {
        canvas.drawArc(lid, 0, pi, false, line);
      } else if (wild) {
        canvas.drawCircle(eye, r * 0.15, Paint()..color = Colors.white);
        canvas.drawCircle(eye + _gaze(b) * (r * 0.05), r * 0.08, fill);
      } else if ((w.time + b.seed) % 4.3 < 0.13) {
        canvas.drawLine(lid.centerLeft, lid.centerRight, line);
      } else {
        canvas.drawOval(
          Rect.fromCenter(
            center: eye + _gaze(b) * (r * 0.05),
            width: r * 0.14,
            height: r * 0.2,
          ),
          fill,
        );
      }
    }

    final mouth = Offset(0, r * 0.04);
    if (wild) {
      canvas.drawOval(
        Rect.fromCenter(center: mouth, width: r * 0.2, height: r * 0.24),
        fill,
      );
    } else {
      final width = r * (held || b.orb.isHeart ? 0.34 : 0.22);
      canvas.drawArc(
        Rect.fromCenter(center: mouth, width: width, height: width * 0.8),
        0.15 * pi,
        0.7 * pi,
        false,
        line,
      );
    }
  }

  /// Looks at the ball being dragged, or else drifts around.
  Offset _gaze(Body b) {
    final target = w.dragged;
    if (target != null) {
      final d = target.pos - b.pos;
      if (d.distance > 1) {
        final a = d.direction - w.faceAngle;
        return Offset(cos(a), sin(a));
      }
    }
    return Offset(
      sin(w.time * 0.6 + b.seed),
      0.4 * sin(w.time * 0.43 + b.seed),
    );
  }

  ui.Image? _photoOf(Orb o) {
    for (final a in o.attachments) {
      if (a.kind == AttachmentKind.image) return photos[a.file];
    }
    return null;
  }

  void _label(Canvas canvas, Body b) {
    final cached = _labels[b.orb.id];
    TextPainter painter;
    if (cached != null && cached.$1 == b.orb.title && cached.$2 == b.r) {
      painter = cached.$3;
    } else {
      painter = TextPainter(
        text: TextSpan(
          text: b.orb.title,
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: b.r * 0.29,
            height: 1.05,
            fontWeight: FontWeight.w700,
            color: paper,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: b.r * 1.45);
      _labels[b.orb.id] = (b.orb.title, b.r, painter);
    }
    painter.paint(
      canvas,
      Offset(-painter.width / 2, b.r * 0.43 - painter.height / 2),
    );
  }

  static const _foot = 26.0;

  /// The slice of the bucket's front between two depths (0 = rim, 1 = floor).
  Path _band(Rect rim, Rect base, double from, double to) {
    Rect ring(double t) {
      final extra = max(0.0, t - 1);
      final r = Rect.lerp(rim, base, min(t, 1))!;
      if (extra == 0) return r;
      final drop = extra * (w.bottom - w.top);
      return Rect.fromCenter(
        center: r.center + Offset(0, drop),
        width: r.width - drop * 0.38,
        height: r.height,
      );
    }

    final a = ring(from), b = ring(to);
    return Path()
      ..moveTo(a.left, a.center.dy)
      ..arcTo(a, pi, -pi, false)
      ..lineTo(b.right, b.center.dy)
      ..arcTo(b, 0, pi, false)
      ..close();
  }

  void _glass(Canvas canvas, Path body, Rect rim, Rect base) {
    final across = [Offset(rim.left, 0), Offset(rim.right, 0)];
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          across[0],
          across[1],
          const [
            Color(0x4DF2E8D5),
            Color(0x10F2E8D5),
            Color(0x00F2E8D5),
            Color(0x0CF2E8D5),
            Color(0x40F2E8D5),
          ],
          const [0, 0.12, 0.5, 0.88, 1],
        ),
    );

    // Painted bands: a thin pair under the rim, and a solid striped foot.
    final end = 1 + _foot / (w.bottom - w.top);
    final bands = [
      (0.035, 0.07, const Color(0xFFEC7A5C)),
      (0.085, 0.1, const Color(0xFFEDBB55)),
      (1.0, 1 + (end - 1) * 0.36, paper),
      (1 + (end - 1) * 0.36, 1 + (end - 1) * 0.7, const Color(0xFFEC7A5C)),
      (1 + (end - 1) * 0.7, end, const Color(0xFF2F6F73)),
    ];
    for (final (from, to, color) in bands) {
      canvas.drawPath(_band(rim, base, from, to), Paint()..color = color);
    }
    // Round the paint off with shade at both sides.
    final shade = Paint()
      ..shader = ui.Gradient.linear(
        across[0],
        across[1],
        const [
          Color(0x55181A33),
          Color(0x00181A33),
          Color(0x00181A33),
          Color(0x88181A33),
        ],
        const [0.02, 0.3, 0.55, 0.98],
      );
    canvas.drawPath(_band(rim, base, 0.035, 0.1), shade);
    canvas.drawPath(_band(rim, base, 1, end), shade);

    final edge = Paint()
      ..strokeWidth = 1.5
      ..color = paper.withValues(alpha: 0.5);
    canvas.drawLine(rim.centerLeft, base.centerLeft, edge);
    canvas.drawLine(rim.centerRight, base.centerRight, edge);
    canvas.drawArc(
      rim,
      0,
      pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 5
        ..color = paper,
    );
    for (final p in [rim.centerLeft, rim.centerRight]) {
      canvas.drawCircle(p, 6, Paint()..color = const Color(0xFFEDBB55));
      canvas.drawCircle(p, 2.2, Paint()..color = ink);
    }
  }

  void _flight(Canvas canvas, Flight f) {
    final to = w.starPosition(f.orb);
    final bend = Offset(w.cx + (w.cx - f.from.dx) * 0.6, w.top - 40);
    Offset at(double t) {
      final e = Curves.easeInOutCubic.transform(t.clamp(0, 1));
      final a = Offset.lerp(f.from, bend, e)!;
      return Offset.lerp(a, Offset.lerp(bend, to, e), e)!;
    }

    for (var i = 16; i > 0; i--) {
      final t = f.t - i * 0.014;
      if (t < 0) continue;
      final k = 1 - i / 17;
      canvas.drawCircle(
        at(t),
        f.r * 0.45 * k * (1 - 0.6 * f.t),
        Paint()..color = f.orb.kind.color.withValues(alpha: 0.35 * k),
      );
    }
    _star(
      canvas,
      at(f.t),
      ui.lerpDouble(f.r * 0.6, 5.5, f.t)!,
      f.orb.kind.color,
    );
  }
}
