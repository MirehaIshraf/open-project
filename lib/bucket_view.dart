import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'model.dart';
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

  final Map<String, ui.Image?> _photos = {};

  BucketWorld get _world => widget.world;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_sync);
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    widget.store.removeListener(_sync);
    _ticker.dispose();
    for (final p in _photos.values) {
      p?.dispose();
    }
    super.dispose();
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
      _held += min(dt, 1 / 30);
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
          const Color(0x55201A4A),
          const Color(0xAA140F33),
        ]),
    );
    canvas.drawArc(
      rim,
      pi,
      pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0x77FFFFFF),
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
            Color(0xFF0E0B2B),
            Color(0xFF2A1F5C),
            Color(0xFF6A3F7F),
            Color(0xFFB8657F),
          ],
          const [0, 0.4, 0.78, 1],
        ),
    );
    // Faint dust, so an empty sky still feels like a sky.
    for (var i = 0; i < 46; i++) {
      final p = Offset(
        size.width * ((i * 0.618034) % 1),
        size.height * 0.42 * ((i * 0.381966 * 1.7) % 1),
      );
      final twinkle = 0.5 + 0.5 * sin(w.time * 0.8 + i);
      canvas.drawCircle(
        p,
        i % 5 == 0 ? 1.2 : 0.7,
        Paint()..color = Color.fromRGBO(255, 255, 255, 0.12 + 0.2 * twinkle),
      );
    }
  }

  void _sky(Canvas canvas) {
    final flying = {for (final f in w.flights) f.orb.id};
    final last = <OrbKind, Offset>{};
    for (final s in w.stars) {
      if (flying.contains(s.id)) continue;
      final p = w.starPosition(s);
      final from = last[s.kind];
      if (from != null) {
        canvas.drawLine(
          from,
          p,
          Paint()
            ..strokeWidth = 0.8
            ..color = s.kind.color.withValues(alpha: 0.28),
        );
      }
      last[s.kind] = p;
    }
    for (final s in w.stars) {
      if (flying.contains(s.id)) continue;
      final pulse = 0.85 + 0.15 * sin(w.time * 1.6 + s.id.hashCode % 7);
      _star(canvas, w.starPosition(s), 5.5 * pulse, s.kind.color);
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

  void _shadow(Canvas canvas, Rect base) {
    final tilt = w.gravity.dx * 18;
    canvas.drawOval(
      Rect.fromCenter(
        center: base.center + Offset(tilt, base.height * 0.62),
        width: base.width * 1.35,
        height: base.height * 0.9,
      ),
      Paint()
        ..color = const Color(0x77100A2A)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
  }

  void _handle(Canvas canvas, Rect rim) {
    final sway = w.gravity.dx * 30;
    final path = Path()
      ..moveTo(rim.left + 4, w.top)
      ..cubicTo(
        rim.left + 10 + sway,
        w.top - w.topHalf * 0.95,
        rim.right - 10 + sway,
        w.top - w.topHalf * 0.95,
        rim.right - 4,
        w.top,
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      path,
      paint
        ..strokeWidth = 6
        ..color = const Color(0x55D9CCFF),
    );
    canvas.drawPath(
      path.shift(const Offset(-1, -1.5)),
      paint
        ..strokeWidth = 1.5
        ..color = const Color(0xAAFFFFFF),
    );
  }

  void _orb(Canvas canvas, Body b, double charge) {
    final chosen = w.chosenId == b.orb.id;
    final glow = chosen ? 1.0 : b.orb.glow(DateTime.now());
    final color = Color.lerp(
      const Color(0xFF6B6785),
      b.orb.kind.color,
      0.2 + 0.8 * glow,
    )!;
    final p = b.pos;
    final r = b.r * (1 + 0.15 * charge);
    final breath = 1.35 + 0.12 * sin(w.time * 2 + b.orb.id.hashCode % 6);
    final halo = r * (breath + charge + (chosen ? 0.6 : 0));
    canvas.drawCircle(
      p,
      halo,
      Paint()
        ..shader = ui.Gradient.radial(
          p,
          halo,
          [color.withValues(alpha: 0.55 * glow), color.withValues(alpha: 0)],
          [0.5, 1],
        ),
    );

    final ball = Rect.fromCircle(center: p, radius: r);
    final light = p + Offset(-r * 0.35, -r * 0.4);
    canvas.drawCircle(
      p,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          light,
          r * 1.6,
          [
            Color.lerp(color, Colors.white, 0.55)!,
            color,
            Color.lerp(color, const Color(0xFF1B1240), 0.55)!,
          ],
          [0, 0.45, 1],
        ),
    );

    final photo = _photoOf(b.orb);
    if (photo != null) {
      final side = min(photo.width, photo.height).toDouble();
      canvas.save();
      canvas.clipPath(Path()..addOval(ball.deflate(r * 0.1)));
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
      canvas.restore();
      // Round the flat photo off into a ball again.
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            light,
            r * 1.6,
            const [Color(0x00000000), Color(0x00000000), Color(0xAA1B1240)],
            [0, 0.55, 1],
          ),
      );
    } else if (b.r > 23) {
      _label(canvas, b, p);
    }

    canvas.drawOval(
      Rect.fromCenter(
        center: p + Offset(-r * 0.28, -r * 0.62),
        width: r * 0.7,
        height: r * 0.32,
      ),
      Paint()..color = Color.fromRGBO(255, 255, 255, 0.2 + 0.4 * glow),
    );
    if (charge > 0) {
      canvas.drawArc(
        ball.inflate(7),
        -pi / 2,
        2 * pi * charge,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4
          ..color = Colors.white,
      );
    }
  }

  ui.Image? _photoOf(Orb o) {
    for (final a in o.attachments) {
      if (a.kind == AttachmentKind.image) return photos[a.file];
    }
    return null;
  }

  void _label(Canvas canvas, Body b, Offset p) {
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
            fontSize: b.r * 0.31,
            height: 1.1,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1E1440),
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: b.r * 1.6);
      _labels[b.orb.id] = (b.orb.title, b.r, painter);
    }
    painter.paint(
      canvas,
      p - Offset(painter.width / 2, painter.height / 2 - b.r * 0.08),
    );
  }

  void _glass(Canvas canvas, Path body, Rect rim, Rect base) {
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(rim.left, 0),
          Offset(rim.right, 0),
          const [
            Color(0x66CFC2FF),
            Color(0x1AFFFFFF),
            Color(0x08FFFFFF),
            Color(0x14FFFFFF),
            Color(0x55A58BFF),
          ],
          const [0, 0.18, 0.5, 0.82, 1],
        ),
    );
    // Light catching the left side; it slides as the phone tilts.
    final slide = w.gravity.dx * 10;
    final height = w.bottom - w.top;
    final inset = w.topHalf - w.bottomHalf;
    canvas.drawPath(
      Path()
        ..moveTo(rim.left + 24 + slide, w.top + height * 0.16)
        ..lineTo(rim.left + 24 + slide + inset * 0.62, w.top + height * 0.78),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 9
        ..color = const Color(0x40FFFFFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawArc(
      base,
      0,
      pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0x88E6DCFF),
    );
    canvas.drawArc(
      rim,
      0,
      pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..shader = ui.Gradient.linear(
          rim.centerLeft,
          rim.centerRight,
          const [Color(0xFFEDE6FF), Color(0xFFA996E8), Color(0xFFF6F1FF)],
          const [0, 0.6, 1],
        ),
    );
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
