// Bucket in a browser, on this computer only.
//
//   dart run tool/web.dart           builds it, then serves it
//   dart run tool/web.dart --build   only builds it
//   dart run tool/web.dart --serve   only serves the last build
import 'dart:convert';
import 'dart:io';

/// Plans are kept per address, so this must stay the same.
const _port = 8765;

const _fonts = [
  {
    'family': 'Roboto',
    'fonts': [
      {'asset': 'assets/web/Roboto-Regular.ttf'},
      {'asset': 'assets/web/Roboto-Medium.ttf', 'weight': 500},
      {'asset': 'assets/web/Roboto-Bold.ttf', 'weight': 700},
    ],
  },
  {
    'family': 'Noto Sans Bengali',
    'fonts': [
      {'asset': 'assets/web/NotoSansBengali.ttf'},
    ],
  },
];

Future<void> main(List<String> args) async {
  Directory.current = File.fromUri(Platform.script).parent.parent;
  if (!args.contains('--serve')) await _build();
  if (!args.contains('--build')) await _serve(Directory('build/web'));
}

Future<void> _build() async {
  final flutter = await Process.start(
    'flutter',
    ['build', 'web', '--release', '--wasm', '--no-web-resources-cdn'],
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await flutter.exitCode;
  if (code != 0) exit(code);

  // Listed here and not in pubspec.yaml, which would put them on phones too.
  final manifest = File('build/web/assets/FontManifest.json');
  final families = jsonDecode(await manifest.readAsString()) as List;
  for (final family in _fonts) {
    families.removeWhere((f) => (f as Map)['family'] == family['family']);
    families.add(family);
  }
  await manifest.writeAsString(jsonEncode(families));
}

const _types = {
  'html': 'text/html; charset=utf-8',
  'js': 'text/javascript; charset=utf-8',
  'mjs': 'text/javascript; charset=utf-8',
  'json': 'application/json; charset=utf-8',
  'wasm': 'application/wasm',
  'png': 'image/png',
  'ttf': 'font/ttf',
  'otf': 'font/otf',
  'txt': 'text/plain; charset=utf-8',
};

Future<void> _serve(Directory root) async {
  if (!File('${root.path}/index.html').existsSync()) {
    stderr.writeln('Nothing is built yet. Run: dart run tool/web.dart');
    exit(1);
  }
  final HttpServer server;
  try {
    // Only this computer can reach it.
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, _port);
  } on SocketException {
    stderr.writeln('Port $_port is taken. Is Bucket already being served?');
    exit(1);
  }
  stdout.writeln('Bucket is at http://localhost:$_port  (Ctrl+C stops it)');
  await for (final request in server) {
    try {
      await _answer(root, request);
    } catch (e) {
      stderr.writeln('${request.uri}: $e');
    }
  }
}

Future<void> _answer(Directory root, HttpRequest request) async {
  final response = request.response;
  if (request.headers.host != 'localhost') {
    // Another name would mean another, empty bucket.
    await response.redirect(
      Uri.parse('http://localhost:$_port/'),
      status: HttpStatus.temporaryRedirect,
    );
    return;
  }
  final parts = request.uri.pathSegments.where((s) => s.isNotEmpty).toList();
  final file = File(
    [root.path, if (parts.isEmpty) 'index.html' else ...parts].join('/'),
  );
  if (parts.any((s) => s == '..' || s.contains(RegExp(r'[\\/:]'))) ||
      !file.existsSync()) {
    response.statusCode = HttpStatus.notFound;
  } else {
    response.headers
      ..set('Content-Type', _types[file.path.split('.').last] ?? 'text/plain')
      ..set('Cache-Control', 'no-cache')
      // These two let the browser draw on a thread of its own.
      ..set('Cross-Origin-Opener-Policy', 'same-origin')
      ..set('Cross-Origin-Embedder-Policy', 'credentialless')
      ..set('X-Content-Type-Options', 'nosniff');
    if (request.method != 'HEAD') await response.addStream(file.openRead());
  }
  await response.close();
}
