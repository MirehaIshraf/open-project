import 'dart:async';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import 'alarm_sheet.dart';
import 'attachments.dart';
import 'laptop.dart';
import 'model.dart';
import 'posters.dart';
import 'quote_page.dart';
import 'sketch_page.dart';

const _imageTypes = ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'heic'];
const _audioTypes = ['mp3', 'm4a', 'wav', 'aac', 'ogg', 'opus', 'flac', 'amr'];

AttachmentKind? _kindOf(String extension) => extension == 'pdf'
    ? AttachmentKind.pdf
    : _imageTypes.contains(extension)
    ? AttachmentKind.image
    : _audioTypes.contains(extension)
    ? AttachmentKind.audio
    : null;

/// A new orb is returned once dropped in. Changes to an existing one are
/// kept the moment they happen, and return null.
///
/// [askFor] requests phone permissions and returns a warning, if any.
Future<Orb?> showOrbSheet(
  BuildContext context,
  BucketStore store, {
  Orb? orb,
  Future<String?> Function(Orb)? askFor,
}) {
  return showModalBottomSheet<Orb>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: ink,
    builder: (_) => OrbSheet(store: store, orb: orb, askFor: askFor),
  );
}

class OrbSheet extends StatefulWidget {
  const OrbSheet({super.key, required this.store, this.orb, this.askFor});
  final BucketStore store;
  final Orb? orb;
  final Future<String?> Function(Orb)? askFor;

  @override
  State<OrbSheet> createState() => _OrbSheetState();
}

class _OrbSheetState extends State<OrbSheet> {
  late final _title = TextEditingController(text: widget.orb?.title);
  late final _note = TextEditingController(text: widget.orb?.note);

  late OrbKind _kind = widget.orb?.kind ?? OrbKind.idea;
  late final List<Attachment> _attachments = [...?widget.orb?.attachments];
  late final List<String> _quotes = [...?widget.orb?.quotes];
  late Reminder? _reminder = widget.orb?.reminder;
  late bool _heart = widget.orb?.isHeart ?? false;

  /// Null shows the orb's own photo or sketch.
  late PosterArt? _poster = switch (widget.orb) {
    null => PosterArt.values[Random().nextInt(PosterArt.values.length)],
    final o => o.poster == null && o.photo != null ? null : posterOf(o),
  };
  late final _pager = PageController(initialPage: _looks.indexOf(_poster));

  bool _dropped = false;
  bool _busy = false;
  String? _error;

  AudioRecorder? _recorder;
  Attachment? _recording;
  Timer? _clock;
  int _seconds = 0;

  BucketStore get _store => widget.store;
  bool get _isNew => widget.orb == null;

  Attachment? get _photo {
    for (final a in _attachments) {
      if (a.kind == AttachmentKind.image) return a;
    }
    return null;
  }

  /// What the header can be swiped through.
  List<PosterArt?> get _looks => [
    if (_photo != null) null,
    ...PosterArt.values,
  ];

  @override
  void dispose() {
    _clock?.cancel();
    _title.dispose();
    _note.dispose();
    _pager.dispose();
    unawaited(_cleanUp());
    super.dispose();
  }

  Future<void> _cleanUp() async {
    final recording = _recording;
    if (recording != null) {
      var kept = true;
      try {
        await _store.vault.adopt(await _recorder?.stop(), recording.place);
      } catch (_) {
        kept = false;
      }
      final orb = _isNew || !kept ? null : _store.byId(widget.orb!.id);
      if (orb == null) {
        await _store.deleteMedia(recording);
      } else {
        // Closing the sheet mid-sentence should not lose the sentence.
        _store.put(orb.copyWith(attachments: [...orb.attachments, recording]));
      }
    }
    await _recorder?.dispose();
    if (_isNew && !_dropped) {
      for (final a in _attachments) {
        await _store.deleteMedia(a);
      }
    }
  }

  /// Applies a change and, for an existing orb, keeps it right away.
  void _change(VoidCallback edit) {
    setState(edit);
    _keep();
  }

