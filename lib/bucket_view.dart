import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'balls.dart';
import 'glow.dart';
import 'model.dart';
import 'pace.dart';
import 'posters.dart';
import 'scenery.dart';
import 'wonders.dart';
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
  late final _pace = Pace((detail) => _world.ambience.detail = detail);
  Duration _last = Duration.zero;

  /// Something is open on top, such as a sheet with a keyboard.
  bool _covered = false;
  bool _skipped = false;

  int? _pointer;
  Offset _down = Offset.zero;
  Body? _pressed;
  bool _slidingSky = false;
  double _held = 0;
  DateTime _lastKnock = DateTime(0);

  final Map<String, ui.Image?> _photos = {};
  Future<void> _loading = Future.value();
  final _balls = Balls();
  final _backdrop = _Backdrop();

  BucketWorld get _world => widget.world;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_sync);
    _world.onKnock = _knock;
    _ticker = createTicker(_tick)..start();
    // Debug builds are slow on every phone.
    if (!kDebugMode) _pace.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _covered = !(ModalRoute.isCurrentOf(context) ?? true);
  }

  @override
  void dispose() {
    widget.store.removeListener(_sync);
    _world.onKnock = null;
    _ticker.dispose();
    if (!kDebugMode) _pace.stop();
    for (final p in _photos.values) {
      p?.dispose();
    }
    _balls.dispose();
    _backdrop.dispose();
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
    _balls.keep({for (final b in _world.bodies) b.orb.id});
    final wanted = <String>{};
    for (final b in _world.bodies) {
      final a = b.orb.poster == null ? b.orb.photo : null;
      if (a == null) continue;
      wanted.add(a.file);
      if (!_photos.containsKey(a.file)) {
        _photos[a.file] = null;
        // One at a time: many big photos at once could fill the memory.
        _loading = _loading.then((_) => _loadPhoto(a));
      }
    }
    _photos.removeWhere((file, image) {
      if (wanted.contains(file)) return false;
      image?.dispose();
      return true;
    });
  }

  Future<void> _loadPhoto(Attachment a) async {
    if (!mounted || !_photos.containsKey(a.file)) return;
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
    // Half the pace is enough behind a sheet, and leaves room for typing.
    _skipped = _covered && !_skipped;
    if (_skipped) return;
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
    if (_slidingSky) _world.ambience.letGo();
    _slidingSky = false;
  }

  void _onDown(PointerDownEvent e) {
    if (_pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _held = 0;
    _pressed = _world.hit(e.localPosition);
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final moved = (e.localPosition - _down).distance > kTouchSlop;
    if (_pressed == null) {
      // Slide the sky to another hour; it drifts back when let go.
      if (!_slidingSky && moved && _down.dy < _skyline(_down.dx)) {
        _slidingSky = true;
      }
      if (_slidingSky) {
        _world.ambience.slide(e.delta.dx / _world.size.width * 14);
      }
      return;
    }
    if (_world.dragged == null && moved) {
      HapticFeedback.selectionClick();
      _world.dragged = _pressed;
    }
    _world.dragTarget = _world.toBucket(e.localPosition);
  }

  double _skyline(double x) => Scenery.ridge(_world.size, x);

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    final pressed = _pressed;
    final tapped =
        _world.dragged == null &&
        !_slidingSky &&
        _held < _holdStart &&
        (e.localPosition - _down).distance <= kTouchSlop;
    _release();
    if (!tapped) return;
    final at = e.localPosition;
    final orb = pressed?.orb ?? _world.hitStar(at);
    final sky = _world.ambience;
    if (orb != null) {
      widget.onOpen(orb);
    } else if (sky.wonder != null &&
        ((wonderSpot(sky, _world.size) - const Offset(0, 30)) - at).distance <
            64) {
      HapticFeedback.lightImpact();
      sky.touchWonder();
    } else if (at.dy < _skyline(at.dx)) {
      // Touch the sky and something falls.
      HapticFeedback.lightImpact();
      _world.meteor(at: at);
    } else if (_world.onBucket(at)) {
      // A knock on the glass.
      HapticFeedback.mediumImpact();
      _world.jolt(Offset((_world.cx - at.dx) * 1.6, -200));
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final first = _world.size == Size.zero;
        _world.layout(
          box.biggest,
          inset: MediaQuery.viewPaddingOf(context).bottom,
        );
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
            // The scene repaints every frame; nothing else should.
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _BucketPainter(
                  _world,
                  _balls,
                  _backdrop,
                  _photos,
                  MediaQuery.devicePixelRatioOf(context),
                  () => (
                    id: _pressed?.orb.id,
                    progress: ((_held - _holdStart) / (_holdEnd - _holdStart))
                        .clamp(0.0, 1.0),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Keeps the background as a picture, for phones that are too slow to paint it
/// every time. It is renewed on every third frame.
class _Backdrop {
  static const _sharpness = 1.5;
  ui.Image? _image;
  Size _size = Size.zero;
  int _age = 0;
  bool _broken = false;

  void paint(Canvas canvas, Size size, void Function(Canvas) scene) {
    if (_broken) return scene(canvas);
    try {
      if (_image == null || _size != size || ++_age >= 3) {
        final recorder = ui.PictureRecorder();
        scene(Canvas(recorder)..scale(_sharpness));
        final picture = recorder.endRecording();
        final fresh = picture.toImageSync(
          (size.width * _sharpness).ceil(),
          (size.height * _sharpness).ceil(),
        );
        picture.dispose();
        dispose();
        _image = fresh;
        _size = size;
        _age = 0;
      }
      canvas.drawImageRect(
        _image!,
        Offset.zero & size * _sharpness,
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.low,
      );
    } catch (e) {
      debugPrint('The background is painted directly: $e');
      _broken = true;
      dispose();
      scene(canvas);
    }
  }

  void dispose() {
    _image?.dispose();
    _image = null;
  }
}

class _BucketPainter extends CustomPainter {
  _BucketPainter(
    this.w,
    this.balls,
    this.backdrop,
    this.photos,
    this.pixelRatio,
    this.hold,
  ) : super(repaint: w);

  final BucketWorld w;
  final Balls balls;
  final _Backdrop backdrop;
  final Map<String, ui.Image?> photos;
  final double pixelRatio;
  final ({String? id, double progress}) Function() hold;

  /// Every small light in the sky, drawn together.
  static final _lights = Glow();

  @override
  bool shouldRepaint(_BucketPainter old) => true;

  @override
  void paint(Canvas canvas, Size size) {
    if (w.ambience.detail == 0) {
      backdrop.paint(canvas, size, (c) => _scene(c, size));
    } else {
      _scene(canvas, size);
    }
    _bucket(canvas, size);
    if (w.ambience.detail > 1) {
      Scenery(canvas, size, w.ambience, w.time, w.gravity).weather(front: true);
    }
    for (final f in w.flights) {
      _flight(canvas, f);
    }
  }

  /// Everything behind the bucket.
  void _scene(Canvas canvas, Size size) {
    final scenery = Scenery(canvas, size, w.ambience, w.time, w.gravity);
    scenery.sky();
    _background(canvas, size);
    scenery.sunAndMoon();
    _sky(canvas);
    for (final m in w.meteors) {
      _meteor(canvas, m);
    }
    scenery.clouds();
    scenery.trees();
    paintWonder(canvas, size, w.ambience, w.time);
    paintCyclone(canvas, size, w.ambience, w.time);
    scenery.land();
    paintTheLiftedOne(canvas, size, w.ambience, w.time, w.gravity);
    scenery.weather(front: false);
    // Behind the bucket only: the balls stay clean and bright.
    if (w.ambience.detail > 0) {
      Grain.paint(canvas, Offset.zero & size, strength: 0.55);
    }
  }

  void _bucket(Canvas canvas, Size size) {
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

    _shadow(canvas, base.shift(Offset(w.shift.dx, 0)));
    canvas.save();
    final foot = Offset(w.cx, w.bottom + _foot);
    canvas.translate(foot.dx + w.shift.dx, foot.dy + w.shift.dy);
    canvas.rotate(w.lean);
    canvas.translate(-foot.dx, -foot.dy);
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

    balls.paint(
      canvas,
      w,
      pixelRatio: pixelRatio,
      photoOf: (o) {
        final photo = o.poster == null ? o.photo : null;
        return photo == null ? null : photos[photo.file];
      },
      hold: hold(),
    );
    _glass(canvas, body, rim, base);
    canvas.restore();
  }

  void _background(Canvas canvas, Size size) {
    final night = w.ambience.night;
    if (night < 0.02) return;
    // Two layers of dust that slide at different speeds as the phone tilts,
    // and turn with the hours.
    for (var i = 0; i < 70; i++) {
      final near = i % 4 == 0;
      final x = (i * 0.618034) % 1 * size.width;
      final p = Offset(
        (x +
                w.ambience.hour / 12 * size.width +
                w.gravity.dx * (near ? 30 : 12)) %
            size.width,
        size.height * 0.4 * ((i * 0.7548777) % 1),
      );
      final twinkle = 0.5 + 0.5 * sin(w.time * 0.9 + i * 1.7);
      _lights.add(
        p,
        near ? 1.9 : 1.05,
        Colors.white,
        (0.2 + 0.5 * twinkle) * night,
      );
    }
    _galaxy(canvas, size, night);
  }

  /// Galaxy stars in three sizes, as x and y on a flat round disc.
  static final List<Float32List> _galaxyStars = () {
    final random = Random(7);
    double bell() =>
        (random.nextDouble() + random.nextDouble() + random.nextDouble()) /
            1.5 -
        1;
    return [
      for (final count in const [520, 200, 46])
        _disc([
          for (var i = 0; i < count; i++)
            if (i % 5 == 0)
              // The crowded middle.
              (bell().abs() * 0.3, random.nextDouble() * 2 * pi)
            else
              ...() {
                final d = 0.08 + 0.92 * pow(random.nextDouble(), 0.8);
                return [(d + bell() * 0.1, _arm(i % 2, d) + bell() * 0.55)];
              }(),
        ]),
    ];
  }();

  /// Soft dust along both arms.
  static final Float32List _galaxyDust = _disc([
    for (var arm = 0; arm < 2; arm++)
      for (var i = 1; i <= 11; i++) (i / 12, _arm(arm, i / 12)),
  ]);

  static Float32List _disc(List<(double, double)> polar) =>
      Float32List.fromList([
        for (final (d, a) in polar) ...[d * cos(a), d * sin(a)],
      ]);

  static final List<Float32List> _galaxyPlaces = [
    for (final stars in _galaxyStars) Float32List(stars.length),
  ];

  static double _arm(int arm, double d) => arm * pi + 4.6 * sqrt(d);

  /// Turns slowly, and shines brighter with every finished plan.
  void _galaxy(Canvas canvas, Size size, double night) {
    final cloudy = w.ambience.isOvercast ? w.ambience.amount * 0.6 : 0;
    final light =
        (0.6 + 0.4 * min(w.stars.length, 20) / 20) * night * (1 - cloudy);
    final radius = size.width * 0.47;
    final centre = Offset(
      size.width * 0.54 + w.gravity.dx * 22,
      size.height * 0.225 + (w.gravity.dy - 1) * 12,
    );
    final spin = w.time * 0.025 + w.ambience.hour / 24 * 2 * pi;
    final s = sin(spin), c = cos(spin);
    final tiltX = cos(-0.42), tiltY = sin(-0.42);
    // Turn the disc, flatten it, and tilt it, all in one step.
    final xx = radius * (c * tiltX - 0.4 * s * tiltY);
    final xy = -radius * (s * tiltX + 0.4 * c * tiltY);
    final yx = radius * (c * tiltY + 0.4 * s * tiltX);
    final yy = radius * (0.4 * c * tiltX - s * tiltY);

    for (var i = 0; i < _galaxyDust.length; i += 2) {
      final step = i ~/ 2 % 11 + 1;
      final d = step / 12;
      final x = _galaxyDust[i], y = _galaxyDust[i + 1];
      _lights.add(
        centre + Offset(x * xx + y * xy, x * yx + y * yy),
        radius * (0.27 - 0.1 * d),
        step.isEven ? const Color(0xFF7C6BFF) : const Color(0xFFE07BB5),
        0.15 * (1.1 - d) * light,
      );
    }
    _lights
      ..add(centre, radius * 0.42, const Color(0xFFFFC9A8), 0.32 * light)
      ..add(centre, radius * 0.15, const Color(0xFFFFF3E2), 0.8 * light)
      ..draw(canvas);

    const widths = [0.9, 1.5, 2.3];
    const alphas = [0.5, 0.65, 0.9];
    const colors = [Color(0xFFD9D6FF), Color(0xFFFFE6DC), Color(0xFFFFFFFF)];
    // The faintest ones are the first to go on a slow phone.
    for (var layer = w.ambience.detail > 0 ? 0 : 1; layer < 3; layer++) {
      final stars = _galaxyStars[layer], at = _galaxyPlaces[layer];
      for (var i = 0; i < stars.length; i += 2) {
        final x = stars[i], y = stars[i + 1];
        at[i] = centre.dx + x * xx + y * xy;
        at[i + 1] = centre.dy + x * yx + y * yy;
      }
      canvas.drawRawPoints(
        ui.PointMode.points,
        at,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = widths[layer]
          ..color = colors[layer].withValues(alpha: alphas[layer] * light),
      );
    }
  }

  void _meteor(Canvas canvas, Meteor m) {
    if (m.t <= 0) return;
    final light =
        sin(pi * m.t / m.life).clamp(0.0, 1.0) *
        (0.55 + 0.45 * w.ambience.night);
    final head = m.from + m.velocity * m.t;
    final tail = head - m.velocity * (0.1 + 0.2 * light);
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..strokeWidth = m.size * 1.5
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          tail,
          head,
          [
            const Color(0x00EDBB55),
            Color.fromRGBO(255, 190, 150, 0.45 * light),
            Color.fromRGBO(255, 250, 240, light),
          ],
          [0, 0.6, 1],
        ),
    );
    Glow.paint(canvas, head, m.size * 6, const Color(0xFFFFF0DC), 0.7 * light);
  }

  /// Beyond this many, the oldest stars are only points of light.
  static const _nearStars = 60;

  void _sky(Canvas canvas) {
    final flying = {for (final f in w.flights) f.orb.id};
    double size(Orb s) =>
        5 * (0.85 + 0.15 * sin(w.time * 1.6 + s.id.hashCode % 7));
    final far = max(0, w.stars.length - _nearStars);
    for (final (i, s) in w.stars.indexed) {
      if (flying.contains(s.id)) continue;
      final at = w.starPosition(s);
      _lights.add(at, size(s) * 3, s.kind.color, 0.5);
      if (i < far) _lights.add(at, 4, Colors.white, 0.9);
    }
    _lights.draw(canvas);
    for (final s in w.stars.skip(far)) {
      if (flying.contains(s.id)) continue;
      _star(canvas, w.starPosition(s), size(s), s.kind.color);
    }
  }

  /// Eight points around a star of size 1, every second one pulled in.
  static final _starShape = Path()
    ..addPolygon([
      for (var i = 0; i < 8; i++)
        Offset.fromDirection(-pi / 2 + i * pi / 4, i.isEven ? 1.6 : 0.45),
    ], true);

  void _star(Canvas canvas, Offset p, double r, Color color) {
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.scale(r);
    canvas.drawPath(
      _starShape,
      Paint()..color = Color.lerp(color, Colors.white, 0.55)!,
    );
    canvas.restore();
  }

  void _shadow(Canvas canvas, Rect base) {
    // One long shadow, thrown by the light on the horizon.
    final y = base.bottom + _foot - 4;
    // Two thin layers make a soft edge, without a costly blur.
    for (final out in const [2.0, -1.5]) {
      canvas.drawPath(
        Path()
          ..moveTo(base.left + 12 - out * 2, y - 8 - out)
          ..lineTo(base.right - 8, y - 12 - out)
          ..lineTo(base.right + base.width * 0.42 + out * 2, y + 14)
          ..lineTo(base.right + base.width * 0.1, y + 26 + out)
          ..close(),
        Paint()..color = const Color(0x40140C22),
      );
    }
  }

  void _handle(Canvas canvas, Rect rim) {
    final sway = (w.gravity.dx * 0.1 - w.lean) * 320 + w.gravity.dx * 18;
    final rise = w.topHalf * 1.22 * (w.gravity.dy < 0 ? 0.8 : 1);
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
    final r = ui.lerpDouble(f.r * 0.6, 5.5, f.t)!;
    Glow.paint(canvas, at(f.t), r * 3, f.orb.kind.color, 0.5);
    _star(canvas, at(f.t), r, f.orb.kind.color);
  }
}
