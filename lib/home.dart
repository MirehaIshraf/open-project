import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'bucket_view.dart';
import 'list_page.dart';
import 'model.dart';
import 'orb_sheet.dart';
import 'world.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.store, this.useSensors = true});
  final BucketStore store;
  final bool useSensors;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final _world = BucketWorld();
  final _random = Random();
  StreamSubscription<AccelerometerEvent>? _tilt;
  DateTime _lastJolt = DateTime(0);
  int _jolts = 0;
  bool _choosing = false;

  BucketStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store.addListener(_warnIfNotSaved);
    _listen();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.removeListener(_warnIfNotSaved);
    _tilt?.cancel();
    _world.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _listen();
    } else if (state == AppLifecycleState.paused) {
      _tilt?.cancel();
      _tilt = null;
    }
  }

  void _warnIfNotSaved() {
    if (_store.saveError == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not save. Check the free space on your phone.'),
      ),
    );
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

  void _onMotion(AccelerometerEvent e) {
    final target = Offset(
      (-e.x / 9.8).clamp(-1.0, 1.0),
      // Never fully weightless, so orbs stay in when the phone lies flat.
      (e.y / 9.8).clamp(0.45, 1.0),
    );
    _world.gravity = Offset.lerp(_world.gravity, target, 0.2)!;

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
    final open = await showDialog<bool>(
      context: context,
      builder: (_) => _ChosenCard(orb: pick),
    );
    _world.chosenId = null;
    _choosing = false;
    if (open == true && mounted) await _open(pick);
  }

  Future<void> _open(Orb orb) {
    // Opening an orb is attention, and attention brings its light back.
    final fresh = orb.copyWith(touchedAt: DateTime.now());
    if (!orb.isDone) _store.put(fresh);
    return showOrbSheet(context, _store, fresh);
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
    return Scaffold(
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
                      IgnorePointer(
                        child: Text('Bucket', style: text.headlineMedium),
                      ),
                      IgnorePointer(
                        child: Text(
                          '$waiting inside  ·  '
                          '$stars ${stars == 1 ? 'star' : 'stars'}',
                          style: text.bodyMedium?.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                      ),
                      const Spacer(),
                      IgnorePointer(
                        child: Center(
                          child: Text(
                            waiting == 0
                                ? 'Drop in your first thought'
                                : 'Tap to open  ·  Hold to finish',
                            style: text.bodySmall?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton.filledTonal(
                            tooltip: 'Pick one for me',
                            iconSize: 26,
                            padding: const EdgeInsets.all(14),
                            icon: const Icon(Icons.casino_rounded),
                            onPressed: waiting == 0 ? null : _choose,
                          ),
                          SizedBox.square(
                            dimension: 72,
                            child: FloatingActionButton(
                              tooltip: 'Add to bucket',
                              shape: const CircleBorder(),
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF2A1F5C),
                              onPressed: () => showOrbSheet(context, _store),
                              child: const Icon(Icons.add_rounded, size: 36),
                            ),
                          ),
                          IconButton.filledTonal(
                            tooltip: 'See everything as a list',
                            iconSize: 26,
                            padding: const EdgeInsets.all(14),
                            icon: const Icon(
                              Icons.format_list_bulleted_rounded,
                            ),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ListPage(store: _store, onOpen: _open),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChosenCard extends StatelessWidget {
  const _ChosenCard({required this.orb});
  final Orb orb;

  @override
  Widget build(BuildContext context) {
    final days = DateTime.now().difference(orb.createdAt).inDays;
    return AlertDialog(
      icon: Icon(orb.kind.icon, size: 40, color: orb.kind.color),
      title: Text(orb.title, textAlign: TextAlign.center),
      content: Text(
        days < 1
            ? 'The bucket chose this one.\nWhat is one tiny step?'
            : 'The bucket chose this one. You dropped it in '
                  '$days ${days == 1 ? 'day' : 'days'} ago.\n'
                  'What is one tiny step?',
        textAlign: TextAlign.center,
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not today'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Open it'),
        ),
      ],
    );
  }
}
