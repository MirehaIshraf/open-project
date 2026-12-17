import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import 'vault.dart';

Future<Vault> openVault() async {
  final docs = await getApplicationDocumentsDirectory();
  final vault = FolderVault(Directory('${docs.path}/bucket'));
  await vault.open();
  return vault;
}

class FolderVault implements Vault {
  FolderVault(this.root);
  final Directory root;

  File _file(String name) => File('${root.path}/$name');

  @override
  Future<void> open() =>
      Directory('${root.path}/media').create(recursive: true);

  @override
  Future<bool> has(String name) => _file(name).exists();

  @override
  Future<Uint8List?> read(String name) async {
    final file = _file(name);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> write(String name, Uint8List bytes) async {
    // Write then rename, so a crash cannot leave a half-written file.
    final tmp = _file('$name.tmp');
    await tmp.parent.create(recursive: true);
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(_file(name).path);
  }

  @override
  Future<void> writeStream(String name, Stream<List<int>> bytes) =>
      bytes.pipe(_file(name).openWrite());

  @override
  Future<void> move(String from, String to) =>
      _file(from).rename(_file(to).path);

  @override
  Future<void> delete(String name) async {
    try {
      await _file(name).delete();
    } on FileSystemException {
      // Already gone.
    }
  }

  @override
  ImageProvider image(String name) => FileImage(_file(name));

  @override
  String pathOf(String name) => _file(name).path;

  @override
  Future<String> link(String name) async => _file(name).uri.toString();

  @override
  void unlink(String link) {}

  /// Recorders already write to [pathOf].
  @override
  Future<void> adopt(String? link, String name) async {}

  @override
  Stream<void> get changedElsewhere => const Stream.empty();
}
