import 'dart:math' as math;

/// Axis-aligned box in image pixels (pure Dart, no Flutter dependency).
class Box {
  final double left, top, right, bottom;
  const Box(this.left, this.top, this.right, this.bottom);

  factory Box.ltwh(double l, double t, double w, double h) =>
      Box(l, t, l + w, t + h);

  double get width => right - left;
  double get height => bottom - top;
  double get cx => (left + right) / 2;
  double get cy => (top + bottom) / 2;
  double get area => math.max(0, width) * math.max(0, height);

  bool contains(double x, double y) =>
      x >= left && x <= right && y >= top && y <= bottom;

  Box intersect(Box o) => Box(math.max(left, o.left), math.max(top, o.top),
      math.min(right, o.right), math.min(bottom, o.bottom));

  double iou(Box o) {
    final i = intersect(o);
    if (i.width <= 0 || i.height <= 0) return 0;
    final inter = i.area;
    return inter / (area + o.area - inter);
  }

  /// True if the boxes overlap a lot or one's centre lies inside the other.
  bool overlaps(Box o, {double minIou = 0.3}) =>
      iou(o) >= minIou || contains(o.cx, o.cy) || o.contains(cx, cy);

  Map<String, dynamic> toJson() =>
      {'l': left, 't': top, 'r': right, 'b': bottom};

  factory Box.fromJson(Map<String, dynamic> j) => Box(
      (j['l'] as num).toDouble(),
      (j['t'] as num).toDouble(),
      (j['r'] as num).toDouble(),
      (j['b'] as num).toDouble());

  @override
  String toString() => 'Box($left,$top,$right,$bottom)';
}

/// Maps a box found in a rotated copy of an image back to the original.
///
/// [degrees] is the clockwise rotation that was applied to the original
/// (0, 90, 180 or 270). [origW]/[origH] are the ORIGINAL image size.
Box mapBoxFromRotated(Box b, int degrees, double origW, double origH) {
  List<double> map(double x, double y) {
    switch (degrees % 360) {
      case 90: // rotated = (H - y, x)  =>  orig = (ry, H - rx)
        return [y, origH - x];
      case 180:
        return [origW - x, origH - y];
      case 270: // rotated = (y, W - x)  =>  orig = (W - ry, rx)
        return [origW - y, x];
      default:
        return [x, y];
    }
  }

  final p1 = map(b.left, b.top);
  final p2 = map(b.right, b.bottom);
  return Box(math.min(p1[0], p2[0]), math.min(p1[1], p2[1]),
      math.max(p1[0], p2[0]), math.max(p1[1], p2[1]));
}

/// Forward mapping (original -> rotated), used by tests.
Box mapBoxToRotated(Box b, int degrees, double origW, double origH) {
  List<double> map(double x, double y) {
    switch (degrees % 360) {
      case 90:
        return [origH - y, x];
      case 180:
        return [origW - x, origH - y];
      case 270:
        return [y, origW - x];
      default:
        return [x, y];
    }
  }

  final p1 = map(b.left, b.top);
  final p2 = map(b.right, b.bottom);
  return Box(math.min(p1[0], p2[0]), math.min(p1[1], p2[1]),
      math.max(p1[0], p2[0]), math.max(p1[1], p2[1]));
}
