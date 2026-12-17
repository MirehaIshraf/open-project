import 'dart:typed_data';

import 'package:flutter/painting.dart';

import 'vault_io.dart' if (dart.library.js_interop) 'vault_web.dart' as here;

/// Opens the place where this device keeps the bucket.
Future<Vault> openVault() => here.openVault();

/// Where plans and their files live: a folder on a phone, the browser's own
/// database on the web. Names look like `bucket.json` or `media/photo.png`.
abstract class Vault {
  /// Gets ready for use. Throws when the device's storage does not answer.
  Future<void> open();

  Future<bool> has(String name);

  /// Null when there is nothing by that name.
  Future<Uint8List?> read(String name);

  /// All or nothing: a crash never leaves half of it.
  Future<void> write(String name, Uint8List bytes);
  Future<void> writeStream(String name, Stream<List<int>> bytes);

  Future<void> move(String from, String to);

  /// Fine when it is already gone.
  Future<void> delete(String name);

  ImageProvider image(String name);

  /// The place on disk, for players and recorders that work with files
  /// themselves. Null in a browser, which has none.
  String? pathOf(String name);

  /// In a browser, a link to play from until [unlink].
  Future<String> link(String name);
  void unlink(String link);

  /// Takes over what a recorder left at [link].
  Future<void> adopt(String? link, String name);

  /// Rings when another tab has saved `bucket.json`.
  Stream<void> get changedElsewhere;
}
