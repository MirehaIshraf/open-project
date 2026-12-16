import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'home.dart';
import 'model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final docs = await getApplicationDocumentsDirectory();
  final store = BucketStore(Directory('${docs.path}/bucket'));
  await store.load();
  runApp(BucketApp(store: store));
}

class BucketApp extends StatelessWidget {
  const BucketApp({super.key, required this.store, this.useSensors = true});
  final BucketStore store;
  final bool useSensors;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bucket',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8F7BE8),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF17123A),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF17123A)),
      ),
      home: HomePage(store: store, useSensors: useSensors),
    );
  }
}
