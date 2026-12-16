import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';

import 'alarm_sheet.dart';
import 'attachments.dart';
import 'model.dart';
import 'posters.dart';

/// Returns the orb when it was saved.
Future<Orb?> showOrbSheet(BuildContext context, BucketStore store, [Orb? orb]) {
  return showModalBottomSheet<Orb>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: ink,
    builder: (_) => OrbSheet(store: store, orb: orb),
  );
}

/// Creates a new orb, or opens an existing one.
class OrbSheet extends StatefulWidget {
  const OrbSheet({super.key, required this.store, this.orb});
  final BucketStore store;
  final Orb? orb;

  @override
  State<OrbSheet> createState() => _OrbSheetState();
}

class _OrbSheetState extends State<OrbSheet> {
  late final _title = TextEditingController(text: widget.orb?.title);
  late final _note = TextEditingController(text: widget.orb?.note);
  late OrbKind _kind = widget.orb?.kind ?? OrbKind.idea;
  late final List<Attachment> _attachments = [...?widget.orb?.attachments];

  final _quote = TextEditingController();
  final _quoteFocus = FocusNode();
  late final List<String> _quotes = [...?widget.orb?.quotes];
  late Reminder? _reminder = widget.orb?.reminder;
  late bool _heart = widget.orb?.isHeart ?? false;
  bool _writingQuote = false;

  /// New orbs get a surprise poster; it can be changed.
  late PosterArt _poster = widget.orb == null
      ? PosterArt.values[Random().nextInt(PosterArt.values.length)]
      : posterOf(widget.orb!);

  /// Files copied in during this visit; discarded if it is not saved.
  final List<Attachment> _added = [];
  final List<Attachment> _removed = [];
  bool _saved = false;
  bool _busy = false;
  String? _error;

  AudioRecorder? _recorder;
  Attachment? _recording;
  Timer? _clock;
  int _seconds = 0;

  BucketStore get _store => widget.store;

  @override
  void dispose() {
    _clock?.cancel();
    _title.dispose();
    _note.dispose();
    _quote.dispose();
    _quoteFocus.dispose();
    unawaited(_cleanUp());
    super.dispose();
  }

  Future<void> _cleanUp() async {
    final recording = _recording;
    if (recording != null) {
      try {
        await _recorder?.stop();
      } catch (_) {
        // Nothing left to stop.
      }
      await _store.deleteMedia(recording);
    }
    await _recorder?.dispose();
    for (final a in _saved ? _removed : _added) {
      await _store.deleteMedia(a);
    }
  }

  void _attach(Attachment a) {
    _added.add(a);
    _attachments.add(a);
  }

