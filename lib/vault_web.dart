import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:web/web.dart' as web;

import 'vault.dart';

Future<Vault> openVault() async {
  final vault = BrowserVault();
  await vault.open();
  return vault;
}

/// Keeps everything in the browser's own database, on this computer only.
class BrowserVault implements Vault {
  static const _files = 'files';
  web.IDBDatabase? _db;
  final _channel = web.BroadcastChannel('bucket');
  final _elsewhere = StreamController<void>.broadcast();

  @override
  Stream<void> get changedElsewhere => _elsewhere.stream;

  @override
  Future<void> open() async {
    await _connect();
    _channel.onmessage = ((web.Event _) => _elsewhere.add(null)).toJS;
    // Asks the browser not to clear the bucket when the disk gets full.
    unawaited(_persist());
  }

  static Future<void> _persist() async {
    try {
      await web.window.navigator.storage.persist().toDart;
    } catch (e) {
      debugPrint('Storage may be cleared by the browser: $e');
    }
  }

  Future<web.IDBDatabase> _connect() async {
    final request = web.window.indexedDB.open('bucket', 1);
    request.onupgradeneeded = ((web.Event _) {
      (request.result! as web.IDBDatabase).createObjectStore(_files);
    }).toJS;
    final db = await _answer(request) as web.IDBDatabase;
    // Never stand in the way of a newer version in another tab.
    db.onversionchange = ((web.Event _) => db.close()).toJS;
    return _db = db;
  }

  static Future<JSAny?> _answer(web.IDBRequest request) {
    final done = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) => done.complete(request.result)).toJS;
    request.onerror = ((web.Event _) => done.completeError(
      StateError(request.error?.message ?? 'The browser storage failed'),
    )).toJS;
    return done.future;
  }

  Future<T> _with<T>(Future<T> Function(web.IDBDatabase) work) async {
    try {
      return await work(_db ?? await _connect());
    } catch (_) {
      // Browsers sometimes close a sleeping connection. Once more, with a new
      // one; a real problem will show again.
      return work(await _connect());
    }
  }

  Future<JSAny?> _get(String name) => _with(
    (db) => _answer(
      db
          .transaction(_files.toJS, 'readonly')
          .objectStore(_files)
          .get(name.toJS),
    ),
  );

  /// Everything [edit] does happens, or none of it.
  Future<void> _change(void Function(web.IDBObjectStore) edit) => _with((db) {
    final done = Completer<void>();
    final step = db.transaction(
      _files.toJS,
      'readwrite',
      web.IDBTransactionOptions(durability: 'strict'),
    );
    void fail(web.Event _) {
      if (done.isCompleted) return;
      done.completeError(
        StateError(step.error?.message ?? 'The browser storage is full'),
      );
    }

    step
      ..oncomplete = ((web.Event _) => done.complete()).toJS
      ..onabort = fail.toJS
      ..onerror = fail.toJS;
    edit(step.objectStore(_files));
    return done.future;
  });

  @override
  Future<bool> has(String name) async => await _get(name) != null;

  @override
  Future<Uint8List?> read(String name) async =>
      (await _get(name) as JSUint8Array?)?.toDart;

  @override
  Future<void> write(String name, Uint8List bytes) async {
    await _change((files) => files.put(bytes.toJS, name.toJS));
    if (name == 'bucket.json') _channel.postMessage('saved'.toJS);
  }

  @override
  Future<void> writeStream(String name, Stream<List<int>> bytes) async {
    final all = BytesBuilder(copy: false);
    await bytes.forEach(all.add);
    await write(name, all.takeBytes());
  }

  @override
  Future<void> move(String from, String to) async {
    final bytes = await _get(from);
    if (bytes == null) return;
    await _change((files) {
      files.put(bytes, to.toJS);
      files.delete(from.toJS);
    });
  }

  @override
  Future<void> delete(String name) =>
      _change((files) => files.delete(name.toJS));

  @override
  ImageProvider image(String name) => _VaultImage(this, name);

  @override
  String? pathOf(String name) => null;

  @override
  Future<String> link(String name) async {
    final bytes = await _get(name);
    if (bytes == null) throw StateError('$name is missing');
    final type = switch (name.split('.').last) {
      'm4a' || 'aac' => 'audio/mp4',
      'webm' || 'opus' => 'audio/webm',
      'mp3' => 'audio/mpeg',
      'ogg' => 'audio/ogg',
      'wav' => 'audio/wav',
      'flac' => 'audio/flac',
      _ => '',
    };
    final blob = web.Blob([bytes].toJS, web.BlobPropertyBag(type: type));
    return web.URL.createObjectURL(blob);
  }

  @override
  void unlink(String link) => web.URL.revokeObjectURL(link);

  @override
  Future<void> adopt(String? link, String name) async {
    if (link == null) throw StateError('Nothing was recorded');
    final answer = await web.window.fetch(link.toJS).toDart;
    final bytes = await answer.arrayBuffer().toDart;
    await write(name, bytes.toDart.asUint8List());
    unlink(link);
  }
}

@immutable
class _VaultImage extends ImageProvider<_VaultImage> {
  const _VaultImage(this.vault, this.name);
  final BrowserVault vault;
  final String name;

  @override
  Future<_VaultImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _VaultImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await vault.read(name);
    if (bytes == null) throw StateError('$name is missing');
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is _VaultImage && other.name == name;

  @override
  int get hashCode => name.hashCode;
}
