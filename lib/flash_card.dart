import 'dart:math';

import 'package:flutter/material.dart';

import 'attachments.dart';
import 'model.dart';

/// Lifts a card out of the bucket. Returns true when the orb should open.
Future<bool> showFlashCard(
  BuildContext context,
  BucketStore store,
  Orb orb,
  String? quote,
) async {
  final open = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close card',
    barrierColor: const Color(0xB305060F),
    transitionDuration: const Duration(milliseconds: 650),
    pageBuilder: (_, _, _) => FlashCard(store: store, orb: orb, quote: quote),
    transitionBuilder: (_, animation, _, child) {
      final t = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      ).value;
      return Transform.translate(
        offset: Offset(0, 260 * (1 - t)),
        child: Transform.rotate(
          angle: -0.25 * (1 - t),
          child: Transform.scale(
            scale: 0.15 + 0.85 * t,
            child: Opacity(opacity: t.clamp(0, 1), child: child),
          ),
        ),
      );
    },
  );
  return open ?? false;
}

/// Front: your own words. Back: the plan they belong to.
class FlashCard extends StatefulWidget {
  const FlashCard({
    super.key,
    required this.store,
    required this.orb,
    this.quote,
  });

  final BucketStore store;
  final Orb orb;
  final String? quote;

  @override
  State<FlashCard> createState() => _FlashCardState();
}

class _FlashCardState extends State<FlashCard> {
  bool _flipped = false;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: AspectRatio(
            aspectRatio: 0.74,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: _flipped ? 1 : 0),
              duration: const Duration(milliseconds: 550),
              curve: Curves.easeInOutCubic,
              builder: (context, t, _) {
                final back = t > 0.5;
                return Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..rotateY(pi * (back ? t - 1 : t)),
                  child: _side(context, back),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _side(BuildContext context, bool back) {
    final color = widget.orb.kind.color;
    return Material(
      color: Color.lerp(Colors.white, color, back ? 0.1 : 0.28),
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _flipped = !_flipped),
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: back ? _back(context) : _front(context),
        ),
      ),
    );
  }

  static const _ink = Color(0xFF1A1B3D);

  Widget _front(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final quote = widget.quote;
    return Column(
      children: [
        Icon(
          quote == null ? widget.orb.kind.icon : Icons.format_quote_rounded,
          size: 40,
          color: _ink,
        ),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Text(
                quote ?? widget.orb.title,
                textAlign: TextAlign.center,
                style: text.headlineSmall?.copyWith(color: _ink, height: 1.35),
              ),
            ),
          ),
        ),
        Text(
          'Tap to turn',
          style: text.labelMedium?.copyWith(
            color: _ink.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }

  Widget _back(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final orb = widget.orb;
    final days = DateTime.now().difference(orb.createdAt).inDays;
    final when = switch (days) {
      0 => 'today',
      1 => 'yesterday',
      _ => '$days days ago',
    };
    final voice = [
      for (final a in orb.attachments)
        if (a.kind == AttachmentKind.audio) a,
    ];
    return Column(
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  Text(
                    orb.title,
                    textAlign: TextAlign.center,
                    style: text.headlineSmall?.copyWith(
                      color: _ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    orb.isDone
                        ? 'You started this $when, and you did it.'
                        : 'You dropped this in $when.\nWhat is one tiny step?',
                    textAlign: TextAlign.center,
                    style: text.bodyLarge?.copyWith(color: _ink),
                  ),
                  if (voice.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Material(
                      color: _ink,
                      borderRadius: BorderRadius.circular(16),
                      child: AttachmentTile(
                        attachment: voice.last,
                        path: widget.store.pathOf(voice.last),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _ink,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(50),
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Open it'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: _ink),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not today'),
        ),
      ],
    );
  }
}
