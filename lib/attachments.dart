import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:pdfrx/pdfrx.dart';

import 'model.dart';

/// One attachment: photos and PDFs open full screen, audio plays in place.
class AttachmentTile extends StatelessWidget {
  const AttachmentTile({
    super.key,
    required this.attachment,
    required this.path,
    this.onRemove,
  });

  final Attachment attachment;
  final String path;
  final VoidCallback? onRemove;

  void _view(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            title: Text(attachment.name, overflow: TextOverflow.ellipsis),
          ),
          body: attachment.kind == AttachmentKind.pdf
              ? PdfViewer.file(path)
              : InteractiveViewer(
                  maxScale: 6,
                  child: Center(
                    // Sharp enough to zoom, small enough for any phone.
                    child: Image(
                      image: ResizeImage(
                        FileImage(File(path)),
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
          Expanded(
            child: _AudioPlayerRow(name: attachment.name, path: path),
          ),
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
                  ? Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      cacheWidth: 200,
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

class _AudioPlayerRow extends StatefulWidget {
  const _AudioPlayerRow({required this.name, required this.path});
  final String name;
  final String path;

  @override
  State<_AudioPlayerRow> createState() => _AudioPlayerRowState();
}

class _AudioPlayerRowState extends State<_AudioPlayerRow> {
  AudioPlayer? _player;
  bool _failed = false;

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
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
        await player.setFilePath(widget.path);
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
                  _failed ? 'This audio could not be played.' : widget.name,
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
