import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'laptop.dart';
import 'model.dart';
import 'posters.dart';

const _dayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String describeReminder(BuildContext context, Reminder r) {
  final time = TimeOfDay(hour: r.hour, minute: r.minute).format(context);
  if (r.days.length == 7) return 'Every day, $time';
  if (r.repeats) {
    final days = r.days.toList()..sort();
    return '${days.map((d) => _dayNames[d - 1].substring(0, 3)).join(', ')}, '
        '$time';
  }
  final now = DateTime.now();
  final next = r.nextAfter(now);
  if (next == null) return 'Already rang';
  final today = DateUtils.dateOnly(now);
  if (DateUtils.isSameDay(next, today)) return 'Today, $time';
  if (DateUtils.isSameDay(next, DateUtils.addDaysToDate(today, 1))) {
    return 'Tomorrow, $time';
  }
  final date = MaterialLocalizations.of(context).formatMediumDate(next);
  return '$date, $time';
}

/// Moments people actually think in, one tap each.
List<(String, Reminder)> quickMoments(DateTime now) {
  Reminder at(DateTime t) =>
      Reminder(hour: t.hour, minute: t.minute, date: DateUtils.dateOnly(t));
  DateTime day(int days, int hour) =>
      DateTime(now.year, now.month, now.day + days, hour);
  const all = {1, 2, 3, 4, 5, 6, 7};
  return [
    ('In an hour', at(now.add(const Duration(hours: 1)))),
    if (day(0, 21).difference(now).inMinutes > 60) ('Tonight', at(day(0, 21))),
    ('Tomorrow morning', at(day(1, 8))),
    ('In a week', at(day(7, 9))),
    ('Every morning', const Reminder(hour: 8, minute: 0, days: all)),
    ('Every night', const Reminder(hour: 21, minute: 0, days: all)),
  ];
}

/// Returns null when dismissed; otherwise the alarm, or null inside to remove.
Future<({Reminder? reminder})?> showAlarmSheet(
  BuildContext context,
  Reminder? current,
) {
  return showModalBottomSheet<({Reminder? reminder})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Dragging belongs to the sky.
    enableDrag: false,
    clipBehavior: Clip.antiAlias,
    backgroundColor: ink,
    builder: (_) => _AlarmSheet(current: current),
  );
}

class _AlarmSheet extends StatefulWidget {
  const _AlarmSheet({this.current});
  final Reminder? current;

  @override
  State<_AlarmSheet> createState() => _AlarmSheetState();
}

class _AlarmSheetState extends State<_AlarmSheet> {
  static const _step = 15;

  /// Unrounded while dragging, so slow drags still add up.
  late double _raw = widget.current == null
      ? 8 * 60
      : widget.current!.hour * 60.0 + widget.current!.minute;
  late int _minutes = _raw.round();
  late final Set<int> _days = {...?widget.current?.days};
  late DateTime? _date = widget.current?.nextAfter(DateTime.now()) == null
      ? null
      : widget.current?.date;

  TimeOfDay get _time => TimeOfDay(hour: _minutes ~/ 60, minute: _minutes % 60);

  /// With no date picked, a one-time alarm means the next such time.
  Reminder get _reminder {
    final base = Reminder(
      hour: _time.hour,
      minute: _time.minute,
      days: {..._days},
      date: _days.isEmpty ? _date : null,
    );
    if (base.repeats || _date != null) return base;
    final now = DateTime.now();
    final day = base.on(now).isAfter(now)
        ? now
        : DateTime(now.year, now.month, now.day + 1);
    return Reminder(
      hour: base.hour,
      minute: base.minute,
      date: DateUtils.dateOnly(day),
    );
  }

  void _drag(double dx) {
    // Half the screen is about six hours: quick, but easy to stop.
    _raw = (_raw + dx * 2) % 1440;
    _show((_raw / _step).round() * _step % 1440);
  }

