import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'laptop.dart';
import 'posters.dart';

/// Opens the sketchpad. Returns the drawing as PNG bytes.
Future<Uint8List?> openSketchpad(BuildContext context) =>
    Navigator.of(context).push(
      MaterialPageRoute<Uint8List>(
        fullscreenDialog: true,
        builder: (_) => const EscapeLeaves(ownFocus: true, child: SketchPage()),
      ),
    );

class _Stroke {
  _Stroke(this.color, this.width, Offset start) : points = [start];
  final Color color;
  final double width;
  final List<Offset> points;
}

class _Drawing extends ChangeNotifier {
  final List<_Stroke> strokes = [];

  void change(void Function() edit) {
    edit();
    notifyListeners();
  }

  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = paper);
    for (final s in strokes) {
      final p = s.points;
      if (p.length == 1) {
        canvas.drawCircle(p.first, s.width / 2, Paint()..color = s.color);
        continue;
      }
      // Curves through the midpoints, so quick lines stay smooth.
      final path = Path()..moveTo(p.first.dx, p.first.dy);
      for (var i = 1; i < p.length - 1; i++) {
        final mid = (p[i] + p[i + 1]) / 2;
        path.quadraticBezierTo(p[i].dx, p[i].dy, mid.dx, mid.dy);
      }
      path.lineTo(p.last.dx, p.last.dy);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = s.width
          ..color = s.color,
      );
    }
    Grain.paint(canvas, Offset.zero & size, strength: 0.4);
  }
}

class _DrawingPainter extends CustomPainter {
  _DrawingPainter(this.drawing) : super(repaint: drawing);
  final _Drawing drawing;

  @override
  bool shouldRepaint(_DrawingPainter old) => old.drawing != drawing;

  @override
  void paint(Canvas canvas, Size size) => drawing.paint(canvas, size);
}

class SketchPage extends StatefulWidget {
  const SketchPage({super.key});

  @override
  State<SketchPage> createState() => _SketchPageState();
}

class _SketchPageState extends State<SketchPage> {
  static const _colors = [
    (ink, 'Ink'),
    (Color(0xFFE8674A), 'Coral'),
    (Color(0xFFE9B44C), 'Mustard'),
    (Color(0xFF2F6F73), 'Teal'),
    (Color(0xFF5F87C4), 'Blue'),
    (Color(0xFFEF8E9C), 'Pink'),
  ];

  final _drawing = _Drawing();
  final _canvasKey = GlobalKey();
  Color _color = ink;
  bool _thick = false;
  bool _saving = false;

  @override
  void dispose() {
    _drawing.dispose();
    super.dispose();
  }

  void _undo() {
    if (_drawing.strokes.isEmpty) return;
    _drawing.change(_drawing.strokes.removeLast);
  }

  Future<void> _done() async {
    setState(() => _saving = true);
    final size = _canvasKey.currentContext!.size!;
    final recorder = ui.PictureRecorder();
    _drawing.paint(Canvas(recorder)..scale(2), size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (size.width * 2).round(),
      (size.height * 2).round(),
    );
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (mounted) Navigator.pop(context, data?.buffer.asUint8List());
  }

  Future<void> _leave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave this sketch?'),
        content: const Text('It will not be kept.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep drawing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _drawing,
      builder: (context, canvas) {
        final empty = _drawing.strokes.isEmpty;
        return PopScope<Uint8List>(
          canPop: empty || _saving,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _leave();
          },
          child: CallbackShortcuts(
            bindings: {
              for (final mac in const [true, false])
                SingleActivator(
                  LogicalKeyboardKey.keyZ,
                  meta: mac,
                  control: !mac,
                ): _undo,
            },
            child: Focus(
              autofocus: true,
              skipTraversal: true,
              child: Scaffold(
                appBar: AppBar(
                  title: const Text('Sketch'),
                  actions: [
                    IconButton(
                      tooltip: 'Undo',
                      icon: const Icon(Icons.undo_rounded),
                      onPressed: empty ? null : _undo,
                    ),
                    TextButton(
                      onPressed: empty || _saving ? null : _done,
                      child: const Text('Keep it'),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
                body: SafeArea(
                  child: Column(
                    children: [
                      Expanded(child: canvas!),
                      Container(
                        constraints: const BoxConstraints(maxWidth: 560),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Row(
                          children: [
                            for (final (color, name) in _colors)
                              _Tool(
                                tooltip: name,
                                onPressed: () => setState(() => _color = color),
                                icon: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  width: _color == color ? 34 : 24,
                                  height: _color == color ? 34 : 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: color,
                                    border: Border.all(
                                      color: paper,
                                      width: _color == color ? 3 : 1,
                                    ),
                                  ),
                                ),
                              ),
                            _Tool(
                              tooltip: _thick ? 'Thin brush' : 'Thick brush',
                              icon: Icon(
                                _thick
                                    ? Icons.brush_rounded
                                    : Icons.edit_rounded,
                              ),
                              onPressed: () => setState(() => _thick = !_thick),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: Builder(
        builder: (_) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: GestureDetector(
              onPanDown: (e) => _drawing.change(
                () => _drawing.strokes.add(
                  _Stroke(_color, _thick ? 16 : 5, e.localPosition),
                ),
              ),
              onPanUpdate: (e) => _drawing.change(
                () => _drawing.strokes.last.points.add(e.localPosition),
              ),
              child: CustomPaint(
                key: _canvasKey,
                painter: _DrawingPainter(_drawing),
                size: Size.infinite,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An equal share of the row, however narrow the phone.
class _Tool extends StatelessWidget {
  const _Tool({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final Widget icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Center(
        child: IconButton(
          tooltip: tooltip,
          padding: EdgeInsets.zero,
          icon: icon,
          onPressed: onPressed,
        ),
      ),
    );
  }
}
