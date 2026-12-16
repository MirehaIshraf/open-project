import 'dart:math';

import 'package:flutter/material.dart';

import 'attachments.dart';
import 'model.dart';
import 'posters.dart';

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
            aspectRatio: 0.68,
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
    return Material(
      color: paper,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _flipped = !_flipped),
        child: back
            ? Padding(
                padding: const EdgeInsets.fromLTRB(26, 26, 26, 18),
                child: _back(context),
              )
            : _front(context),
      ),
    );
  }

  /// A printed poster: art with a paper margin, and your words beneath.
  Widget _front(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final words = widget.quote ?? widget.orb.title;
    final size = switch (words.length) {
      < 45 => 27.0,
      < 100 => 22.0,
      _ => 18.0,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: Column(
        children: [
          Expanded(
            flex: 62,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: PosterView(posterOf(widget.orb)),
            ),
          ),
          Expanded(
            flex: 38,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Text(
                  words,
                  textAlign: TextAlign.center,
                  style: text.headlineSmall?.copyWith(
                    color: ink,
                    fontSize: size,
                    height: 1.25,
                  ),
                ),
              ),
            ),
          ),
          Text(
            'Tap to turn',
            style: text.labelMedium?.copyWith(
              color: ink.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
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
                    style: text.headlineSmall?.copyWith(color: ink),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    orb.isDone
                        ? 'You started this $when, and you did it.'
                        : 'You dropped this in $when.\nWhat is one tiny step?',
                    textAlign: TextAlign.center,
                    style: text.bodyLarge?.copyWith(color: ink),
                  ),
                  if (voice.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Material(
                      color: ink,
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
            backgroundColor: ink,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(50),
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Open it'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: ink),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not today'),
        ),
      ],
    );
  }
}
