import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'attachments.dart';
import 'laptop.dart';
import 'model.dart';
import 'posters.dart';
import 'thoughts.dart';

/// A card about an orb, or one of the app's own thoughts when [orb] is null.
class CardData {
  const CardData({this.orb, this.words, this.art = PosterArt.dunes});
  final Orb? orb;
  final String? words;
  final PosterArt art;
}

/// Your own cards and the app's thoughts, shuffled together.
List<CardData> buildDeck(BucketStore store, Random random, {CardData? first}) {
  final mine = [
    for (final o in store.inBucket)
      for (final q in o.quotes)
        if (o.id != first?.orb?.id || q != first?.words)
          CardData(orb: o, words: q),
  ]..shuffle(random);
  final given = [
    for (final (art, words) in thoughts) CardData(art: art, words: words),
  ]..shuffle(random);
  final deck = <CardData>[?first];
  // Alternate, so your own words keep turning up.
  for (var i = 0; i < max(mine.length, given.length); i++) {
    if (i < mine.length) deck.add(mine[i]);
    if (i < given.length) deck.add(given[i]);
  }
  return deck;
}

/// Lifts a deck out of the bucket. Returns the card whose button was pressed.
Future<CardData?> showDeck(
  BuildContext context,
  BucketStore store,
  List<CardData> deck,
) {
  return showGeneralDialog<CardData>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close cards',
    barrierColor: const Color(0xB305060F),
    transitionDuration: const Duration(milliseconds: 650),
    pageBuilder: (_, _, _) => _Deck(store: store, deck: deck),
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
}

class _Deck extends StatefulWidget {
  const _Deck({required this.store, required this.deck});
  final BucketStore store;
  final List<CardData> deck;

  @override
  State<_Deck> createState() => _DeckState();
}

class _DeckState extends State<_Deck> {
  final _pages = PageController(viewportFraction: 0.84);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  static void _turn(
    Future<void> Function({required Duration duration, required Curve curve})
    move,
  ) => unawaited(
    move(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final height = min(size.height * 0.72, size.width * 0.84 / 0.66);
    // A wide window still shows upright cards, with their neighbours beside.
    final width = min(size.width, max(420.0, height * 0.66 / 0.84));
    Widget beside(VoidCallback turn) => Expanded(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: turn,
        ),
      ),
    );
    return Center(
      child: SizedBox(
        height: height,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                beside(() => _turn(_pages.previousPage)),
                SizedBox(width: width),
                beside(() => _turn(_pages.nextPage)),
              ],
            ),
            SizedBox(
              width: width,
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                      _turn(_pages.nextPage),
                  const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                      _turn(_pages.previousPage),
                },
                child: Focus(
                  autofocus: true,
                  child: MouseDrag(
                    child: PageView.builder(
                      controller: _pages,
                      clipBehavior: Clip.none,
                      itemCount: widget.deck.length,
                      onPageChanged: (_) => HapticFeedback.selectionClick(),
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        child: FlashCard(
                          store: widget.store,
                          data: widget.deck[i],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Front: a poster and some words. Back: what to do with them.
class FlashCard extends StatefulWidget {
  const FlashCard({super.key, required this.store, required this.data});

  final BucketStore store;
  final CardData data;

  @override
  State<FlashCard> createState() => _FlashCardState();
}

class _FlashCardState extends State<FlashCard> {
  bool _flipped = false;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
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
          child: Material(
            color: paper,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(() => _flipped = !_flipped),
              child: back ? _back(context) : _front(context),
            ),
          ),
        );
      },
    );
  }

  /// The largest size up to [size] at which every word is in view.
  static double _fitting(
    String words,
    TextStyle style,
    double size,
    Size box,
    TextScaler scaler,
  ) {
    final painter = TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    var fits = size;
    for (; fits > 9; fits -= 1.5) {
      painter
        ..text = TextSpan(
          text: words,
          style: style.copyWith(fontSize: fits),
        )
        ..layout(maxWidth: max(0, box.width));
      if (painter.height <= box.height) break;
    }
    painter.dispose();
    return fits;
  }

  Widget _front(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final orb = widget.data.orb;
    final words = widget.data.words ?? orb!.title;
    final size = switch (words.length) {
      < 45 => 27.0,
      < 100 => 22.0,
      _ => 18.0,
    };
    final style = text.headlineSmall!.copyWith(color: ink, height: 1.25);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: Column(
        children: [
          Expanded(
            flex: 62,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox.expand(
                child: orb == null
                    ? PosterView(widget.data.art)
                    : OrbArt(store: widget.store, orb: orb),
              ),
            ),
          ),
          Expanded(
            flex: 38,
            child: LayoutBuilder(
              builder: (context, box) => Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Text(
                    words,
                    textAlign: TextAlign.center,
                    style: style.copyWith(
                      fontSize: _fitting(
                        words,
                        style,
                        size,
                        Size(box.maxWidth - 20, box.maxHeight - 16),
                        MediaQuery.textScalerOf(context),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              onLaptop
                  ? 'Click to turn  ·  Arrow keys for more'
                  : 'Tap to turn  ·  Swipe for more',
              style: text.labelMedium?.copyWith(
                color: ink.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _back(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final orb = widget.data.orb;
    final String title, line;
    if (orb == null) {
      title = 'Does this one stay with you?';
      line = 'Drop it in the bucket and it can find you again.';
    } else {
      final days = DateTime.now().difference(orb.createdAt).inDays;
      final when = switch (days) {
        0 => 'today',
        1 => 'yesterday',
        _ => '$days days ago',
      };
      title = orb.title;
      line = orb.isDone
          ? 'You started this $when, and you did it.'
          : 'You dropped this in $when.\nWhat is one tiny step?';
    }
    final voice = [
      for (final a in orb?.attachments ?? const <Attachment>[])
        if (a.kind == AttachmentKind.audio) a,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: text.headlineSmall?.copyWith(color: ink),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      line,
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
                          store: widget.store,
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
            onPressed: () => Navigator.pop(context, widget.data),
            child: Text(orb == null ? 'Drop it in' : 'Open it'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: ink),
            onPressed: () => Navigator.pop(context),
            child: const Text('Not today'),
          ),
        ],
      ),
    );
  }
}
