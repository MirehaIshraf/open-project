import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

enum OrbKind {
  plan('Plan', Color(0xFFEC7A5C), Icons.flag_rounded),
  work('Work', Color(0xFF8DB0E2), Icons.bolt_rounded),
  idea('Idea', Color(0xFFEDBB55), Icons.lightbulb_rounded),
  random('Random', Color(0xFF9CC5A1), Icons.bubble_chart_rounded);

  const OrbKind(this.label, this.color, this.icon);
  final String label;
  final Color color;
  final IconData icon;
}

enum PosterArt {
  dunes('Dunes'),
  doorway('Doorway'),
  eclipse('Eclipse'),
  orbit('Orbit'),
  arches('Arches'),
  twoSelves('Two selves'),
  stairs('Stairs'),
  voyage('Voyage'),
  bloom('Bloom'),
  summit('Summit'),
  phases('Moon phases'),
  balloon('Balloon'),
  labyrinth('Labyrinth'),
  lighthouse('Lighthouse'),
  rain('Rain'),
  mirror('Mirror');

  const PosterArt(this.label);
  final String label;
}

/// The same number for the same text, on every phone and every run.
int stableHash(String text) {
  var h = 5;
  for (final c in text.codeUnits) {
    h = (h * 33 + c) & 0x3fffffff;
  }
  return h;
}

enum AttachmentKind { image, pdf, audio }

class Attachment {
  const Attachment({
    required this.kind,
    required this.name,
    required this.file,
  });

  final AttachmentKind kind;

  /// Name shown to the user.
  final String name;

  /// File name inside the store's media folder.
  final String file;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'name': name,
    'file': file,
  };

  factory Attachment.fromJson(Map<String, dynamic> j) => Attachment(
    kind: AttachmentKind.values.byName(j['kind'] as String),
    name: j['name'] as String,
    file: j['file'] as String,
  );
}

/// An alarm on an orb: once on [date], or every week on [days] (1 = Monday).
class Reminder {
  const Reminder({
    required this.hour,
    required this.minute,
    this.days = const {},
    this.date,
  });

  final int hour;
  final int minute;
  final Set<int> days;
  final DateTime? date;

  bool get repeats => days.isNotEmpty;

  DateTime on(DateTime day) =>
      DateTime(day.year, day.month, day.day, hour, minute);

  /// The next time it rings, or null when a one-time alarm has passed.
  DateTime? nextAfter(DateTime now) {
    if (!repeats) {
      final at = on(date ?? now);
      return at.isAfter(now) ? at : null;
    }
    for (var i = 0; i <= 7; i++) {
      final at = on(DateTime(now.year, now.month, now.day + i));
      if (days.contains(at.weekday) && at.isAfter(now)) return at;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'hour': hour,
    'minute': minute,
    'days': days.toList()..sort(),
    if (date != null) 'date': date!.toIso8601String(),
  };

  factory Reminder.fromJson(Map<String, dynamic> j) => Reminder(
    hour: j['hour'] as int,
    minute: j['minute'] as int,
    days: {for (final d in j['days'] as List) d as int},
    date: j['date'] == null ? null : DateTime.parse(j['date'] as String),
  );
}

/// One thing in the bucket. When [doneAt] is set it is a star in the sky.
class Orb {
  const Orb({
    required this.id,
    required this.title,
    this.note = '',
    required this.kind,
    this.attachments = const [],
    this.quotes = const [],
    this.reminder,
    this.isHeart = false,
    this.poster,
    required this.createdAt,
    required this.touchedAt,
    this.doneAt,
  });

  final String id;
  final String title;
  final String note;
  final OrbKind kind;
  final List<Attachment> attachments;

  /// Words for the future self; they come back as flashcards.
  final List<String> quotes;
  final Reminder? reminder;

  /// The one plan that matters most. It beats.
  final bool isHeart;

  /// The art on its ball and flashcard. Null shows its own picture, or lets
  /// the app choose.
  final PosterArt? poster;
  final DateTime createdAt;
  final DateTime touchedAt;
  final DateTime? doneAt;

  Attachment? get photo {
    for (final a in attachments) {
      if (a.kind == AttachmentKind.image) return a;
    }
    return null;
  }

  bool get isDone => doneAt != null;

  /// 1 when recently opened, fading to 0.25 after three weeks of neglect.
  double glow(DateTime now) {
    final days = now.difference(touchedAt).inMinutes / (60 * 24);
    return (1 - 0.75 * days / 21).clamp(0.25, 1.0);
  }

  Orb copyWith({
    String? title,
    String? note,
    OrbKind? kind,
    List<Attachment>? attachments,
    List<String>? quotes,
    Reminder? Function()? reminder,
    bool? isHeart,
    PosterArt? Function()? poster,
    DateTime? touchedAt,
    DateTime? doneAt,
    bool clearDone = false,
  }) => Orb(
    id: id,
    title: title ?? this.title,
    note: note ?? this.note,
    kind: kind ?? this.kind,
    attachments: attachments ?? this.attachments,
    quotes: quotes ?? this.quotes,
    reminder: reminder == null ? this.reminder : reminder(),
    isHeart: isHeart ?? this.isHeart,
    poster: poster == null ? this.poster : poster(),
    createdAt: createdAt,
    touchedAt: touchedAt ?? this.touchedAt,
    doneAt: clearDone ? null : doneAt ?? this.doneAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'note': note,
    'kind': kind.name,
    'attachments': [for (final a in attachments) a.toJson()],
    'quotes': quotes,
    if (reminder != null) 'reminder': reminder!.toJson(),
    'isHeart': isHeart,
    if (poster != null) 'poster': poster!.name,
    'createdAt': createdAt.toIso8601String(),
    'touchedAt': touchedAt.toIso8601String(),
    if (doneAt != null) 'doneAt': doneAt!.toIso8601String(),
  };

