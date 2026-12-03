import 'geometry.dart';

/// Row/column position of one box. Row 1 = top, column 1 = left.
class GridPos {
  final int row;
  final int col;
  const GridPos(this.row, this.col);
  @override
  bool operator ==(Object other) =>
      other is GridPos && other.row == row && other.col == col;
  @override
  int get hashCode => Object.hash(row, col);
  @override
  String toString() => 'R${row}C$col';
}

/// Groups boxes into rows by their centre Y, then orders each row by X.
///
/// A new row starts when the vertical gap to the previous centre is larger
/// than [rowGapFactor] x the median box height. ID text is small compared
/// with a cylinder, so caps in the same row have very close centres while
/// the next row down is roughly one cylinder diameter lower.
///
/// Returns positions in the same order as [boxes].
List<GridPos> assignRowsAndCols(List<Box> boxes, {double rowGapFactor = 2.0}) {
  if (boxes.isEmpty) return const [];
  final heights = boxes.map((b) => b.height).toList()..sort();
  final medianH = heights[heights.length ~/ 2];
  final threshold = (medianH <= 0 ? 1.0 : medianH) * rowGapFactor;

  final order = List<int>.generate(boxes.length, (i) => i)
    ..sort((a, b) => boxes[a].cy.compareTo(boxes[b].cy));

  final rows = <List<int>>[];
  double? lastCy;
  for (final i in order) {
    final cy = boxes[i].cy;
    if (lastCy == null || cy - lastCy > threshold) {
      rows.add([i]);
    } else {
      rows.last.add(i);
    }
    lastCy = cy;
  }

  final result = List<GridPos>.filled(boxes.length, const GridPos(0, 0));
  for (var r = 0; r < rows.length; r++) {
    final row = rows[r]..sort((a, b) => boxes[a].cx.compareTo(boxes[b].cx));
    for (var c = 0; c < row.length; c++) {
      result[row[c]] = GridPos(r + 1, c + 1);
    }
  }
  return result;
}
