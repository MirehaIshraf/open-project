import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'home.dart';
import 'model.dart';
import 'notifier.dart';
import 'posters.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'DM Serif Display',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await Grain.load();
  final docs = await getApplicationDocumentsDirectory();
  final store = BucketStore(Directory('${docs.path}/bucket'));
  await store.load();
  final notifier = Notifier(store);
  runApp(BucketApp(store: store, notifier: notifier));
  await PosterPrints.load();
  await notifier.start();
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
