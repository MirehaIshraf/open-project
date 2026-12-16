import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

/// Many small coloured shapes, collected as triangles and drawn in one go.
class Mesh {
  Float32List _places = Float32List(2 * 256);
  Int32List _colors = Int32List(256);
  Uint16List _order = Uint16List(1024);
  int _points = 0;
  int _corners = 0;

  int point(double x, double y, int color) {
    if (_points == _colors.length) {
      _places = Float32List(_places.length * 2)..setAll(0, _places);
      _colors = Int32List(_colors.length * 2)..setAll(0, _colors);
    }
    _places[_points * 2] = x;
    _places[_points * 2 + 1] = y;
    _colors[_points] = color;
    return _points++;
  }

  void triangle(int a, int b, int c) {
    if (_corners + 3 > _order.length) {
      _order = Uint16List(_order.length * 2)..setAll(0, _order);
    }
    _order[_corners++] = a;
    _order[_corners++] = b;
    _order[_corners++] = c;
  }

  /// Fills the corners [from] up to the newest, all seen from the first one.
  void fill(int from) {
    for (var i = from + 1; i + 1 < _points; i++) {
      triangle(from, i, i + 1);
    }
  }

  /// An oval with its middle at [x], [y], turned by [angle].
  void oval(
    double x,
    double y,
    double width,
    double height,
    double angle,
    Color color, {
    int corners = 8,
  }) {
    final argb = color.toARGB32();
    final c = cos(angle), s = sin(angle);
    final from = _points;
    for (var i = 0; i < corners; i++) {
      final a = i * 2 * pi / corners;
      final dx = cos(a) * width / 2, dy = sin(a) * height / 2;
      point(x + dx * c - dy * s, y + dx * s + dy * c, argb);
    }
    fill(from);
  }

  /// Part of an oval's outline, soft on both sides.
  void arc(Rect oval, double from, double sweep, double width, Color color) {
    const steps = 30;
    final full = color.toARGB32(), none = full & 0x00FFFFFF;
    final rx = oval.width / 2, ry = oval.height / 2;
    final centre = oval.center;
    // Half the drawn line, and a little more that fades out.
    final reach = width / 2 + 0.6;
    for (var i = 0; i <= steps; i++) {
      final a = from + sweep * i / steps;
      final c = cos(a), s = sin(a);
      // Straight out from the curve.
      var nx = c * ry, ny = s * rx;
      final long = sqrt(nx * nx + ny * ny);
      nx = long == 0 ? 0 : nx / long * reach;
      ny = long == 0 ? 0 : ny / long * reach;
      final x = centre.dx + c * rx, y = centre.dy + s * ry;
      final at = point(x - nx, y - ny, none);
      point(x - nx * 0.4, y - ny * 0.4, full);
      point(x + nx * 0.4, y + ny * 0.4, full);
      point(x + nx, y + ny, none);
      if (i == 0) continue;
      for (var k = at; k < at + 3; k++) {
        triangle(k - 4, k - 3, k);
        triangle(k - 3, k, k + 1);
      }
    }
  }

  static final _paint = Paint()..color = const Color(0xFFFFFFFF);

  void draw(Canvas canvas) {
    if (_corners > 0) {
      final shapes = Vertices.raw(
        VertexMode.triangles,
        Float32List.sublistView(_places, 0, _points * 2),
        colors: Int32List.sublistView(_colors, 0, _points),
        indices: Uint16List.sublistView(_order, 0, _corners),
      );
      canvas.drawVertices(shapes, BlendMode.modulate, _paint);
      shapes.dispose();
    }
    _points = _corners = 0;
  }
}
