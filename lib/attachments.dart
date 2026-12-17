import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:pdfrx/pdfrx.dart';

import 'laptop.dart';
import 'model.dart';
import 'vault.dart';

/// One attachment: photos and PDFs open full screen, audio plays in place.
class AttachmentTile extends StatelessWidget {
  const AttachmentTile({
    super.key,
    required this.attachment,
    required this.store,
    this.onRemove,
  });

  final Attachment attachment;
  final BucketStore store;
  final VoidCallback? onRemove;

  void _view(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EscapeLeaves(
          child: Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              title: Text(attachment.name, overflow: TextOverflow.ellipsis),
            ),
            body: attachment.kind == AttachmentKind.pdf
                ? _Pdf(attachment, store.vault)
                : InteractiveViewer(
                    maxScale: 6,
                    child: Center(
                      // Sharp enough to zoom, small enough for any phone.
                      child: Image(
                        image: ResizeImage(
                          store.picture(attachment),
                          width: 3000,
                          height: 3000,
                          policy: ResizeImagePolicy.fit,
                        ),
                        errorBuilder: (_, _, _) =>
                            const Text('This photo could not be opened.'),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remove = onRemove == null
        ? const SizedBox(width: 12)
        : IconButton(
            tooltip: 'Remove ${attachment.name}',
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: onRemove,
          );
    final Widget content;
    if (attachment.kind == AttachmentKind.audio) {
      content = Row(
        children: [
          Expanded(child: _AudioPlayerRow(attachment, store.vault)),
          remove,
        ],
      );
    } else {
      content = InkWell(
        onTap: () => _view(context),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 56,
              child: attachment.kind == AttachmentKind.image
                  ? Image(
                      image: ResizeImage(store.picture(attachment), width: 200),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_rounded),
                    )
                  : const Icon(
                      Icons.picture_as_pdf_rounded,
                      color: Color(0xFFFF8A7A),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(attachment.name, overflow: TextOverflow.ellipsis),
            ),
            remove,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }
}

/// A PDF from disk, or from memory where there is no disk.
class _Pdf extends StatefulWidget {
  const _Pdf(this.attachment, this.vault);
  final Attachment attachment;
  final Vault vault;

  @override
  State<_Pdf> createState() => _PdfState();
}

class _PdfState extends State<_Pdf> {
  late final String? _path = widget.vault.pathOf(widget.attachment.place);
  late final Future<Uint8List?> _bytes = widget.vault.read(
    widget.attachment.place,
  );

  @override
  Widget build(BuildContext context) {
    if (_path case final path?) return PdfViewer.file(path);
    return FutureBuilder(
      future: _bytes,
      builder: (_, found) {
        if (found.data case final bytes?) {
          return PdfViewer.data(bytes, sourceName: widget.attachment.file);
        }
        return Center(
          child: found.connectionState == ConnectionState.done
              ? const Text('This PDF could not be opened.')
              : const CircularProgressIndicator(),
        );
      },
    );
  }
}

class _AudioPlayerRow extends StatefulWidget {
  const _AudioPlayerRow(this.attachment, this.vault);
  final Attachment attachment;
  final Vault vault;

  @override
  State<_AudioPlayerRow> createState() => _AudioPlayerRowState();
}

class _AudioPlayerRowState extends State<_AudioPlayerRow> {
  AudioPlayer? _player;
  String? _link;
  bool _failed = false;

  @override
  void dispose() {
    _player?.dispose();
    if (_link case final link?) widget.vault.unlink(link);
    super.dispose();
  }

  Future<void> _load(AudioPlayer player) async {
    final vault = widget.vault, place = widget.attachment.place;
    if (vault.pathOf(place) case final path?) {
      await player.setFilePath(path);
      return;
    }
    final link = _link ??= await vault.link(place);
    if (!mounted) return vault.unlink(link);
    await player.setUrl(link);
  }

  Future<void> _toggle() async {
    try {
      var player = _player;
      if (player == null) {
        player = AudioPlayer();
        setState(() {
          _player = player;
          _failed = false;
        });
        await _load(player);
        if (!mounted) return;
      }
      if (player.playing &&
          player.processingState != ProcessingState.completed) {
        await player.pause();
        return;
      }
      if (player.processingState == ProcessingState.completed) {
        await player.seek(Duration.zero);
      }
      await player.play();
    } catch (_) {
      if (!mounted) return;
      final broken = _player;
      setState(() {
        _player = null;
        _failed = true;
      });
      await broken?.dispose();
    }
  }

  static String _clock(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final player = _player;
    return Row(
      children: [
        StreamBuilder<PlayerState>(
          stream: player?.playerStateStream,
          builder: (_, snap) {
            final playing =
                snap.data != null &&
                snap.data!.playing &&
                snap.data!.processingState != ProcessingState.completed;
            return IconButton(
              iconSize: 36,
              tooltip: playing ? 'Pause' : 'Play',
              color: const Color(0xFF6FC3FF),
              icon: Icon(
                playing
                    ? Icons.pause_circle_filled_rounded
                    : Icons.play_circle_fill_rounded,
              ),
              onPressed: _toggle,
            );
          },
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _failed
                      ? 'This audio could not be played.'
                      : widget.attachment.name,
                  overflow: TextOverflow.ellipsis,
                ),
                if (player != null)
                  StreamBuilder<Duration>(
                    stream: player.positionStream,
                    builder: (_, snap) {
                      final total = player.duration ?? Duration.zero;
                      final now = snap.data ?? Duration.zero;
                      final end = total.inMilliseconds.toDouble();
                      return Row(
                        children: [
                          Expanded(
                            child: Slider(
                              max: end <= 0 ? 1 : end,
                              value: end <= 0
                                  ? 0
                                  : now.inMilliseconds.toDouble().clamp(0, end),
                              onChanged: end <= 0
                                  ? null
                                  : (v) => player.seek(
                                      Duration(milliseconds: v.round()),
                                    ),
                            ),
                          ),
                          Text(
                            '${_clock(now)} / ${_clock(total)}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
