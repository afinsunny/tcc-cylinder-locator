import 'geometry.dart';
import 'id_parser.dart';

/// One ID read by OCR, with its box in ORIGINAL image coordinates.
class Detection {
  final String id;
  final Box box;
  final double confidence;

  /// Clockwise rotation (0/90/180/270) of the copy it was read from.
  final int rotation;
  final String rawText;

  const Detection({
    required this.id,
    required this.box,
    this.confidence = 0.5,
    this.rotation = 0,
    this.rawText = '',
  });

  Detection copyWith({String? id, Box? box, double? confidence}) => Detection(
      id: id ?? this.id,
      box: box ?? this.box,
      confidence: confidence ?? this.confidence,
      rotation: rotation,
      rawText: rawText);

  @override
  String toString() => 'Detection($id, $box, conf=$confidence, rot=$rotation)';
}

/// A raw OCR text line (any rotation) before ID filtering.
class OcrLine {
  final String text;
  final Box box; // already mapped to original image coordinates
  final double? confidence;
  final int rotation;
  const OcrLine(this.text, this.box, {this.confidence, this.rotation = 0});
}

/// Turns raw OCR lines from all rotations into a clean list of IDs:
/// keeps lines that match the ID pattern, then removes duplicates
/// (same ID, or overlapping boxes -> keep the more confident one).
List<Detection> detectionsFromLines(List<OcrLine> lines, IdParser parser) {
  final raw = <Detection>[];
  for (final l in lines) {
    for (final id in parser.extract(l.text)) {
      raw.add(Detection(
          id: id,
          box: l.box,
          confidence: l.confidence ?? 0.5,
          rotation: l.rotation,
          rawText: l.text));
    }
  }
  return dedupeDetections(raw);
}

List<Detection> dedupeDetections(List<Detection> input) {
  // Best first: higher confidence wins; on ties prefer unrotated reads.
  final sorted = [...input]..sort((a, b) {
      final c = b.confidence.compareTo(a.confidence);
      if (c != 0) return c;
      return (a.rotation == 0 ? 0 : 1).compareTo(b.rotation == 0 ? 0 : 1);
    });
  final kept = <Detection>[];
  for (final d in sorted) {
    final dup = kept.any((k) =>
        IdParser.compact(k.id) == IdParser.compact(d.id) ||
        k.box.overlaps(d.box));
    if (!dup) kept.add(d);
  }
  return kept;
}