  factory Orb.fromJson(Map<String, dynamic> j) => Orb(
    id: j['id'] as String,
    title: j['title'] as String,
    note: j['note'] as String,
    kind: OrbKind.values.byName(j['kind'] as String),
    attachments: [
      for (final a in j['attachments'] as List)
        Attachment.fromJson(a as Map<String, dynamic>),
    ],
    quotes: [for (final q in j['quotes'] as List? ?? []) q as String],
    reminder: j['reminder'] == null
        ? null
        : Reminder.fromJson(j['reminder'] as Map<String, dynamic>),
    isHeart: j['isHeart'] as bool? ?? false,
    poster: PosterArt.values.asNameMap()[j['poster']],
    createdAt: DateTime.parse(j['createdAt'] as String),
    touchedAt: DateTime.parse(j['touchedAt'] as String),
    doneAt: j['doneAt'] == null ? null : DateTime.parse(j['doneAt'] as String),
  );
}

/// Keeps every orb in one JSON file, with attachments copied next to it.
class BucketStore extends ChangeNotifier {
  BucketStore(this.root);

  final Directory root;
  final List<Orb> _orbs = [];
  Future<void> _lastWrite = Future.value();

  /// Set when the last save failed, so the UI can warn instead of losing data.
  Object? saveError;

  File get _file => File('${root.path}/bucket.json');
  Directory get _media => Directory('${root.path}/media');

  List<Orb> get inBucket => [
    for (final o in _orbs)
      if (!o.isDone) o,
  ];
  List<Orb> get inSky => [
    for (final o in _orbs)
      if (o.isDone) o,
  ]..sort((a, b) => a.doneAt!.compareTo(b.doneAt!));

  String pathOf(Attachment a) => '${_media.path}/${a.file}';

  static String newId() =>
      '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(900) + 100}';

  Future<void> load() async {
    await _media.create(recursive: true);
    if (!await _file.exists()) return;
    try {
      final data = jsonDecode(await _file.readAsString()) as List;
      final loaded = [
        for (final o in data) Orb.fromJson(o as Map<String, dynamic>),
      ];
      _orbs
        ..clear()
        ..addAll(loaded);
    } catch (_) {
      // Keep the unreadable file: never overwrite someone's plans.
      await _file.rename('${_file.path}.${newId()}.broken');
    }
    notifyListeners();
  }

  Orb? byId(String id) {
    for (final o in _orbs) {
      if (o.id == id) return o;
    }
    return null;
  }

  void put(Orb orb) {
    if (orb.isHeart && !orb.isDone) {
      // There is only ever one heart.
      for (var i = 0; i < _orbs.length; i++) {
        if (_orbs[i].isHeart && _orbs[i].id != orb.id) {
          _orbs[i] = _orbs[i].copyWith(isHeart: false);
        }
      }
    }
    final i = _orbs.indexWhere((o) => o.id == orb.id);
    i < 0 ? _orbs.add(orb) : _orbs[i] = orb;
    _changed();
  }

  void finish(Orb orb) => put(orb.copyWith(doneAt: DateTime.now()));

  void bringBack(Orb orb) =>
      put(orb.copyWith(clearDone: true, touchedAt: DateTime.now()));

  Future<void> delete(Orb orb) async {
    _orbs.removeWhere((o) => o.id == orb.id);
    _changed();
    await _lastWrite;
    for (final a in orb.attachments) {
      await deleteMedia(a);
    }
  }

  /// Reserves a path in the media folder for a new file.
  ({String file, String path}) newMediaPath(String extension) {
    final safe = extension.replaceAll(RegExp('[^A-Za-z0-9]'), '');
    final file = safe.isEmpty ? newId() : '${newId()}.$safe';
    return (file: file, path: '${_media.path}/$file');
  }

  Future<Attachment> addSketch(Uint8List png) async {
    final slot = newMediaPath('png');
    await File(slot.path).writeAsBytes(png, flush: true);
    return Attachment(
      kind: AttachmentKind.image,
      name: 'Sketch',
      file: slot.file,
    );
  }

  Future<void> deleteMedia(Attachment a) async {
    try {
      await File(pathOf(a)).delete();
    } on FileSystemException {
      // Already gone.
    }
  }

  void _changed() {
    final json = jsonEncode([for (final o in _orbs) o.toJson()]);
    _lastWrite = _lastWrite.then((_) async {
      try {
        await write(json);
        saveError = null;
      } catch (e) {
        saveError = e;
        notifyListeners();
      }
    });
    notifyListeners();
  }

  @protected
  Future<void> write(String json) async {
    // Write then rename, so a crash cannot leave a half-written file.
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename(_file.path);
  }

  /// Completes once everything so far is on disk.
  Future<void> flushed() => _lastWrite;
}