  void _keep() {
    if (_isNew) return;
    final orb = _store.byId(widget.orb!.id);
    if (orb == null) return;
    final title = _title.text.trim();
    _store.put(_filled(orb, title.isEmpty ? orb.title : title));
  }

  Orb _filled(Orb orb, String title) => orb.copyWith(
    title: title,
    note: _note.text.trim(),
    kind: _kind,
    attachments: [..._attachments],
    quotes: [..._quotes],
    reminder: () => _reminder,
    isHeart: _heart,
    poster: () => _poster,
    touchedAt: DateTime.now(),
  );

  /// An existing orb asks for permissions at once; a new one when dropped.
  Future<void> _ask() async {
    if (_isNew) return;
    final orb = _store.byId(widget.orb!.id);
    if (orb == null) return;
    final warning = await widget.askFor?.call(orb);
    if (mounted && warning != null) setState(() => _error = warning);
  }

  void _attach(Attachment a) {
    final first = a.kind == AttachmentKind.image && _photo == null;
    _change(() {
      _attachments.add(a);
      // A new picture is proudly shown on the ball.
      if (first) _poster = null;
    });
    _turnHeader();
  }

  void _detach(Attachment a) {
    _change(() {
      _attachments.remove(a);
      if (_photo == null) _poster ??= PosterArt.values.first;
    });
    _turnHeader();
    unawaited(_store.deleteMedia(a));
  }

