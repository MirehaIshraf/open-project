import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'ambience.dart';
import 'bucket_view.dart';
import 'flash_card.dart';
import 'laptop.dart';
import 'list_page.dart';
import 'model.dart';
import 'notifier.dart';
import 'orb_sheet.dart';
import 'posters.dart';
import 'sketch_page.dart';
import 'world.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.store,
    this.notifier,
    this.useSensors = true,
  });
  final BucketStore store;
  final Notifier? notifier;
  final bool useSensors;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final _world = BucketWorld();
  final _random = Random();
  StreamSubscription<AccelerometerEvent>? _tilt;
  Offset _steady = const Offset(0, 1);
  DateTime _lastJolt = DateTime(0);
  int _jolts = 0;
  bool _choosing = false;
  bool _warned = false;

  /// Now and then the hint is a small provocation.
  late final _dares = _random.nextBool();
  static const _dare = 'Throw one out, if you dare';
  final _keys = FocusNode(debugLabel: 'Bucket');

  BucketStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store.addListener(_warnIfNotSaved);
    widget.notifier?.tapped.addListener(_onNotification);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tellIfRecovered();
      _onNotification();
    });
    // Until a motion sensor speaks, the mouse and the keys may tilt.
    _world.pull = const Offset(0, 1);
    _listen();
  }

  @override
  void dispose() {
    _keys.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _store.removeListener(_warnIfNotSaved);
    widget.notifier?.tapped.removeListener(_onNotification);
    _tilt?.cancel();
    _world.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _listen();
      _world.ambience.refresh();
      _store.saveAgain();
      // New days, another time zone or a new permission.
      unawaited(widget.notifier?.sync());
    } else if (state == AppLifecycleState.paused) {
      _tilt?.cancel();
      _tilt = null;
    }
    if (state != AppLifecycleState.resumed) _straighten();
  }

  void _tellIfRecovered() {
    if (!_store.recovered || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        duration: Duration(seconds: 8),
        content: Text(
          'Some saved plans were damaged. Everything readable is back, '
          'and the damaged file was kept.',
        ),
      ),
    );
  }

  void _warnIfNotSaved() {
    if (_store.saveError == null) {
      _warned = false;
      return;
    }
    // Once is enough, not on every letter.
    if (_warned || !mounted) return;
    _warned = true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not save. Check the free space on this device.'),
      ),
    );
  }

  /// A tapped notification becomes a card rising out of the bucket.
  void _onNotification() {
    final request = widget.notifier?.tapped.value;
    if (request == null || !mounted) return;
    widget.notifier!.tapped.value = null;
    final orb = _store.byId(request.orbId);
    if (orb != null) unawaited(_showCards(orb, request.quote));
  }

  Future<void> _showCards(Orb orb, String? quote) async {
    final first = CardData(orb: orb, words: quote);
    final card = await showDeck(
      context,
      _store,
      buildDeck(_store, _random, first: first),
    );
    if (card == null || !mounted) return;
    if (card.orb case final chosen?) {
      final current = _store.byId(chosen.id);
      if (current != null) await _open(current);
      return;
    }
    final now = DateTime.now();
    final kept = Orb(
      id: BucketStore.newId(),
      title: card.words!,
      kind: OrbKind.random,
      quotes: [card.words!],
      poster: card.art,
      createdAt: now,
      touchedAt: now,
    );
    _store.put(kept);
    await _askFor(kept);
  }

  Future<void> _askFor(Orb orb) async {
    final warning = await widget.notifier?.askFor(orb);
    if (warning == null || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(warning)));
  }

  Future<void> _add() async {
    final dropped = await showOrbSheet(context, _store);
    if (dropped != null) await _askFor(dropped);
  }

  /// Draw first, think later: a sketch becomes its own ball.
  Future<void> _sketch() async {
    final bytes = await openSketchpad(context);
    if (bytes == null) return;
    try {
      final picture = await _store.addSketch(bytes);
      final now = DateTime.now();
      _store.put(
        Orb(
          id: BucketStore.newId(),
          title: 'Sketch',
          kind: OrbKind.random,
          attachments: [picture],
          createdAt: now,
          touchedAt: now,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The sketch could not be kept.')),
      );
    }
  }

  void _listen() {
    if (!widget.useSensors || _tilt != null) return;
    _tilt =
        accelerometerEventStream(
          samplingPeriod: SensorInterval.gameInterval,
        ).listen(
          _onMotion,
          // No accelerometer: gravity just stays straight down.
          onError: (_) {},
          cancelOnError: true,
        );
  }

  /// A key let go in another window is never heard here.
  void _straighten() {
    if (_world.pull != null) _world.pull = const Offset(0, 1);
  }

  static final _arrows = {
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
  };

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    final keyboard = HardwareKeyboard.instance;
    // Shortcuts of the browser or the system stay theirs.
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final key = e.logicalKey;
    if (_arrows.contains(key) && _world.pull != null) {
      final held = keyboard.logicalKeysPressed;
      final side =
          (held.contains(LogicalKeyboardKey.arrowRight) ? 1.0 : 0.0) -
          (held.contains(LogicalKeyboardKey.arrowLeft) ? 1.0 : 0.0);
      _world.pull = held.contains(LogicalKeyboardKey.arrowUp)
          ? Offset(side * 0.5, -1)
          : Offset(side * 0.8, side == 0 ? 1 : 0.6);
      return KeyEventResult.handled;
    }
    final VoidCallback? action = switch (key) {
      LogicalKeyboardKey.keyN => _add,
      LogicalKeyboardKey.keyS => _sketch,
      LogicalKeyboardKey.keyL => _showList,
      // With a button in focus, the space bar presses that button.
      LogicalKeyboardKey.space when _keys.hasPrimaryFocus => _choose,
      _ => null,
    };
    if (action == null) return KeyEventResult.ignored;
    if (e is KeyDownEvent) action();
    return KeyEventResult.handled;
  }

  void _showList() => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EscapeLeaves(
          child: ListPage(store: _store, onOpen: _open),
        ),
      ),
    ),
  );

  void _onMotion(AccelerometerEvent e) {
    _world.pull = null;
    final target = Offset(
      (-e.x / 9.8).clamp(-1.0, 1.0),
      // Upside down is real. Lying flat still pulls gently into the bucket.
      e.y.abs() < 3 && e.z.abs() > 8 ? 0.35 : (e.y / 9.8).clamp(-1.0, 1.0),
    );
    _world.gravity = Offset.lerp(_world.gravity, target, 0.2)!;

    // What is left after slow tilting is a shove: it moves the bucket.
    final felt = Offset(-e.x, e.y) / 9.8;
    _steady = Offset.lerp(_steady, felt, 0.12)!;
    final shove = felt - _steady;
    if (shove.distance > 0.22) _world.jolt(shove * 95);

    final force = sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
    if (force < 22) return;
    final now = DateTime.now();
    final gap = now.difference(_lastJolt).inMilliseconds;
    if (gap < 120) return;
    _jolts = gap < 700 ? _jolts + 1 : 1;
    _lastJolt = now;
    if (_jolts >= 3) {
      _jolts = 0;
      unawaited(_choose());
    }
  }

  /// The bucket picks one orb; neglected ones are more likely to come up.
  Future<void> _choose() async {
    final orbs = _store.inBucket;
    if (_choosing ||
        orbs.isEmpty ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _choosing = true;
    final now = DateTime.now();
    final weights = [for (final o in orbs) 1.4 - o.glow(now)];
    var roll = _random.nextDouble() * weights.reduce((a, b) => a + b);
    var pick = orbs.last;
    for (var i = 0; i < orbs.length; i++) {
      roll -= weights[i];
      if (roll <= 0) {
        pick = orbs[i];
        break;
      }
    }
    unawaited(HapticFeedback.heavyImpact());
    _world.toss(pick.id);
    await Future<void>.delayed(const Duration(milliseconds: 750));
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent != true) {
      _world.chosenId = null;
      _choosing = false;
      return;
    }
    final quotes = pick.quotes;
    final quote = quotes.isEmpty
        ? null
        : quotes[_random.nextInt(quotes.length)];
    await _showCards(pick, quote);
    _world.chosenId = null;
    _choosing = false;
  }

  Future<void> _open(Orb orb) async {
    // Opening an orb is attention, and attention brings its light back.
    final fresh = orb.copyWith(touchedAt: DateTime.now());
    if (!orb.isDone) _store.put(fresh);
    await showOrbSheet(
      context,
      _store,
      orb: fresh,
      askFor: widget.notifier?.askFor,
    );
  }

  void _launch(Orb orb) {
    _store.finish(orb);
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Done. It is a star now.'),
        persist: false,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(label: 'Undo', onPressed: () => _store.put(orb)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Focus(
      focusNode: _keys,
      autofocus: true,
      onKeyEvent: _onKey,
      onFocusChange: (focused) {
        if (!focused) _straighten();
      },
      child: Scaffold(
        // A keyboard covers the bucket; it must not squeeze it.
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Positioned.fill(
              child: BucketView(
                store: _store,
                world: _world,
                onOpen: _open,
                onLaunch: _launch,
              ),
            ),
            SafeArea(
              maintainBottomViewPadding: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                child: ListenableBuilder(
                  listenable: _store,
                  builder: (context, _) {
                    final waiting = _store.inBucket.length;
                    final stars = _store.inSky.length;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: IgnorePointer(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'Bucket',
                                    style: text.headlineMedium,
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'See everything as a list',
                              color: paper,
                              icon: const Icon(
                                Icons.format_list_bulleted_rounded,
                              ),
                              onPressed: _showList,
                            ),
                          ],
                        ),
                        Expanded(
                          child: IgnorePointer(
                            // Only so that long words are cut, never an error.
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$waiting inside  ·  '
                                    '$stars ${stars == 1 ? 'star' : 'stars'}',
                                    style: text.bodyMedium?.copyWith(
                                      color: Colors.white70,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  _SkyWords(_world.ambience),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // On a very short screen the bucket needs this place.
                        if (MediaQuery.sizeOf(context).height -
                                MediaQuery.viewPaddingOf(context).bottom >
                            620)
                          IgnorePointer(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  waiting == 0
                                      ? 'Drop in your first thought'
                                      : onLaptop
                                      ? 'Click to open  ·  Hold to finish  ·  '
                                            '${_dares ? _dare : 'Arrow keys tilt the bucket'}'
                                      : 'Tap to open  ·  Hold to finish  ·  '
                                            '$_dare',
                                  style: text.bodySmall?.copyWith(
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        // On a wide window the buttons stay under the bucket.
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _GlassButton(
                                  tooltip: 'Pick one for me',
                                  icon: Icons.casino_rounded,
                                  onPressed: waiting == 0 ? null : _choose,
                                ),
                                SizedBox.square(
                                  dimension: 72,
                                  child: FloatingActionButton(
                                    tooltip: 'Add to bucket',
                                    shape: const CircleBorder(),
                                    backgroundColor: paper,
                                    foregroundColor: ink,
                                    onPressed: _add,
                                    child: const Icon(
                                      Icons.add_rounded,
                                      size: 36,
                                    ),
                                  ),
                                ),
                                _GlassButton(
                                  tooltip: 'Sketch something',
                                  icon: Icons.draw_rounded,
                                  onPressed: _sketch,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Names the sky, or tells the line of a wonder that was touched.
class _SkyWords extends StatelessWidget {
  const _SkyWords(this.sky);
  final Ambience sky;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([sky.note, sky.caption]),
      builder: (context, _) {
        final wonder = sky.caption.value;
        final small = Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: Colors.white70);
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topLeft,
            children: [...previous, ?current],
          ),
          child: wonder == null
              ? Text(sky.note.value, key: const ValueKey('sky'), style: small)
              : Column(
                  key: ValueKey(wonder),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text(
                      wonder.caption,
                      style: const TextStyle(
                        fontFamily: 'DM Serif Display',
                        fontSize: 20,
                        height: 1.2,
                        color: paper,
                      ),
                    ),
                    if (wonder.story case final story?) ...[
                      const SizedBox(height: 4),
                      Text('After “$story”, wretchedshadow', style: small),
                    ],
                  ],
                ),
        );
      },
    );
  }
}

/// A quiet round glass button.
class _GlassButton extends StatelessWidget {
  const _GlassButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      iconSize: 24,
      padding: const EdgeInsets.all(15),
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        disabledForegroundColor: Colors.white30,
        backgroundColor: Colors.white.withValues(alpha: 0.08),
        disabledBackgroundColor: Colors.white.withValues(alpha: 0.04),
      ),
      icon: Icon(icon),
      onPressed: onPressed,
    );
  }
}
