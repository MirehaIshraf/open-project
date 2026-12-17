import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'glow.dart';
import 'laptop.dart';
import 'posters.dart';
import 'robot.dart';
import 'world.dart';

const _coral = Color(0xFFE8674A);
const _brass = Color(0xFFEDBB55);
const _teal = Color(0xFF3C8A8C);
const _deepTeal = Color(0xFF245A5E);
const _hose = Color(0xFF59628F);
const _white = Color(0xFFFFFBF0);
const _wood = Color(0xFFB98255);
const _darkWood = Color(0xFF7E5138);
const _leather = Color(0xFF8A4B34);

enum _Mouth { flat, teeth, roar, grin, smirk, smile, oh, wavy, snore }

typedef _Face = ({
  /// How far the upper and the lower lids are closed.
  double lid,
  double low,

  /// Positive is angry.
  double brow,
  double high,
  double pupil,
  _Mouth mouth,
});

/// Draws the robot and everything it uses: painted tin, brass and old wood.
class RobotArt {
  RobotArt(this.canvas, this.w) : r = w.robot;

  final Canvas canvas;
  final BucketWorld w;
  final Robot r;

  static final _paint = Paint()..isAntiAlias = true;

  static Paint _fill(Color c) => _paint
    ..style = PaintingStyle.fill
    ..shader = null
    ..color = c;

  static Paint _line(Color c, double width) => _paint
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..shader = null
    ..strokeWidth = width
    ..color = c;

