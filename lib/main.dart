import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'glow.dart';
import 'home.dart';
import 'laptop.dart';
import 'model.dart';
import 'notifier.dart';
import 'posters.dart';
import 'vault.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
  );
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'DM Serif Display',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    if (!kIsWeb) return;
    yield LicenseEntryWithLineBreaks([
      'Noto Sans Bengali',
    ], await rootBundle.loadString('assets/web/NotoSansBengali-OFL.txt'));
    yield LicenseEntryWithLineBreaks([
      'Roboto',
    ], await rootBundle.loadString('assets/web/Roboto-LICENSE.txt'));
  });
  // Without these two the bucket is only a little plainer.
  await Future.wait([_tryTo(Grain.load), _tryTo(Glow.load)]);
  await _open();
}

Future<void> _tryTo(Future<void> Function() step) async {
  try {
    await step();
  } catch (e) {
    debugPrint('Left out: $e');
  }
}

Future<void> _open() async {
  final BucketStore store;
  try {
    store = BucketStore(await openVault());
    await store.load();
  } catch (e) {
    debugPrint('The bucket cannot be opened: $e');
    runApp(const CannotOpen(onRetry: _open));
    return;
  }
  final notifier = Notifier(store);
  runApp(BucketApp(store: store, notifier: notifier));
  await _tryTo(PosterPrints.load);
  await notifier.start();
}

/// Shown when the phone will not hand over the saved plans.
class CannotOpen extends StatelessWidget {
  const CannotOpen({super.key, required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: ink,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'The bucket will not open',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'DM Serif Display',
                      fontSize: 28,
                      color: paper,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Your plans are still on this device, but its storage is '
                    'not answering. Free some space or restart it, then try '
                    'again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, height: 1.4),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: paper,
                      foregroundColor: ink,
                    ),
                    onPressed: onRetry,
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BucketApp extends StatelessWidget {
  const BucketApp({
    super.key,
    required this.store,
    this.notifier,
    this.useSensors = true,
  });
  final BucketStore store;
  final Notifier? notifier;
  final bool useSensors;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bucket',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        // A browser would look for the computer's own font, and not find it.
        fontFamily: kIsWeb ? 'Roboto' : null,
        fontFamilyFallback: fallbackFonts,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFEC7A5C),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: ink,
        appBarTheme: const AppBarTheme(
          backgroundColor: ink,
          titleTextStyle: TextStyle(
            fontFamily: 'DM Serif Display',
            fontSize: 26,
            color: paper,
          ),
        ),
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            fontFamily: 'DM Serif Display',
            color: paper,
          ),
          headlineSmall: TextStyle(
            fontFamily: 'DM Serif Display',
            color: paper,
          ),
        ),
      ),
      home: HomePage(store: store, notifier: notifier, useSensors: useSensors),
    );
  }
}