  void _show(int minutes) {
    if (minutes == _minutes) return;
    minutes % 60 == 0
        ? HapticFeedback.lightImpact()
        : HapticFeedback.selectionClick();
    setState(() => _minutes = minutes);
  }

  void _nudge(int by) {
    _raw = ((_minutes ~/ _step + by) * _step % 1440).toDouble();
    _show(_raw.round());
  }

  Future<void> _type() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t == null || !mounted) return;
    _raw = t.hour * 60.0 + t.minute;
    _show(_raw.round());
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _reminder.date,
      firstDate: DateUtils.dateOnly(now),
      lastDate: DateTime(now.year + 10),
    );
    if (d != null && mounted) setState(() => _date = d);
  }

  void _set(Reminder r) {
    HapticFeedback.mediumImpact();
    Navigator.pop(context, (reminder: r));
  }

  void _toggleDay(int d) {
    HapticFeedback.selectionClick();
    setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d));
  }

  String get _mood => switch (_time.hour) {
    < 4 => 'Deep night',
    < 6 => 'Before the world wakes',
    < 9 => 'Soft morning light',
    < 12 => 'Clear and bright',
    < 15 => 'High sun',
    < 18 => 'Golden hour',
    < 21 => 'The day lets go',
    _ => 'Quiet night',
  };

  @override
  Widget build(BuildContext context) {
    final reminder = _reminder;
    final valid = reminder.nextAfter(DateTime.now()) != null;
    return SingleChildScrollView(
      // Clear of the phone's own buttons.
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _sky(),
          SizedBox(
            height: 76,
            child: MouseDrag(
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  for (final (label, r) in quickMoments(DateTime.now()))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Center(
                        child: ActionChip(
                          label: Text(label),
                          labelStyle: const TextStyle(color: ink),
                          backgroundColor: paper,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          onPressed: () => _set(r),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (_, box) => Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var d = 1; d <= 7; d++)
                        _day(d, min(42, box.maxWidth / 7 - 3)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _days.isEmpty ? _pickDate : null,
                  style: TextButton.styleFrom(
                    foregroundColor: paper,
                    disabledForegroundColor: paper,
                  ),
                  icon: Icon(
                    _days.isEmpty ? Icons.event_rounded : Icons.repeat_rounded,
                    size: 20,
                  ),
                  label: Text(
                    valid
                        ? describeReminder(context, reminder)
                        : 'That time has passed. Slide on a little.',
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFEDBB55),
                      foregroundColor: ink,
                    ),
                    onPressed: valid ? () => _set(reminder) : null,
                    child: const Text('Remind me then'),
                  ),
                ),
                TextButton(
                  onPressed: () => widget.current == null
                      ? Navigator.pop(context)
                      : Navigator.pop(context, (reminder: null)),
                  child: Text(
                    widget.current == null ? 'Cancel' : 'Remove alarm',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sky() {
    final text = Theme.of(context).textTheme;
    final time = _time.format(context);
    const shadow = [Shadow(color: Color(0x80181A33), blurRadius: 14)];
    return Semantics(
      label: 'Alarm time',
      value: time,
      increasedValue: 'Later',
      decreasedValue: 'Earlier',
      onIncrease: () => _nudge(1),
      onDecrease: () => _nudge(-1),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (e) => _drag(e.delta.dx),
        child: SizedBox(
          height: 290,
          width: double.infinity,
          child: CustomPaint(
            painter: _SkyPainter(_minutes),
            child: Padding(
              padding: const EdgeInsets.only(top: 112),
              child: Column(
                children: [
                  Expanded(
                    // Very large text settings shrink to what the sky holds.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topCenter,
                      child: Column(
                        children: [
                          Text(
                            _mood,
                            style: text.bodyLarge?.copyWith(
                              color: Colors.white,
                              shadows: shadow,
                            ),
                          ),
                          TextButton(
                            onPressed: _type,
                            child: Text(
                              time,
                              style: text.headlineMedium?.copyWith(
                                fontSize: 50,
                                height: 1.1,
                                color: Colors.white,
                                shadows: shadow,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Text(
                    'Slide the sky',
                    style: TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _day(int d, double side) {
    final on = _days.contains(d);
    return Semantics(
      label: 'Every ${_dayNames[d - 1]}',
      button: true,
      selected: on,
      excludeSemantics: true,
      onTap: () => _toggleDay(d),
      child: InkResponse(
        radius: 26,
        onTap: () => _toggleDay(d),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: side,
          height: side,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? paper : Colors.white.withValues(alpha: 0.07),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _dayNames[d - 1][0],
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: on ? ink : Colors.white70,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The sky at that very minute, with the sun or moon where it would be.
class _SkyPainter extends CustomPainter {
  _SkyPainter(this.minutes);
  final int minutes;

  // Hour, top of the sky, horizon.
  static const _skies = [
    (0.0, Color(0xFF0B0D22), Color(0xFF23245A)),
    (4.5, Color(0xFF14163A), Color(0xFF4A3A78)),
    (6.5, Color(0xFF41508F), Color(0xFFF0A07A)),
    (9.0, Color(0xFF3F79B5), Color(0xFFA9CDE4)),
    (13.0, Color(0xFF2F73B8), Color(0xFF8DC0E2)),
    (16.5, Color(0xFF4E7BB0), Color(0xFFF0C27A)),
    (18.3, Color(0xFF4B3A78), Color(0xFFEC7A5C)),
    (20.5, Color(0xFF181A40), Color(0xFF5A3563)),
    (24.0, Color(0xFF0B0D22), Color(0xFF23245A)),
  ];

  @override
  bool shouldRepaint(_SkyPainter old) => old.minutes != minutes;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final all = Offset.zero & size;
    final hour = minutes / 60;
    var i = 0;
    while (hour >= _skies[i + 1].$1) {
      i++;
    }
    final (from, topA, lowA) = _skies[i];
    final (to, topB, lowB) = _skies[i + 1];
    final t = (hour - from) / (to - from);
    canvas.clipRect(all);
    canvas.drawRect(
      all,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(topA, topB, t)!, Color.lerp(lowA, lowB, t)!],
        ).createShader(all),
    );

    final day = hour >= 6 && hour < 18;
    final dark = hour < 12
        ? (1 - (hour - 4.5) / 2).clamp(0.0, 1.0)
        : ((hour - 18) / 2).clamp(0.0, 1.0);
    for (var s = 0; s < 46; s++) {
      canvas.drawCircle(
        Offset(w * ((s * 0.618034) % 1), h * 0.75 * ((s * 0.7548777) % 1)),
        s % 5 == 0 ? 1.5 : 0.8,
        Paint()..color = Colors.white.withValues(alpha: 0.8 * dark),
      );
    }

    // Rises on the left, sets on the right, once by day and once by night.
    final across = ((hour - 6) % 12) / 12;
    final p = Offset(
      w * (0.06 + 0.88 * across),
      h * 0.78 - sin(across * pi) * h * 0.6,
    );
    final color = day ? const Color(0xFFFFD57A) : paper;
    canvas.drawCircle(
      p,
      54,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: 0.5), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: p, radius: 54)),
    );
    if (day) {
      canvas.drawCircle(p, 22, Paint()..color = color);
    } else {
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: p, radius: 19)),
          Path()..addOval(
            Rect.fromCircle(center: p + const Offset(9, -6), radius: 16),
          ),
        ),
        Paint()..color = color,
      );
    }

    canvas.drawPath(
      Path()
        ..moveTo(0, h * 0.8)
        ..cubicTo(w * 0.3, h * 0.7, w * 0.6, h * 0.88, w, h * 0.76)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = const Color(0xFF7A3346),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h * 0.92)
        ..cubicTo(w * 0.35, h * 0.94, w * 0.65, h * 0.84, w, h * 0.88)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = ink,
    );
    Grain.paint(canvas, all, strength: 0.5);
  }
}
