import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'home.dart';
import 'model.dart';
import 'notifier.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final docs = await getApplicationDocumentsDirectory();
  final store = BucketStore(Directory('${docs.path}/bucket'));
  await store.load();
  final notifier = Notifier(store);
  runApp(BucketApp(store: store, notifier: notifier));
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
          seedColor: const Color(0xFF8E9BFF),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0B0F26),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF0B0F26)),
      ),
      home: HomePage(store: store, notifier: notifier, useSensors: useSensors),
    );
  }
}
