import 'dart:math';

import 'package:flutter/scheduler.dart';

/// Watches how long frames really take on this phone, and lowers the detail of
/// the scene when it cannot keep up. One clean step at a time, never back and
/// forth.
class Pace {
  Pace(this.onDetail);

  final void Function(int detail) onDetail;

  /// 2 is everything, 0 the simplest.
  int detail = 2;

  int _frames = 0;
  int _late = 0;
  double _total = 0;
  int _badInARow = 0;
  int _calmInARow = 0;
  bool _mayRise = true;
  Duration _warmUp = Duration.zero;

  void start() {
    skip();
    SchedulerBinding.instance.addTimingsCallback(_watch);
  }

  void stop() => SchedulerBinding.instance.removeTimingsCallback(_watch);

  /// The first moments after opening say nothing about the phone.
  void skip() {
    _warmUp = Duration.zero;
    _frames = _late = 0;
    _total = 0;
    _badInARow = _calmInARow = 0;
  }

  void _watch(List<FrameTiming> timings) {
    for (final t in timings) {
      add(max(t.buildDuration.inMicroseconds, t.rasterDuration.inMicroseconds));
    }
  }

  /// One frame that took [micros] to make.
  void add(int micros) {
    if (_warmUp < const Duration(seconds: 2)) {
      _warmUp += Duration(microseconds: max(micros, 16667));
      return;
    }
    _frames++;
    _total += micros;
    // 60 pictures a second leave 16.7 ms for each.
    if (micros > 15500) _late++;
    if (_frames < 90) return;

    final bad = _late > _frames * 0.3;
    final calm = _total / _frames < 5000;
    _frames = _late = 0;
    _total = 0;
    _badInARow = bad ? _badInARow + 1 : 0;
    _calmInARow = calm ? _calmInARow + 1 : 0;
    if (_badInARow >= 2 && detail > 0) {
      _badInARow = 0;
      // If it slipped back after a second chance, it stays there.
      if (_rose) _mayRise = false;
      _set(detail - 1);
    } else if (_calmInARow >= 30 && detail < 2 && _mayRise) {
      _calmInARow = 0;
      _rose = true;
      _set(detail + 1);
    }
  }

  bool _rose = false;

  void _set(int next) {
    detail = next;
    onDetail(next);
  }
}