  /// The pages shift when a picture comes or goes.
  void _turnHeader() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pager.hasClients) {
        _pager.jumpToPage(_looks.indexOf(_poster));
      }
    });
  }

  Future<void> _guard(String problem, Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (_) {
      if (mounted) setState(() => _error = problem);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFiles() =>
      _guard('That file could not be added.', () async {
        final picked = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf', ..._imageTypes, ..._audioTypes],
        );
        for (final f in picked) {
          final type = f.extension?.toLowerCase() ?? '';
          final kind = _kindOf(type);
          if (kind == null) {
            if (mounted) {
              setState(() => _error = 'Only photos, PDFs and audio fit here.');
            }
            continue;
          }
          final a = Attachment(
            kind: kind,
            name: f.name,
            file: BucketStore.newFile(type),
          );
          try {
            await _store.vault.writeStream(
              a.place,
              f.readAsByteStream().cast<List<int>>(),
            );
          } catch (_) {
            await _store.deleteMedia(a);
            rethrow;
          }
          if (!mounted) {
            await _store.deleteMedia(a);
            return;
          }
          _attach(a);
        }
      });

  Future<void> _sketch() => _guard('The sketch could not be kept.', () async {
    final bytes = await openSketchpad(context);
    if (bytes == null) return;
    final a = await _store.addSketch(bytes);
    if (!mounted) {
      await _store.deleteMedia(a);
      return;
    }
    _attach(a);
  });

  Future<void> _toggleRecording() => _guard(
    'Recording did not work.',
    () => _recording == null ? _startRecording() : _stopRecording(),
  );

  Future<void> _startRecording() async {
    final recorder = _recorder ??= AudioRecorder();
    if (!await recorder.hasPermission()) {
      if (mounted) {
        setState(() => _error = 'Allow the microphone to record your voice.');
      }
      return;
    }
    // Some browsers cannot record what phones do.
    final usual =
        !kIsWeb || await recorder.isEncoderSupported(AudioEncoder.aacLc);
    if (!mounted) return;
    final now = TimeOfDay.now().format(context);
    final a = Attachment(
      kind: AttachmentKind.audio,
      name: 'Voice note, $now',
      file: BucketStore.newFile(usual ? 'm4a' : 'webm'),
    );
    await recorder.start(
      RecordConfig(encoder: usual ? AudioEncoder.aacLc : AudioEncoder.opus),
      path: _store.vault.pathOf(a.place) ?? '',
    );
    if (!mounted) {
      // The sheet closed while the microphone was starting.
      await _store.deleteMedia(a);
      return;
    }
    setState(() {
      _recording = a;
      _seconds = 0;
    });
    _clock = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() => _seconds++),
    );
  }

  Future<void> _stopRecording() async {
    _clock?.cancel();
    final done = _recording!;
    await _store.vault.adopt(await _recorder!.stop(), done.place);
    if (!mounted) return;
    _recording = null;
    _attach(done);
  }

  /// Writes a new quote, or changes the one at [index].
  Future<void> _writeQuote([int? index]) async {
    final words = await openQuotePage(
      context,
      words: index == null ? '' : _quotes[index],
    );
    if (words == null || words.isEmpty || !mounted) return;
    _change(() {
      if (index == null) {
        _quotes.add(words);
      } else {
        _quotes[index] = words;
      }
    });
    await _ask();
  }

  Future<void> _setAlarm() async {
    final result = await showAlarmSheet(context, _reminder);
    if (result == null || !mounted) return;
    _change(() => _reminder = result.reminder);
    if (_reminder != null) await _ask();
  }

  Future<void> _dropIn() async {
    if (_recording != null) await _toggleRecording();
    if (!mounted || _recording != null) return;
    final title = [
      _title.text.trim(),
      _note.text.trim().split('\n').first,
      ..._quotes,
      for (final a in _attachments) a.name,
    ].firstWhere((s) => s.isNotEmpty, orElse: () => '');
    if (title.isEmpty) {
      setState(() => _error = 'Write a word, or add anything above.');
      return;
    }
    final now = DateTime.now();
    final blank = Orb(
      id: BucketStore.newId(),
      title: title,
      kind: _kind,
      createdAt: now,
      touchedAt: now,
    );
    final orb = _filled(blank, title);
    _dropped = true;
    _store.put(orb);
    Navigator.pop(context, orb);
  }

  Future<void> _delete(Orb orb) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this for good?'),
        content: const Text('Its photos, files and recordings go with it.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    unawaited(_store.delete(_store.byId(orb.id) ?? orb));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final orb = widget.orb;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          // Clear of the phone's own buttons.
          20 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _header(),
            TextField(
              controller: _title,
              // Back from choosing a file, the next letter must not wipe it.
              selectAllOnFocus: false,
              onChanged: (_) => _keep(),
              // No keyboard slides up on a laptop: just type, then Enter.
              autofocus: onLaptop && _isNew,
              onSubmitted: onLaptop && _isNew ? (_) => _dropIn() : null,
              style: text.headlineSmall,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: "What's on your mind?",
                border: InputBorder.none,
              ),
            ),
            TextField(
              controller: _note,
              selectAllOnFocus: false,
              onChanged: (_) => _keep(),
              minLines: 1,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Add a note (optional)',
                border: InputBorder.none,
              ),
            ),
            const SizedBox(height: 8),
            KindPills(selected: _kind, onTap: (k) => _change(() => _kind = k)),
            const SizedBox(height: 14),
            for (final (i, q) in _quotes.indexed)
              _Line(
                icon: Icons.format_quote_rounded,
                text: q,
                removeLabel: 'Remove quote',
                onTap: () => _writeQuote(i),
                onRemove: () => _change(() => _quotes.removeAt(i)),
              ),
            if (_reminder case final reminder?)
              _Line(
                icon: Icons.alarm_rounded,
                text: describeReminder(context, reminder),
                removeLabel: 'Remove alarm',
                onTap: _setAlarm,
                onRemove: () => _change(() => _reminder = null),
              ),
            for (final a in _attachments)
              AttachmentTile(
                key: ValueKey(a.file),
                attachment: a,
                store: _store,
                onRemove: () => _detach(a),
              ),
            const SizedBox(height: 4),
            _tools(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFFFFB4A8)),
                ),
              ),
            const SizedBox(height: 14),
            if (orb == null)
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _kind.color,
                    foregroundColor: ink,
                    textStyle: text.titleMedium,
                  ),
                  onPressed: _busy ? null : _dropIn,
                  child: const Text('Drop it in'),
                ),
              )
            else
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  // Stretches the row to the full width.
                  const SizedBox(width: double.infinity),
                  TextButton.icon(
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Delete'),
                    onPressed: () => _delete(orb),
                  ),
                  TextButton.icon(
                    icon: Icon(
                      orb.isDone
                          ? Icons.south_rounded
                          : Icons.auto_awesome_rounded,
                    ),
                    label: Text(orb.isDone ? 'Back to bucket' : 'I did it'),
                    onPressed: () {
                      final now = _store.byId(orb.id) ?? orb;
                      orb.isDone ? _store.bringBack(now) : _store.finish(now);
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _tools() {
    final recording = _recording != null;
    final seconds = (_seconds % 60).toString().padLeft(2, '0');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AddButton(
          icon: Icons.format_quote_rounded,
          label: 'Quote',
          onTap: _writeQuote,
        ),
        _AddButton(icon: Icons.alarm_rounded, label: 'Alarm', onTap: _setAlarm),
        _AddButton(
          icon: Icons.attach_file_rounded,
          label: 'Attach',
          onTap: _busy ? null : _pickFiles,
        ),
        _AddButton(
          icon: recording ? Icons.stop_rounded : Icons.mic_rounded,
          label: recording ? '${_seconds ~/ 60}:$seconds' : 'Speak',
          active: recording,
          onTap: _busy ? null : _toggleRecording,
        ),
        _AddButton(
          icon: Icons.draw_rounded,
          label: 'Sketch',
          onTap: _busy ? null : _sketch,
        ),
      ],
    );
  }

  /// Swipe to change the poster. It is on the ball before you look up.
  Widget _header() {
    final looks = _looks;
    final room =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    return SizedBox(
      // Makes way for the words when a keyboard is open on a small phone.
      height: (room * 0.28).clamp(96.0, 170.0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            MouseDrag(
              child: PageView.builder(
                controller: _pager,
                itemCount: looks.length,
                onPageChanged: (i) {
                  if (looks[i] == _poster) return;
                  HapticFeedback.selectionClick();
                  _change(() => _poster = looks[i]);
                },
                itemBuilder: (_, i) {
                  final art = looks[i];
                  return Semantics(
                    label: art == null ? 'Your picture' : '${art.label} poster',
                    image: true,
                    child: art == null
                        ? Image(
                            image: ResizeImage(
                              _store.picture(_photo!),
                              width: 1000,
                            ),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.broken_image_rounded),
                          )
                        : PosterView(art),
                  );
                },
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton(
                tooltip: _heart ? 'No longer my heart' : 'Make it my heart',
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0x99181A33),
                  foregroundColor: _heart
                      ? const Color(0xFFF2849A)
                      : Colors.white,
                ),
                icon: Icon(
                  _heart
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                ),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  _change(() => _heart = !_heart);
                },
              ),
            ),
            Positioned(
              left: 4,
              bottom: 4,
              child: IconButton(
                tooltip: 'Next poster',
                onPressed: () => _pager.animateToPage(
                  (_looks.indexOf(_poster) + 1) % _looks.length,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                ),
                icon: const CircleAvatar(
                  radius: 16,
                  backgroundColor: Color(0x99181A33),
                  foregroundColor: Colors.white,
                  child: Icon(Icons.swipe_rounded, size: 18),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The four kinds in one calm row.
class KindPills extends StatelessWidget {
  const KindPills({super.key, required this.selected, required this.onTap});
  final OrbKind? selected;
  final ValueChanged<OrbKind> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final k in OrbKind.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Semantics(
                button: true,
                selected: selected == k,
                child: Material(
                  color: selected == k
                      ? k.color
                      : Colors.white.withValues(alpha: 0.07),
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onTap(k),
                    child: SizedBox(
                      height: 44,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              k.label,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: selected == k ? ink : k.color,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.text,
    required this.removeLabel,
    required this.onRemove,
    this.onTap,
  });

  final IconData icon;
  final String text;
  final String removeLabel;
  final VoidCallback onRemove;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.white70),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          IconButton(
            tooltip: removeLabel,
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              CircleAvatar(
                radius: 25,
                backgroundColor: active
                    ? const Color(0xFFE8674A)
                    : Colors.white.withValues(alpha: 0.1),
                foregroundColor: Colors.white,
                child: Icon(icon),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
