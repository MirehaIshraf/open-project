import 'package:flutter/material.dart';

import 'model.dart';
import 'posters.dart';

/// Everything as a plain list, for when you want to find something fast.
class ListPage extends StatefulWidget {
  const ListPage({super.key, required this.store, required this.onOpen});
  final BucketStore store;
  final Future<void> Function(Orb) onOpen;

  @override
  State<ListPage> createState() => _ListPageState();
}

class _ListPageState extends State<ListPage> {
  bool _sky = false;
  OrbKind? _kind;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Everything')),
      body: Column(
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('In the bucket')),
              ButtonSegment(value: true, label: Text('In the sky')),
            ],
            selected: {_sky},
            onSelectionChanged: (s) => setState(() => _sky = s.first),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final k in OrbKind.values)
                FilterChip(
                  label: Text(k.label),
                  avatar: Icon(k.icon, size: 18, color: k.color),
                  showCheckmark: false,
                  selected: _kind == k,
                  onSelected: (on) => setState(() => _kind = on ? k : null),
                ),
            ],
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.store,
              builder: (context, _) {
                final source = _sky
                    ? widget.store.inSky
                    : widget.store.inBucket;
                final orbs = [
                  for (final o in source.reversed)
                    if (_kind == null || o.kind == _kind) o,
                ];
                if (orbs.isEmpty) {
                  return Center(
                    child: Text(_sky ? 'No stars yet' : 'Nothing here yet'),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: orbs.length,
                  itemBuilder: (context, i) {
                    final o = orbs[i];
                    final count = o.attachments.length;
                    final details = [
                      o.kind.label,
                      if (o.note.isNotEmpty) o.note.split('\n').first,
                      if (count > 0) '$count ${count == 1 ? 'file' : 'files'}',
                    ].join('  ·  ');
                    return Card(
                      key: ValueKey(o.id),
                      color: Colors.white.withValues(alpha: 0.07),
                      elevation: 0,
                      child: ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox.square(
                            dimension: 46,
                            child: PosterView(posterOf(o)),
                          ),
                        ),
                        title: Text(
                          o.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => widget.onOpen(o),
                        trailing: IconButton(
                          tooltip: _sky ? 'Back to bucket' : 'Finish',
                          icon: Icon(
                            _sky
                                ? Icons.south_rounded
                                : Icons.auto_awesome_rounded,
                          ),
                          onPressed: () => _sky
                              ? widget.store.bringBack(o)
                              : widget.store.finish(o),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
