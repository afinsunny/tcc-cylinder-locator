import 'package:flutter_test/flutter_test.dart';
import 'package:tcc_cylinder_locator/core/detection.dart';
import 'package:tcc_cylinder_locator/core/geometry.dart';
import 'package:tcc_cylinder_locator/core/id_parser.dart';
import 'package:tcc_cylinder_locator/core/layout.dart';

void expectBox(Box a, Box b) {
  expect(a.left, closeTo(b.left, 1e-9));
  expect(a.top, closeTo(b.top, 1e-9));
  expect(a.right, closeTo(b.right, 1e-9));
  expect(a.bottom, closeTo(b.bottom, 1e-9));
}

void main() {
  group('rotation mapping', () {
    const w = 400.0, h = 300.0;
    const box = Box(10, 20, 110, 60);

    for (final deg in [0, 90, 180, 270]) {
      test('round trip $deg', () {
        final rotated = mapBoxToRotated(box, deg, w, h);
        expectBox(mapBoxFromRotated(rotated, deg, w, h), box);
      });
    }

    test('90 clockwise puts top-left near top-right', () {
      // In a 90 deg clockwise copy (300 x 400), the original top-left
      // corner ends up at the top-right.
      final r = mapBoxToRotated(box, 90, w, h);
      expectBox(r, const Box(240, 10, 280, 110));
    });
  });

  group('rows and columns', () {
    Box at(double cx, double cy) => Box(cx - 40, cy - 10, cx + 40, cy + 10);

    test('3 rows, unsorted input', () {
      final boxes = [
        at(300, 105), // row 1 col 2
        at(100, 300), // row 2 col 1
        at(100, 100), // row 1 col 1
        at(310, 295), // row 2 col 2
        at(200, 500), // row 3 col 1
      ];
      expect(assignRowsAndCols(boxes), const [
        GridPos(1, 2),
        GridPos(2, 1),
        GridPos(1, 1),
        GridPos(2, 2),
        GridPos(3, 1),
      ]);
    });

    test('empty', () => expect(assignRowsAndCols([]), isEmpty));
  });

  group('detections', () {
    final parser = IdParser();

    test('keeps only ID lines and dedupes across rotations', () {
      final lines = [
        const OcrLine('G.C-1841-54', Box(0, 0, 100, 20), confidence: 0.9),
        const OcrLine('T.W-616', Box(0, 30, 60, 50), confidence: 0.9),
        // Same cap read again from the 90 deg copy, lower confidence.
        const OcrLine('G.C-1841-54', Box(2, 1, 99, 21),
            confidence: 0.6, rotation: 90),
        // Overlapping misread of the same cap -> dropped.
        const OcrLine('G.C-1841-59', Box(5, 2, 95, 22), confidence: 0.4),
        const OcrLine('G.C-1855-20', Box(300, 0, 400, 20), confidence: 0.8),
      ];
      final d = detectionsFromLines(lines, parser);
      expect(d.map((e) => e.id).toList()..sort(),
          ['G.C-1841-54', 'G.C-1855-20']);
    });
  });
}
