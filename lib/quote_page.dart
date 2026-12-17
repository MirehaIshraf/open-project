import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'laptop.dart';
import 'posters.dart';
import 'thoughts.dart';

/// Opens a whole page of paper for a quote. Returns the words to keep.
Future<String?> openQuotePage(BuildContext context, {String words = ''}) =>
    Navigator.of(context).push(
      MaterialPageRoute<String>(
        fullscreenDialog: true,
        builder: (_) =>
            EscapeLeaves(ownFocus: true, child: QuotePage(words: words)),
      ),
    );

class QuotePage extends StatefulWidget {
  const QuotePage({super.key, this.words = ''});
  final String words;

  @override
  State<QuotePage> createState() => _QuotePageState();
}

class _QuotePageState extends State<QuotePage> {
  late final _words = TextEditingController(text: widget.words);
  late final List<String> _ideas = [for (final (_, words) in thoughts) words]
    ..shuffle(Random());
  int _idea = 0;

  /// The last words that are safe to replace: ours, not the writer's.
  late String _given = widget.words;
  bool _leaving = false;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  void _inspire() {
    HapticFeedback.selectionClick();
    final before = _words.text;
    final words = _ideas[_idea++ % _ideas.length];
    _words.value = TextEditingValue(
      text: words,
      selection: TextSelection.collapsed(offset: words.length),
    );
    final written = before.trim().isNotEmpty && before != _given;
    _given = words;
    if (!written) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: const Text('Your words were replaced.'),
          persist: false,
          action: SnackBarAction(
            label: 'Bring back',
            onPressed: () => _words.text = before,
          ),
        ),
      );
  }

  void _keep() {
    _leaving = true;
    Navigator.pop(context, _words.text.trim());
  }

  Future<void> _leave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave these words?'),
        content: const Text('They will not be kept.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep writing'),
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
      listenable: _words,
      builder: (context, _) {
        final words = _words.text.trim();
        // Few words stand tall; many words make room for each other.
        final size = words.length < 60
            ? 36.0
            : words.length < 140
            ? 29.0
            : 23.0;
        return PopScope<String>(
          canPop: _leaving || words.isEmpty || words == widget.words.trim(),
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _leave();
          },
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Quote'),
              actions: [
                TextButton(
                  onPressed: words.isEmpty ? null : _keep,
                  child: const Text('Keep it'),
                ),
                const SizedBox(width: 8),
              ],
            ),
            body: SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: CustomPaint(
                          painter: _PaperPainter(),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(26, 64, 26, 20),
                            child: TextField(
                              controller: _words,
                              autofocus: true,
                              expands: true,
                              maxLines: null,
                              textAlign: TextAlign.center,
                              textAlignVertical: TextAlignVertical.center,
                              textCapitalization: TextCapitalization.sentences,
                              cursorColor: const Color(0xFFE8674A),
                              style: TextStyle(
                                fontFamily: 'DM Serif Display',
                                fontSize: size,
                                height: 1.25,
                                color: ink,
                              ),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                hintMaxLines: 3,
                                hintText: 'Words you will need later',
                                hintStyle: TextStyle(
                                  fontFamily: 'DM Serif Display',
                                  fontSize: size,
                                  color: ink.withValues(alpha: 0.5),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: TextButton.icon(
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: const Text('Give me words'),
                      onPressed: _inspire,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PaperPainter extends CustomPainter {
  @override
  bool shouldRepaint(_PaperPainter old) => false;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = paper);
    final mark = TextPainter(
      text: const TextSpan(
        text: '“',
        style: TextStyle(
          fontFamily: 'DM Serif Display',
          fontSize: 120,
          height: 1,
          color: Color(0xFFE8674A),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    mark.paint(canvas, const Offset(20, 6));
    mark.dispose();
    Grain.paint(canvas, Offset.zero & size, strength: 0.4);
  }
}
