import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'model.dart';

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

/// Returns null when dismissed; otherwise the alarm, or null inside to remove.
Future<({Reminder? reminder})?> showAlarmSheet(
  BuildContext context,
  Reminder? current,
) {
  return showModalBottomSheet<({Reminder? reminder})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Dragging belongs to the sun.
    enableDrag: false,
    backgroundColor: const Color(0xFF12162F),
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
  late int _minutes = widget.current == null
      ? 8 * 60
      : widget.current!.hour * 60 + widget.current!.minute;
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

  void _drag(Offset p, double size) {
    final d = p - Offset(size / 2, size / 2);
    final turn = (atan2(-d.dx, d.dy) / (2 * pi)) % 1;
    final minutes = (turn * 288).round() % 288 * 5;
    if (minutes == _minutes) return;
    HapticFeedback.selectionClick();
    setState(() => _minutes = minutes);
  }

  Future<void> _type() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null && mounted) {
      setState(() => _minutes = t.hour * 60 + t.minute);
    }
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

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final reminder = _reminder;
    final valid = reminder.nextAfter(DateTime.now()) != null;
    final size = min(MediaQuery.sizeOf(context).width - 96, 280.0);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onPanStart: (e) => _drag(e.localPosition, size),
            onPanUpdate: (e) => _drag(e.localPosition, size),
            child: CustomPaint(
              size: Size.square(size),
              painter: _DialPainter(_minutes),
              child: SizedBox.square(
                dimension: size,
                child: Center(
                  child: TextButton(
                    onPressed: _type,
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    child: SizedBox(
                      width: size * 0.56,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _time.format(context),
                          style: text.displayMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var d = 1; d <= 7; d++)
                Semantics(
                  label: 'Every ${_dayNames[d - 1]}',
                  button: true,
                  selected: _days.contains(d),
                  excludeSemantics: true,
                  child: InkResponse(
                    radius: 26,
                    onTap: () => setState(
                      () => _days.contains(d) ? _days.remove(d) : _days.add(d),
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _days.contains(d)
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.07),
                      ),
                      child: Text(
                        _dayNames[d - 1][0],
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _days.contains(d)
                              ? const Color(0xFF12162F)
                              : Colors.white70,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextButton.icon(
            onPressed: _days.isEmpty ? _pickDate : null,
            style: TextButton.styleFrom(
              disabledForegroundColor: Colors.white70,
            ),
            icon: Icon(
              _days.isEmpty ? Icons.event_rounded : Icons.repeat_rounded,
              size: 20,
            ),
            label: Text(
              valid
                  ? describeReminder(context, reminder)
                  : 'That time has passed. Pick another.',
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF12162F),
              ),
              onPressed: valid
                  ? () => Navigator.pop(context, (reminder: reminder))
                  : null,
              child: const Text('Set alarm'),
            ),
          ),
          TextButton(
            onPressed: () => widget.current == null
                ? Navigator.pop(context)
                : Navigator.pop(context, (reminder: null)),
            child: Text(widget.current == null ? 'Cancel' : 'Remove alarm'),
          ),
        ],
      ),
    );
  }
}

/// A whole day as a ring: midnight at the bottom, noon at the top.
class _DialPainter extends CustomPainter {
  _DialPainter(this.minutes);
  final int minutes;

  @override
  bool shouldRepaint(_DialPainter old) => old.minutes != minutes;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 20;
    final ring = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..shader = const SweepGradient(
          colors: [
            Color(0xFFFF8B94),
            Color(0xFF39408A),
            Color(0xFFFF8B94),
            Color(0xFFFFD98A),
            Color(0xFFFF8B94),
          ],
        ).createShader(ring),
    );
    for (var h = 0; h < 24; h++) {
      final a = h / 24 * 2 * pi;
      canvas.drawCircle(
        c + Offset(-sin(a), cos(a)) * (r - 16),
        h % 6 == 0 ? 2 : 1,
        Paint()..color = const Color(0x66FFFFFF),
      );
    }
    final a = minutes / 1440 * 2 * pi;
    final p = c + Offset(-sin(a), cos(a)) * r;
    final day = minutes >= 360 && minutes < 1080;
    final color = day ? const Color(0xFFFFD98A) : const Color(0xFFDDE2FF);
    canvas.drawCircle(
      p,
      19,
      Paint()
        ..color = color.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawCircle(p, 18, Paint()..color = const Color(0xFF12162F));
    if (day) {
      canvas.drawCircle(p, 9, Paint()..color = color);
      for (var i = 0; i < 8; i++) {
        final d = Offset(cos(i * pi / 4), sin(i * pi / 4));
        canvas.drawLine(
          p + d * 12,
          p + d * 15,
          Paint()
            ..color = color
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round,
        );
      }
    } else {
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: p, radius: 12)),
          Path()..addOval(
            Rect.fromCircle(center: p + const Offset(6, -4), radius: 10.5),
          ),
        ),
        Paint()..color = color,
      );
    }
  }
}
