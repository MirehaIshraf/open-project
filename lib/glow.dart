import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Soft round lights. They all share one small picture, made once, so a whole
/// galaxy of them is a single cheap drawing step.
class Glow {
  static const _tile = 128.0;
  static const _reach = 62.0;
  static ui.Image? _sprite;

  static Future<void> load() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (i, full) in const [0.0, 0.6].indexed) {
      final centre = Offset(_tile * (i + 0.5), _tile / 2);
      canvas.drawCircle(
        centre,
        _reach,
        Paint()
          ..shader = ui.Gradient.radial(
            centre,
            _reach,
            const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
            [full, 1],
          ),
      );
    }
    final picture = recorder.endRecording();
    _sprite = await picture.toImage(_tile.toInt() * 2, _tile.toInt());
    picture.dispose();
  }

  Float32List _places = Float32List(4 * 32);
  Float32List _tiles = Float32List(4 * 32);
  Int32List _colors = Int32List(32);
  int _count = 0;

  static final _paint = Paint()..filterQuality = FilterQuality.low;

  /// Collects one light. A [ring] keeps its full strength up to 0.6 of [r],
  /// for the halo around a ball.
  void add(Offset p, double r, Color color, double alpha, {bool ring = false}) {
    if (alpha <= 0.004 || r <= 0) return;
    if (_count == _colors.length) {
      _places = Float32List(_places.length * 2)..setAll(0, _places);
      _tiles = Float32List(_tiles.length * 2)..setAll(0, _tiles);
      _colors = Int32List(_colors.length * 2)..setAll(0, _colors);
    }
    final at = _count * 4;
    final scale = r / _reach;
    _places[at] = scale;
    _places[at + 1] = 0;
    _places[at + 2] = p.dx - scale * _tile / 2;
    _places[at + 3] = p.dy - scale * _tile / 2;
    final left = ring ? _tile : 0.0;
    _tiles[at] = left;
    _tiles[at + 1] = 0;
    _tiles[at + 2] = left + _tile;
    _tiles[at + 3] = _tile;
    _colors[_count++] = color.withValues(alpha: min(1, alpha)).toARGB32();
  }

  /// Draws everything collected, in order, and starts over.
  void draw(Canvas canvas) {
    final sprite = _sprite;
    if (sprite != null && _count > 0) {
      canvas.drawRawAtlas(
        sprite,
        Float32List.sublistView(_places, 0, _count * 4),
        Float32List.sublistView(_tiles, 0, _count * 4),
        Int32List.sublistView(_colors, 0, _count),
        BlendMode.modulate,
        null,
        _paint,
      );
    }
    _count = 0;
  }

  static final _single = Glow();

  static void paint(
    Canvas canvas,
    Offset p,
    double r,
    Color color,
    double alpha,
  ) => _single
    ..add(p, r, color, alpha)
    ..draw(canvas);
}