  Future<void> _pick(AttachmentKind kind) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await FilePicker.pickFiles(
        type: switch (kind) {
          AttachmentKind.image => FileType.image,
          AttachmentKind.audio => FileType.audio,
          AttachmentKind.pdf => FileType.custom,
        },
        allowedExtensions: kind == AttachmentKind.pdf ? ['pdf'] : null,
      );
      for (final f in picked) {
        final slot = _store.newMediaPath(f.extension ?? '');
        final a = Attachment(kind: kind, name: f.name, file: slot.file);
        try {
          await f.readAsByteStream().cast<List<int>>().pipe(
            File(slot.path).openWrite(),
          );
        } catch (_) {
          await _store.deleteMedia(a);
          rethrow;
        }
        if (!mounted) {
          await _store.deleteMedia(a);
          return;
        }
        setState(() => _attach(a));
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'That file could not be added.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleRecording() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _recording == null ? await _startRecording() : await _stopRecording();
    } catch (_) {
      if (mounted) setState(() => _error = 'Recording did not work.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startRecording() async {
    final recorder = _recorder ??= AudioRecorder();
    if (!await recorder.hasPermission()) {
      if (mounted) {
        setState(() => _error = 'Allow the microphone to record your voice.');
      }
      return;
    }
    if (!mounted) return;
    final slot = _store.newMediaPath('m4a');
    final now = TimeOfDay.now().format(context);
    await recorder.start(const RecordConfig(), path: slot.path);
    final a = Attachment(
      kind: AttachmentKind.audio,
      name: 'Voice note, $now',
      file: slot.file,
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
    await _recorder!.stop();
    if (!mounted) return;
    setState(() {
      _attach(_recording!);
      _recording = null;
    });
  }

  void _addQuote() {
    final words = _quote.text.trim();
    setState(() {
      if (words.isNotEmpty) _quotes.add(words);
      _quote.clear();
      _writingQuote = false;
    });
  }

  Future<void> _pickPoster() async {
    final art = await pickPoster(context, _poster);
    if (art != null && mounted) setState(() => _poster = art);
  }

  Future<void> _setAlarm() async {
    final result = await showAlarmSheet(context, _reminder);
    if (result != null && mounted) {
      setState(() => _reminder = result.reminder);
    }
  }

  Future<void> _save() async {
    if (_recording != null) await _toggleRecording();
    if (!mounted || _recording != null) return;
    var title = _title.text.trim();
    if (title.isEmpty && _note.text.trim().isNotEmpty) {
      title = _note.text.trim().split('\n').first;
    }
    if (title.isEmpty && _attachments.isNotEmpty) {
      title = _attachments.first.name;
    }
    final pending = _quote.text.trim();
    if (title.isEmpty && (pending.isNotEmpty || _quotes.isNotEmpty)) {
      title = pending.isNotEmpty ? pending : _quotes.first;
    }
    if (title.isEmpty) {
      setState(() => _error = 'Write a word, or add anything below.');
      return;
    }
    final now = DateTime.now();
    final old = widget.orb;
    _saved = true;
    if (pending.isNotEmpty) _quotes.add(pending);
    final orb = (old == null
        ? Orb(
            id: BucketStore.newId(),
            title: title,
            note: _note.text.trim(),
            kind: _kind,
            attachments: _attachments,
            quotes: _quotes,
            reminder: _reminder,
            isHeart: _heart,
            poster: _poster,
            createdAt: now,
            touchedAt: now,
          )
        : old.copyWith(
            title: title,
            note: _note.text.trim(),
            kind: _kind,
            attachments: _attachments,
            quotes: _quotes,
            reminder: () => _reminder,
            isHeart: _heart,
            poster: _poster,
            touchedAt: now,
          ));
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
    unawaited(_store.delete(orb));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final orb = widget.orb;
    final text = Theme.of(context).textTheme;
    final recording = _recording != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _title,
              autofocus: orb == null,
              style: text.headlineSmall,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: "What's on your mind?",
                border: InputBorder.none,
              ),
            ),
            TextField(
              controller: _note,
              minLines: 1,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Add a note (optional)',
                border: InputBorder.none,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final k in OrbKind.values)
                  ChoiceChip(
                    label: Text(k.label),
                    avatar: Icon(
                      k.icon,
                      size: 18,
                      color: _kind == k ? ink : k.color,
                    ),
                    showCheckmark: false,
                    selected: _kind == k,
                    selectedColor: k.color,
                    labelStyle: TextStyle(
                      color: _kind == k ? ink : Colors.white,
                    ),
                    onSelected: (_) => setState(() => _kind = k),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            for (final a in _attachments)
              AttachmentTile(
                key: ValueKey(a.file),
                attachment: a,
                path: _store.pathOf(a),
                onRemove: () => setState(() {
                  _attachments.remove(a);
                  _removed.add(a);
                }),
              ),
            for (final q in _quotes)
              _Line(
                icon: Icons.format_quote_rounded,
                text: q,
                removeLabel: 'Remove quote',
                onRemove: () => setState(() => _quotes.remove(q)),
              ),
            if (_reminder case final reminder?)
              _Line(
                icon: Icons.alarm_rounded,
                text: describeReminder(context, reminder),
                removeLabel: 'Remove alarm',
                onTap: _setAlarm,
                onRemove: () => setState(() => _reminder = null),
              ),
            if (_writingQuote)
              TextField(
                controller: _quote,
                focusNode: _quoteFocus,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addQuote(),
                decoration: InputDecoration(
                  hintText: 'Words your future self needs to hear',
                  border: InputBorder.none,
                  prefixIcon: const Icon(Icons.format_quote_rounded),
                  suffixIcon: IconButton(
                    tooltip: 'Keep this quote',
                    icon: const Icon(Icons.check_rounded),
                    onPressed: _addQuote,
                  ),
                ),
              ),
            Row(
              children: [
                _AddButton(
                  icon: Icons.format_quote_rounded,
                  label: 'Quote',
                  onTap: () {
                    setState(() => _writingQuote = true);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _quoteFocus.requestFocus();
                    });
                  },
                ),
                _AddButton(
                  icon: Icons.alarm_rounded,
                  label: 'Alarm',
                  onTap: _setAlarm,
                ),
                _AddButton(
                  icon: _heart
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: 'My heart',
                  active: _heart,
                  onTap: () => setState(() => _heart = !_heart),
                ),
                _AddButton(
                  icon: recording ? Icons.stop_rounded : Icons.mic_rounded,
                  label: recording
                      ? 'Stop ${_seconds ~/ 60}:'
                            '${(_seconds % 60).toString().padLeft(2, '0')}'
                      : 'Speak',
                  active: recording,
                  onTap: _busy ? null : _toggleRecording,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _AddButton(
                  icon: Icons.photo_rounded,
                  label: 'Photo',
                  onTap: _busy ? null : () => _pick(AttachmentKind.image),
                ),
                _AddButton(
                  icon: Icons.picture_as_pdf_rounded,
                  label: 'PDF',
                  onTap: _busy ? null : () => _pick(AttachmentKind.pdf),
                ),
                _AddButton(
                  icon: Icons.music_note_rounded,
                  label: 'Audio',
                  onTap: _busy ? null : () => _pick(AttachmentKind.audio),
                ),
                _AddButton(
                  icon: Icons.palette_rounded,
                  label: 'Poster',
                  picture: PosterView(_poster),
                  onTap: _pickPoster,
                ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFFFFB4A8)),
                ),
              ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _kind.color,
                  foregroundColor: ink,
                  textStyle: text.titleMedium,
                ),
                onPressed: _busy ? null : _save,
                child: Text(orb == null ? 'Drop it in' : 'Save'),
              ),
            ),
            if (orb != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Delete'),
                    onPressed: () => _delete(orb),
                  ),
                  if (orb.isDone)
                    TextButton.icon(
                      icon: const Icon(Icons.south_rounded),
                      label: const Text('Back to bucket'),
                      onPressed: () {
                        _store.bringBack(orb);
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
    this.picture,
  });

  /// Shown instead of the icon.
  final Widget? picture;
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
          padding: const EdgeInsets.all(6),
          child: Column(
            children: [
              CircleAvatar(
                radius: 25,
                backgroundColor: active
                    ? const Color(0xFFFF6B6B)
                    : Colors.white.withValues(alpha: 0.1),
                foregroundColor: Colors.white,
                child: picture == null
                    ? Icon(icon)
                    : ClipOval(
                        child: SizedBox.square(dimension: 50, child: picture),
                      ),
              ),
              const SizedBox(height: 6),
              Text(label, style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}