  /// Light from the left over a shape between [from] and [to].
  static Paint _metal(double from, double to, Color light, Color dark) =>
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(from, 0),
          Offset(to, 0),
          [light, light, dark],
          const [0, 0.45, 1],
        );

  static final _tin = _metal(-23, 24, paper, const Color(0xFFC9B48F));
  static final _enamel = _metal(-18, 18, _teal, _deepTeal);
  static final _iron = _metal(
    -16,
    16,
    const Color(0xFF4A5190),
    const Color(0xFF23264D),
  );

  static _Face _faceOf(Look look) => switch (look) {
    Look.neutral => (
      lid: 0.22,
      low: 0,
      brow: 0.1,
      high: 0,
      pupil: 1,
      mouth: _Mouth.flat,
    ),
    Look.annoyed => (
      lid: 0.4,
      low: 0.06,
      brow: 0.38,
      high: 2,
      pupil: 0.9,
      mouth: _Mouth.teeth,
    ),
    Look.furious => (
      lid: 0.26,
      low: 0.12,
      brow: 0.62,
      high: 3,
      pupil: 0.62,
      mouth: _Mouth.roar,
    ),
    Look.happy => (
      lid: 1,
      low: 0,
      brow: -0.15,
      high: -3,
      pupil: 1,
      mouth: _Mouth.grin,
    ),
    Look.smug => (
      lid: 0.46,
      low: 0.1,
      brow: -0.1,
      high: -1,
      pupil: 1,
      mouth: _Mouth.smirk,
    ),
    Look.relieved => (
      lid: 1,
      low: 0,
      brow: -0.32,
      high: -2,
      pupil: 1,
      mouth: _Mouth.smile,
    ),
    Look.tired => (
      lid: 0.58,
      low: 0.16,
      brow: -0.42,
      high: 0,
      pupil: 0.9,
      mouth: _Mouth.wavy,
    ),
    Look.shocked => (
      lid: 0,
      low: 0,
      brow: -0.1,
      high: -6,
      pupil: 0.5,
      mouth: _Mouth.oh,
    ),
    Look.asleep => (
      lid: 1,
      low: 0,
      brow: -0.1,
      high: 0,
      pupil: 1,
      mouth: _Mouth.snore,
    ),
    Look.wary => (
      lid: 0.42,
      low: 0.3,
      brow: 0.28,
      high: 3,
      pupil: 0.85,
      mouth: _Mouth.flat,
    ),
    Look.dizzy => (
      lid: 0,
      low: 0,
      brow: -0.3,
      high: -3,
      pupil: 0,
      mouth: _Mouth.wavy,
    ),
    Look.proud => (
      lid: 0.08,
      low: 0.1,
      brow: -0.38,
      high: -3,
      pupil: 1.35,
      mouth: _Mouth.smile,
    ),
  };

  // What goes where.

  /// Its trampoline and itself, behind the balls that lie outside.
  void behind() {
    if (r.trampoline case final x?) _trampoline(Offset(x, w.ground));
    if (!r.isHere || r.isOnNet) return;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(r.x, w.ground + 1),
        width: 52 * r.u / (1 + r.lift * 0.01),
        height: 8 * r.u,
      ),
      _fill(const Color(0x55140C22)),
    );
    _inFrame(_body);
  }

  /// Its hands, its plane and its words, in front of them.
  void front() {
    if (r.isHere && !r.isOnNet && r.carried != null) {
      _inFrame(() {
        _hand(r.left);
        _hand(r.right);
      });
    }
    if (r.cannon case final at?) _cannon(at);
    if (r.plane case final at?) _plane(at);
    for (final p in r.puffs) {
      final t = p.age / Puff.life;
      canvas.drawCircle(
        p.at,
        p.size * (0.5 + t),
        _fill(p.color.withValues(alpha: 0.5 * (1 - t))),
      );
    }
    if (r.isHere || r.plane != null) _extras();
  }

  /// On top of the net, inside the bucket's frame.
  void onNet() {
    if (!r.isHere || !r.isOnNet) return;
    // The robot stands upright even where the bucket leans.
    canvas.save();
    _toScreen();
    _inFrame(_body);
    canvas.restore();
  }

  /// Undoes the bucket's own frame.
  void _toScreen() {
    final foot = Offset(w.cx, w.bottom + 26);
    canvas
      ..translate(foot.dx, foot.dy)
      ..rotate(-w.lean)
      ..translate(-foot.dx - w.shift.dx, -foot.dy - w.shift.dy);
  }

  void _inFrame(void Function() draw) {
    final at = r.feet;
    final side = r.turn.abs() < 0.06 ? 0.06 : r.turn;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(r.u * side, r.u)
      // On its back, the net carries its back and not its feet.
      ..translate(0, -sin(min(0.0, r.lean).abs()) * 13)
      ..rotate(r.lean);
    draw();
    canvas.restore();
  }

  /// Everything of the upper body moves down by this.
  double get _down =>
      r.crouch * 12 +
      (r.isSitting ? 11 : 0) +
      (r.isWalking ? sin(r.stride * 2).abs() * 1.6 : sin(w.time * 2) * 0.5);

  void _body() {
    final down = _down;
    _leg(-7, down, 0);
    _leg(7, down, pi);
    if (r.gear == Gear.net) _netRoll(down);
    _arm(-1, r.left, down);

    canvas.save();
    canvas.translate(0, down);
    _torso();
    canvas.translate(0, -80);
    _head();
    canvas.restore();

    _gearBehindHand();
    _arm(1, r.right, down);
    _hand(r.left);
    _hand(r.right);
  }

  void _leg(double x, double down, double phase) {
    final swing = r.isWalking ? sin(r.stride + phase) : 0.0;
    final up = r.isWalking ? max(0.0, cos(r.stride + phase)) * 6 : 0.0;
    final lying = r.lean < -0.6;
    var foot = Offset(x * 1.15 + swing * 10, -up);
    if (r.isSitting) foot = Offset(22 + x * 0.6, 0);
    if (lying && x > 0) foot = const Offset(-4, -5);
    final hip = Offset(x, -24 + down);
    final knee = lying && x > 0
        ? const Offset(20, -20)
        : Offset.lerp(hip, foot, 0.5)! +
              Offset(4 + r.crouch * 7, r.isSitting ? -9 : 0);
    final path = Path()
      ..moveTo(hip.dx, hip.dy)
      ..quadraticBezierTo(knee.dx, knee.dy, foot.dx, foot.dy - 7);
    canvas
      ..drawPath(path, _line(const Color(0xFF39406E), 7))
      ..drawPath(path, _line(_hose, 3.5))
      ..save()
      ..translate(foot.dx, foot.dy)
      ..rotate(swing < 0 ? swing * 0.4 : 0)
      ..drawPath(_boot, _fill(_coral))
      ..drawRRect(
        RRect.fromLTRBR(-7.5, -2.6, 10.5, 0, const Radius.circular(1.3)),
        _fill(ink),
      )
      ..drawLine(const Offset(-5, -8.5), const Offset(4, -8.5), _line(paper, 2))
      ..restore();
  }

  static final _boot = Path()
    ..moveTo(-6, -10)
    ..lineTo(4, -10)
    ..quadraticBezierTo(4.5, -6.5, 8, -6)
    ..quadraticBezierTo(10.8, -5, 10, -1)
    ..lineTo(-6.8, -1)
    ..close();

  void _arm(double side, Offset hand, double down) {
    final shoulder = Offset(side * 17, -52 + down);
    final middle = Offset.lerp(shoulder, hand, 0.5)!;
    final long = (hand - shoulder).distance;
    final slack = max(0.0, 38 - long) * 0.55 + 4;
    final path = Path()
      ..moveTo(shoulder.dx, shoulder.dy)
      ..quadraticBezierTo(
        middle.dx + side * slack,
        middle.dy + slack * 0.5,
        hand.dx,
        hand.dy,
      );
    canvas
      ..drawPath(path, _line(const Color(0xFF39406E), 6.4))
      ..drawPath(path, _line(_hose, 3))
      ..drawCircle(shoulder, 5, _fill(_brass));
  }

  void _hand(Offset at) {
    if (r.gear == Gear.glove && at == r.right) return;
    canvas
      ..drawCircle(at, 5.8, _fill(paper))
      ..drawCircle(at + const Offset(4, -3.6), 2.5, _fill(paper))
      ..drawCircle(
        at + const Offset(1, 1.6),
        3.6,
        _fill(const Color(0x22181A33)),
      );
  }

  void _torso() {
    final body = RRect.fromLTRBAndCorners(
      -18,
      -60,
      18,
      -22,
      topLeft: const Radius.circular(9),
      topRight: const Radius.circular(9),
      bottomLeft: const Radius.circular(13),
      bottomRight: const Radius.circular(13),
    );
    canvas
      ..drawRect(const Rect.fromLTRB(-7, -66, 7, -58), _fill(_hose))
      ..drawRRect(body, _enamel)
      ..drawRect(const Rect.fromLTRB(-17.8, -30, 17.8, -27), _fill(_brass));
    for (final x in const [-13.0, 13.0]) {
      canvas.drawCircle(Offset(x, -54), 1.3, _fill(const Color(0x88F2E8D5)));
    }
    // How much more it will take.
    const at = Offset(0, -43);
    canvas
      ..drawCircle(at, 9.6, _fill(_brass))
      ..drawCircle(at, 7.8, _fill(_white));
    final dial = Rect.fromCircle(center: at, radius: 5.8);
    canvas
      ..drawArc(dial, -pi, 1.9, false, _line(const Color(0xFF6FA98B), 2))
      ..drawArc(dial, -pi + 2.2, 0.94, false, _line(_coral, 2));
    final full = (r.temper / 5).clamp(0.0, 1.0);
    final shiver = full > 0.7 ? sin(w.time * 47) * 0.09 : 0;
    canvas
      ..drawLine(
        at,
        at + Offset.fromDirection(-pi + 0.15 + 2.85 * full + shiver, 6),
        _line(ink, 1.5),
      )
      ..drawCircle(at, 1.6, _fill(ink));
  }

  /// Around the middle of the head.
  void _head({bool isPilot = false}) {
    final look = r.look;
    final face = _faceOf(look);
    final heat = look == Look.furious ? 0.55 : 0.0;

    if (!isPilot) {
      // The antenna wobbles with every step and lights up in anger.
      final sway = sin(w.time * 5 + r.stride) * 2 - r.lean * 6;
      final tip = Offset(sway, -29);
      canvas.drawLine(const Offset(0, -16), tip, _line(_hose, 2.2));
      final isAlarmed = look == Look.furious && sin(w.time * 16) > 0;
      final bulb = look == Look.asleep
          ? const Color(0xFF8A7C6A)
          : isAlarmed
          ? const Color(0xFFFF5236)
          : _brass;
      if (look != Look.asleep) {
        Glow.paint(canvas, tip, 13, bulb, isAlarmed ? 0.9 : 0.35);
      }
      canvas.drawCircle(tip, 3.8, _fill(bulb));
    }
    for (final x in const [-26.0, 22.0]) {
      canvas.drawRRect(
        RRect.fromLTRBR(x, -7, x + 4, 7, const Radius.circular(2)),
        _fill(_coral),
      );
    }
    final skull = RRect.fromLTRBAndCorners(
      -23,
      -17,
      23,
      17,
      topLeft: const Radius.circular(15),
      topRight: const Radius.circular(15),
      bottomLeft: const Radius.circular(8),
      bottomRight: const Radius.circular(8),
    );
    canvas.drawRRect(skull, _tin);
    if (heat > 0) {
      canvas.drawRRect(skull, _fill(_coral.withValues(alpha: heat)));
    }
    // An old dent, mended by hand.
    canvas
      ..drawLine(const Offset(12, -13), const Offset(17, -9), _seam)
      ..drawLine(const Offset(13, -9.5), const Offset(15.5, -12.5), _seam);

    if (look == Look.happy || look == Look.proud || look == Look.relieved) {
      for (final x in const [-17.0, 17.0]) {
        canvas.drawCircle(
          Offset(x, 5),
          3.6,
          _fill(_coral.withValues(alpha: 0.35)),
        );
      }
    }
    _eye(-9.5, face, look);
    _eye(9.5, face, look);
    _mouth(face.mouth);
    if (isPilot) {
      canvas
        ..drawPath(_cap, _fill(_leather))
        ..drawLine(const Offset(-23, -9), const Offset(23, -9), _line(ink, 2));
      for (final x in const [-8.0, 8.0]) {
        canvas
          ..drawCircle(Offset(x, -13), 6.4, _fill(_brass))
          ..drawCircle(Offset(x, -13), 4.6, _fill(const Color(0xFF9FD0D6)))
          ..drawCircle(Offset(x - 1.5, -14.5), 1.5, _fill(_white));
      }
    }
  }

  static Paint get _seam => _line(const Color(0xFFA08C69), 1.3);

  /// A leather helmet.
  static final _cap = Path()
    ..moveTo(-24, -6)
    ..quadraticBezierTo(-25, -20, -9, -20.5)
    ..lineTo(9, -20.5)
    ..quadraticBezierTo(25, -20, 24, -6)
    ..quadraticBezierTo(0, -13, -24, -6)
    ..close();

  void _eye(double x, _Face face, Look look) {
    final at = Offset(x, -3);
    const big = 7.6;
    final side = x.sign;
    if (look == Look.dizzy) {
      canvas.drawCircle(at, big, _fill(_white));
      final spiral = Path()..moveTo(at.dx, at.dy);
      for (var i = 1; i <= 22; i++) {
        final p =
            at + Offset.fromDirection(i * 0.62 + w.time * 9 * side, i * 0.28);
        spiral.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(spiral, _line(ink, 1.4));
    } else if (face.lid >= 1) {
      // Closed: up in joy, down in peace.
      final isJoy = look == Look.happy;
      canvas.drawArc(
        Rect.fromCenter(
          center: at + Offset(0, isJoy ? 3 : -2),
          width: 12,
          height: 10,
        ),
        isJoy ? pi : 0,
        pi,
        false,
        _line(ink, 2.6),
      );
    } else {
      canvas
        ..drawCircle(at, big + 1.2, _fill(const Color(0xFFB79F77)))
        ..drawCircle(at, big, _fill(_white));
      final size = 3.5 * face.pupil;
      final seen = at + r.eyes * (big - size - 1);
      canvas
        ..drawCircle(seen, size, _fill(ink))
        ..drawCircle(
          seen + Offset(-size * 0.35, -size * 0.4),
          size * 0.34,
          _fill(_white),
        );
      final lid = r.isBlinking ? 1.0 : face.lid;
      final eye = Rect.fromCircle(center: at, radius: big + 0.4);
      final shade = look == Look.furious
          ? const Color(0xFFC95B43)
          : const Color(0xFFD3BF98);
      if (lid > 0.02) {
        final half = acos(1 - 2 * min(1, lid));
        // The inner corners go down with the brows.
        canvas.drawArc(
          eye,
          -pi / 2 - half - side * face.brow * 0.7,
          2 * half,
          false,
          _fill(shade),
        );
      }
      if (face.low > 0.02) {
        final half = acos(1 - 2 * face.low);
        canvas.drawArc(eye, pi / 2 - half, 2 * half, false, _fill(shade));
      }
    }
    // Two thick brushes. One of them has its own opinion.
    final isRaised = look == Look.smug && x > 0;
    canvas
      ..save()
      ..translate(x * 1.03, -13.5 + face.high + (isRaised ? -4 : 0))
      ..rotate(isRaised ? -0.3 : -side * face.brow)
      ..drawLine(const Offset(-6.6, 0), const Offset(6.6, 0), _line(ink, 4.4))
      ..restore();
    if (look == Look.proud && x < 0) {
      // Only oil.
      final t = w.time * 0.6 % 1;
      canvas.drawCircle(
        at + Offset(-5, 7 + t * 9),
        1.9 * (1 - t * 0.4),
        _fill(const Color(0xFF6C97DB).withValues(alpha: 1 - t)),
      );
    }
  }

  void _mouth(_Mouth mouth) {
    switch (mouth) {
      case _Mouth.flat:
        // Two lower teeth that never learned to stay inside.
        for (final x in const [-5.5, 2.5]) {
          canvas.drawRRect(
            RRect.fromLTRBR(x, 6, x + 3.4, 10.4, const Radius.circular(0.8)),
            _fill(_white),
          );
        }
        canvas.drawLine(
          const Offset(-9, 10.4),
          const Offset(9, 10),
          _line(ink, 2.2),
        );
      case _Mouth.teeth:
        canvas
          ..save()
          ..translate(2, 9.5)
          ..rotate(-0.16);
        _gritted(8.5, 3.6);
        canvas.restore();
      case _Mouth.roar:
        canvas
          ..save()
          ..translate(0, 9.5)
          ..scale(1, 1 + 0.12 * sin(w.time * 38));
        _gritted(13, 5.2);
        canvas.restore();
      case _Mouth.grin:
        const open = Rect.fromLTRB(-10, -2, 10, 15);
        canvas
          ..drawArc(open, 0, pi, true, _fill(ink))
          ..drawRect(const Rect.fromLTRB(-7.6, 6.4, 7.6, 8.8), _fill(_white))
          ..drawOval(const Rect.fromLTRB(-4.5, 11, 4.5, 14.6), _fill(_coral));
      case _Mouth.smirk:
        canvas
          ..drawPath(
            Path()
              ..moveTo(-6, 10.5)
              ..quadraticBezierTo(5, 12, 10.5, 5.5),
            _line(ink, 2.4),
          )
          ..drawLine(
            const Offset(9, 3.8),
            const Offset(12.4, 6),
            _line(ink, 1.8),
          );
      case _Mouth.smile:
        canvas.drawArc(
          const Rect.fromLTRB(-6, 3, 6, 12),
          0.25,
          pi - 0.5,
          false,
          _line(ink, 2.4),
        );
      case _Mouth.oh:
        canvas.drawOval(const Rect.fromLTRB(-4.4, 4.5, 4.4, 14.5), _fill(ink));
      case _Mouth.wavy:
        canvas.drawPath(
          Path()
            ..moveTo(-8, 10)
            ..quadraticBezierTo(-5, 6, -2.5, 9.5)
            ..quadraticBezierTo(0, 13, 2.8, 9.5)
            ..quadraticBezierTo(5.5, 6, 8, 10),
          _line(ink, 2.3),
        );
      case _Mouth.snore:
        final breath = 0.5 + 0.5 * sin(w.time * 1.8);
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(1, 9.5),
            width: 4 + 2 * breath,
            height: 3 + 4 * breath,
          ),
          _fill(ink),
        );
    }
  }

  void _gritted(double half, double high) {
    canvas.drawRRect(
      RRect.fromLTRBR(-half, -high, half, high, const Radius.circular(3)),
      _fill(ink),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        -half + 1.5,
        -high + 1.3,
        half - 1.5,
        high - 1.3,
        const Radius.circular(1.8),
      ),
      _fill(_white),
    );
    final line = _line(ink, 1);
    canvas.drawLine(Offset(-half, 0), Offset(half, 0), line);
    for (var x = -half + 4; x < half - 1; x += 4.2) {
      canvas.drawLine(Offset(x, -high), Offset(x, high), line);
    }
  }

  // Its things.

  void _gearBehindHand() {
    final at = r.right;
    switch (r.gear) {
      case Gear.none || Gear.net:
        break;
      case Gear.glove:
        canvas
          ..save()
          ..translate(at.dx, at.dy);
        for (final (dx, dy) in const [
          (-12.0, -6.0),
          (-6.0, -14.0),
          (2.0, -16.0),
          (10.0, -12.0),
        ]) {
          canvas.drawCircle(Offset(dx, dy), 5.6, _fill(_leather));
        }
        canvas
          ..drawCircle(const Offset(0, -3), 13, _fill(_leather))
          ..drawCircle(const Offset(0, -4), 7.5, _fill(_darkWood))
          ..drawArc(
            const Rect.fromLTRB(-11, -14, 11, 8),
            0.4,
            2.4,
            false,
            _line(_brass, 1.3),
          )
          ..restore();
      case Gear.hammer:
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(at.dy < -80 ? -0.5 : 1.15)
          ..drawLine(const Offset(0, 6), const Offset(0, -24), _line(_wood, 4))
          ..drawRRect(
            RRect.fromLTRBR(-11, -32, 9, -22, const Radius.circular(2)),
            _fill(const Color(0xFF6E76A8)),
          )
          ..restore();
      case Gear.broom:
        final foot = Offset(at.dx + 9, -9);
        canvas
          ..drawLine(Offset(at.dx - 10, -88), foot, _line(_wood, 3.4))
          ..drawPath(
            Path()
              ..moveTo(foot.dx - 5, foot.dy - 5)
              ..lineTo(foot.dx + 5, foot.dy - 5)
              ..lineTo(foot.dx + 11, 0)
              ..lineTo(foot.dx - 10, 0)
              ..close(),
            _fill(_brass),
          )
          ..drawLine(
            foot + const Offset(-6, -1),
            foot + const Offset(7, -1),
            _line(_coral, 2),
          );
      case Gear.can:
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(0.32)
          ..drawArc(
            const Rect.fromLTRB(-9, -7, 9, 12),
            pi,
            pi,
            false,
            _line(_deepTeal, 2.4),
          )
          ..drawLine(const Offset(9, 14), const Offset(26, 3), _line(_coral, 4))
          ..drawRRect(
            RRect.fromLTRBR(-11, 3, 11, 20, const Radius.circular(3)),
            _fill(_coral),
          )
          ..drawRect(const Rect.fromLTRB(-11, 8, 11, 10.5), _fill(_brass))
          ..drawOval(const Rect.fromLTRB(22, -3, 32, 5), _fill(_brass))
          ..restore();
        for (var i = 0; i < 6; i++) {
          final t = (w.time * 1.9 + i / 6) % 1;
          canvas.drawCircle(
            Offset(at.dx + 26 + i % 3 * 3 + t * 9, at.dy + 13 + t * t * 40),
            1.5,
            _fill(const Color(0xCC8FC3E8)),
          );
        }
      case Gear.paper:
        final middle = Offset.lerp(r.left, at, 0.5)!;
        canvas
          ..save()
          ..translate(middle.dx, middle.dy - 4)
          ..rotate(0.06 + sin(w.time * 0.7) * 0.03)
          ..drawRect(const Rect.fromLTRB(-15, -16, 15, 16), _fill(_white))
          ..drawRect(const Rect.fromLTRB(-12.5, -13, 12.5, -9), _fill(ink))
          ..drawRect(const Rect.fromLTRB(-12.5, -6, -1, 5), _fill(_brass))
          ..drawCircle(const Offset(-6.8, -0.5), 3.2, _fill(_coral));
        for (var y = -5.0; y < 14; y += 3) {
          canvas.drawLine(
            Offset(y < 6 ? 2 : -12, y),
            Offset(12, y),
            _line(const Color(0x88181A33), 0.9),
          );
        }
        canvas.restore();
      case Gear.cup:
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          // It never spills a drop.
          ..rotate(-r.lean)
          ..drawLine(
            const Offset(3, -4),
            const Offset(8, -19),
            _line(_wood, 1.4),
          )
          ..drawArc(
            const Rect.fromLTRB(0, -24, 17, -10),
            pi,
            pi,
            true,
            _fill(const Color(0xFFF2849A)),
          )
          ..drawPath(
            Path()
              ..moveTo(-8, -8)
              ..lineTo(8, -8)
              ..lineTo(4, 5)
              ..lineTo(-4, 5)
              ..close(),
            _fill(_brass),
          )
          ..drawOval(const Rect.fromLTRB(-8, -10, 8, -6), _fill(_coral))
          ..restore();
    }
  }

  void _netRoll(double down) {
    canvas
      ..save()
      ..translate(-5, -60 + down)
      ..rotate(-0.2)
      ..drawRRect(
        RRect.fromLTRBR(-32, -8, 30, 8, const Radius.circular(8)),
        _fill(const Color(0xFFD9C49A)),
      );
    final rope = _line(const Color(0xFF9C8458), 1.2);
    for (var x = -28.0; x < 26; x += 7) {
      canvas
        ..drawLine(Offset(x, -7), Offset(x + 7, 7), rope)
        ..drawLine(Offset(x + 7, -7), Offset(x, 7), rope);
    }
    canvas.restore();
  }

  void _trampoline(Offset at) {
    final dip = sin(r.boing * 9) * r.boing * 12;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(r.u);
    for (final x in const [-36.0, -14.0, 14.0, 36.0]) {
      canvas.drawLine(Offset(x, -20), Offset(x * 1.1, 0), _line(_hose, 3.6));
    }
    canvas
      ..drawOval(
        const Rect.fromLTRB(-44, -31, 44, -13),
        _fill(const Color(0xFF2B2F5C)),
      )
      ..drawOval(
        Rect.fromLTRB(-34, -28 + dip, 34, -16 + dip),
        _fill(const Color(0xFF3F4680)),
      )
      ..drawOval(const Rect.fromLTRB(-44, -31, 44, -13), _line(_coral, 5));
    for (var i = 0; i < 14; i++) {
      final a = i * pi / 7;
      canvas.drawCircle(
        Offset(cos(a) * 44, -22 + sin(a) * 9),
        1.8,
        _fill(paper),
      );
    }
    canvas.restore();
  }

  void _cannon(Offset at) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..drawOval(
        Rect.fromCenter(
          center: const Offset(0, 1),
          width: 96 * r.u,
          height: 11 * r.u,
        ),
        _fill(const Color(0x55140C22)),
      )
      ..scale(r.u * r.cannonSide, r.u)
      ..drawLine(const Offset(-4, -16), const Offset(-40, -3), _line(_wood, 7))
      ..save()
      ..translate(0, -24)
      ..rotate(r.cannonTilt)
      ..translate(-r.recoil * 9, 0)
      ..rotate(pi / 2)
      // Upright now, with its mouth on top.
      ..drawPath(_barrel, _iron)
      ..drawRect(const Rect.fromLTRB(-15.6, -4, 15.6, 1), _fill(_brass))
      ..drawRect(const Rect.fromLTRB(-13.6, -33, 13.6, -29), _fill(_brass))
      ..drawOval(const Rect.fromLTRB(-17, -57, 17, -46), _fill(_brass))
      ..drawOval(const Rect.fromLTRB(-13, -55, 13, -48), _fill(ink))
      ..drawCircle(const Offset(0, 21), 4.6, _fill(_brass))
      ..restore()
      ..drawCircle(const Offset(0, -15), 15.5, _fill(_coral))
      ..drawCircle(const Offset(0, -15), 11, _fill(const Color(0xFF8E3527)));
    final turn = at.dx / (15 * r.u) * r.cannonSide;
    for (var i = 0; i < 4; i++) {
      final spoke = Offset.fromDirection(turn + i * pi / 4, 12);
      canvas.drawLine(
        const Offset(0, -15) - spoke,
        const Offset(0, -15) + spoke,
        _line(_coral, 2.8),
      );
    }
    canvas
      ..drawCircle(const Offset(0, -15), 4, _fill(_brass))
      ..restore();
  }

  static final _barrel = Path()
    ..moveTo(-12.5, -52)
    ..lineTo(12.5, -52)
    ..lineTo(16, 4)
    ..quadraticBezierTo(16, 20, 0, 20)
    ..quadraticBezierTo(-16, 20, -16, 4)
    ..close();

  /// Two wings, two propellers, and a lot of string. It flies to the right.
  void _plane(Offset at) {
    for (final b in r.towed) {
      final hook = at + Offset(0, 22 * r.u);
      final top = b.pos - Offset(0, b.r);
      canvas
        ..drawLine(hook, top, _line(paper, 1.8))
        ..drawCircle(top, 3.4 * r.u, _line(_brass, 2.4));
    }
    final shake = 0.02 + r.temper * 0.005;
    canvas
      ..save()
      ..translate(at.dx, at.dy + sin(w.time * 31) * 1.2)
      ..scale(r.u * r.planeSide, r.u)
      ..rotate(r.planeTilt + sin(w.time * 23) * shake);
    _flyer(isFlying: true);
    canvas.restore();
  }

  /// Waiting for the next time.
  void parked(Offset at, double size) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(size);
    _flyer(isFlying: false);
    canvas.restore();
  }

  void _flyer({required bool isFlying}) {
    final stick = _line(_wood, 2);
    // Tail and nose on thin booms.
    canvas
      ..drawLine(const Offset(-14, -34), const Offset(-62, -18), stick)
      ..drawLine(const Offset(-22, 12), const Offset(-62, -8), stick)
      ..drawLine(const Offset(16, -30), const Offset(62, -10), stick)
      ..drawLine(const Offset(14, 12), const Offset(62, -4), stick);
    for (final x in const [-66.0, -58.0]) {
      canvas.drawRRect(
        RRect.fromLTRBR(x - 4, -32, x + 4, 2, const Radius.circular(3)),
        _fill(x < -60 ? const Color(0xFFD9C7A4) : paper),
      );
    }
    canvas
      ..drawRect(const Rect.fromLTRB(-62, -18, -54, -12), _fill(_coral))
      ..drawLine(const Offset(54, -14), const Offset(72, -18), _line(paper, 5))
      ..drawLine(const Offset(54, -1), const Offset(72, -5), _line(paper, 5));

    // Far struts, the lower wing, and what sits on it.
    for (final x in const [-6.0, 24.0]) {
      canvas.drawLine(Offset(x, -46), Offset(x, -4), _line(_darkWood, 1.8));
    }
    _wing(42);
    canvas.drawRRect(
      RRect.fromLTRBR(-22, -4, -8, 12, const Radius.circular(2)),
      _fill(const Color(0xFF39406E)),
    );
    if (isFlying) {
      _scarf();
      canvas
        ..drawRRect(
          RRect.fromLTRBR(-8, -8, 14, 12, const Radius.circular(6)),
          _enamel,
        )
        ..save()
        ..translate(5, -18)
        ..scale(0.74);
      _head(isPilot: true);
      canvas
        ..restore()
        ..drawLine(const Offset(10, -2), const Offset(24, 2), _line(_hose, 4))
        ..drawCircle(const Offset(24, 2), 4, _fill(paper));
    }

    _wing(0);
    // Near struts, crossed with wire.
    final wire = _line(const Color(0x99F2E8D5), 0.9);
    for (final (a, b) in const [(-34.0, -13.0), (-13.0, 8.0)]) {
      canvas
        ..drawLine(Offset(a, -28), Offset(b, 14), wire)
        ..drawLine(Offset(b, -28), Offset(a, 14), wire);
    }
    for (final x in const [-34.0, -13.0, 8.0]) {
      canvas.drawLine(Offset(x, -28), Offset(x, 14), _line(_wood, 2.4));
    }
    // Landing on skids, if it is lucky.
    canvas.drawPath(
      Path()
        ..moveTo(-28, 26)
        ..lineTo(24, 26)
        ..quadraticBezierTo(36, 25, 40, 12),
      _line(_darkWood, 2.6),
    );
    for (final x in const [-20.0, 4.0]) {
      canvas.drawLine(Offset(x, 14), Offset(x + 3, 26), _line(_darkWood, 2));
    }
    for (final (x, y) in const [(-20.0, -24.0), (-40.0, -5.0)]) {
      _propeller(Offset(x, y), isFlying ? w.time * 40 : x);
    }
  }

  void _wing(double y) {
    canvas
      ..save()
      ..translate(0, y)
      ..drawPath(
        _wingShape.shift(const Offset(0, 3)),
        _fill(const Color(0xFFB9A47C)),
      )
      ..drawPath(_wingShape, _fill(y == 0 ? paper : const Color(0xFFE2D3B2)));
    final rib = _line(const Color(0x33181A33), 1);
    for (var i = 1; i < 6; i++) {
      final t = i / 6;
      final tip = Offset.lerp(
        const Offset(-37, -28),
        const Offset(-10, -47),
        t,
      )!;
      canvas.drawLine(tip, tip + const Offset(47, 0), rib);
    }
    if (y == 0) {
      canvas
        ..drawPath(_patch, _fill(_coral))
        ..drawPath(_patch, _line(const Color(0xFF8E3527), 0.9));
    }
    canvas.restore();
  }

  static final _wingShape = Path()
    ..moveTo(-37, -28)
    ..lineTo(8, -28)
    ..quadraticBezierTo(14, -30, 18, -33)
    ..lineTo(34, -45)
    ..quadraticBezierTo(36, -47, 32, -47)
    ..lineTo(-10, -47)
    ..close();

  static final _patch = Path()
    ..moveTo(-22, -32)
    ..lineTo(-10, -32)
    ..lineTo(-1, -39)
    ..lineTo(-13, -39)
    ..close();

  void _propeller(Offset at, double spin) {
    canvas
      ..drawOval(
        Rect.fromCenter(center: at, width: 9, height: 40),
        _fill(const Color(0x33F2E8D5)),
      )
      ..drawLine(
        at + Offset(cos(spin) * 2, sin(spin) * 20),
        at - Offset(cos(spin) * 2, sin(spin) * 20),
        _line(_wood, 3.4),
      )
      ..drawCircle(at, 2.6, _fill(_brass));
  }

  void _scarf() {
    double wave(double x) => sin(w.time * 14 + x * 0.12) * -x * 0.1;
    final path = Path()..moveTo(0, -4);
    for (var x = -6.0; x >= -48; x -= 6) {
      path.lineTo(x, -6 + wave(x));
    }
    canvas.drawPath(path, _line(_coral, 6));
  }

  // Over everything else.

  static ({String text, double width, TextPainter painter})? _written;

  /// A font arrived late, so the words are laid out anew.
  static void rewrite() {
    _written?.painter.dispose();
    _written = null;
  }

  void _extras() {
    final u = r.u;
    final lying = r.lean < -0.6;
    final Offset head;
    if (r.plane case final plane?) {
      head = plane - Offset(0, 14 * u);
    } else {
      final long = (80 - r.crouch * 12) * u;
      final lean = r.lean * r.turn;
      head = r.feet + Offset(sin(lean) * long, -cos(lean) * long - 8 * u);
    }
    if (r.look == Look.dizzy) {
      for (var i = 0; i < 4; i++) {
        final a = w.time * 5 + i * pi / 2;
        canvas.drawCircle(
          head + Offset(cos(a) * 32, sin(a) * 8 - 22) * u,
          3.4 * u,
          _fill(i.isEven ? _brass : paper),
        );
      }
    } else if (r.look == Look.tired) {
      final t = w.time * 0.7 % 1;
      final drop = head + Offset(27 * r.turn, -8 + t * 20) * u;
      canvas.drawCircle(
        drop,
        3 * u * (1 - t * 0.3),
        _fill(const Color(0xFF8FC3E8).withValues(alpha: 1 - t)),
      );
    } else if (r.look == Look.asleep && r.line == null) {
      for (var i = 0; i < 3; i++) {
        final t = (w.time * 0.28 + i / 3) % 1;
        final s = (4 + t * 6) * u;
        final p = head + Offset(14 + t * 26 + sin(t * 7) * 4, -24 - t * 44) * u;
        canvas.drawPath(
          Path()
            ..moveTo(p.dx - s / 2, p.dy - s / 2)
            ..lineTo(p.dx + s / 2, p.dy - s / 2)
            ..lineTo(p.dx - s / 2, p.dy + s / 2)
            ..lineTo(p.dx + s / 2, p.dy + s / 2),
          _line(paper.withValues(alpha: sin(t * pi)), 2 * u),
        );
      }
    }
    if (r.line case final line?) {
      final ball = r.carried;
      final top = ball == null
          ? head.dy - (r.plane != null ? 44 : (lying ? 26 : 34)) * u
          : min(head.dy - 34 * u, ball.pos.dy - ball.r - 4);
      // High up in its plane there is only room below.
      var below = top;
      if (r.plane case final plane?) {
        below = plane.dy + 36 * u;
        for (final b in r.towed) {
          below = max(below, b.pos.dy + b.r + 4);
        }
      }
      _bubble(line, Offset(head.dx, top), below);
    }
  }

  /// What it says, above [at] or under [below], and always on the screen.
  void _bubble(String text, Offset at, double below) {
    final size = w.size;
    final width = min(250.0, size.width * 0.66);
    if (_written?.text != text || _written?.width != width) {
      rewrite();
      _written = (
        text: text,
        width: width,
        painter: TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontFamily: 'Roboto',
              fontFamilyFallback: fallbackFonts,
              fontSize: r.isCursing ? 21 : 15,
              height: 1.2,
              letterSpacing: r.isCursing ? 2 : 0,
              fontWeight: r.isCursing ? FontWeight.w900 : FontWeight.w600,
              color: r.isCursing ? _white : ink,
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width),
      );
    }
    final words = _written!.painter;
    final pad = r.isCursing ? const Offset(26, 20) : const Offset(15, 10);
    final box = Size(words.width + pad.dx * 2, words.height + pad.dy * 2);
    const edge = 10.0, tail = 13.0;
    final left = (at.dx - box.width / 2).clamp(
      edge,
      max(edge, size.width - box.width - edge),
    );
    // Below the title and the buttons at the top.
    final highest = size.height * 0.1;
    final isBelow = at.dy - box.height - tail < highest && below > at.dy;
    final top = max(
      highest,
      isBelow ? below + tail : at.dy - box.height - tail,
    );
    final rect = Offset(left.toDouble(), top) & box;
    final root = at.dx.clamp(rect.left + 26, rect.right - 26);

    final pop = Curves.easeOutBack.transform((r.lineAge / 0.2).clamp(0.0, 1.0));
    final tip = isBelow ? rect.top - tail : rect.bottom + tail;
    canvas
      ..save()
      ..translate(root, tip)
      ..scale(0.6 + 0.4 * pop)
      ..translate(-root, -tip);
    final Path shape;
    if (r.isCursing) {
      final centre = rect.center;
      const spikes = 16;
      final shiver = sin(w.time * 40) * 1.5;
      shape = Path()
        ..addPolygon([
          for (var i = 0; i < spikes * 2; i++)
            centre +
                Offset(
                      cos(i * pi / spikes) * box.width,
                      sin(i * pi / spikes) * box.height,
                    ) *
                    ((i.isEven ? 0.6 + (i * 7 % 5) * 0.025 : 0.46)) +
                Offset(i.isEven ? shiver : 0, 0),
        ], true);
    } else {
      // Both parts run the same way round, or they would cut each other out.
      final side = isBelow ? -9 : 9;
      final edge = isBelow ? rect.top + 1 : rect.bottom - 1;
      shape = Path()
        ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(17)))
        ..moveTo(root + side, edge)
        ..lineTo(at.dx.clamp(root - 16, root + 16), tip)
        ..lineTo(root - side, edge)
        ..close();
    }
    canvas
      ..drawPath(
        shape.shift(const Offset(3, 4)),
        _fill(const Color(0x66140C22)),
      )
      ..drawPath(shape, _fill(r.isCursing ? _coral : paper));
    words.paint(canvas, rect.topLeft + pad);
    canvas.restore();
  }
}
