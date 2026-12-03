import 'id_parser.dart';

/// Outcome of comparing a release order against IDs read from a photo.
class VerificationResult {
  final List<String> matched;
  final List<String> missing;

  /// IDs in the photo that are not in the order (wrong cylinders picked).
  final List<String> unexpected;

  /// missing order ID -> photo ID that differs by one character (likely an
  /// OCR misread; the user should check it by eye).
  final Map<String, String> nearMatches;

  const VerificationResult({
    required this.matched,
    required this.missing,
    required this.unexpected,
    required this.nearMatches,
  });

  bool get allMatched => missing.isEmpty && unexpected.isEmpty;
}

VerificationResult verifyOrder(
    List<String> orderIds, List<String> detectedIds) {
  final detected = {for (final d in detectedIds) IdParser.compact(d): d};
  final orderKeys = {for (final o in orderIds) IdParser.compact(o): o};

  final matched = <String>[];
  final missing = <String>[];
  for (final e in orderKeys.entries) {
    (detected.containsKey(e.key) ? matched : missing).add(e.value);
  }
  final unexpected = [
    for (final e in detected.entries)
      if (!orderKeys.containsKey(e.key)) e.value
  ];

  final near = <String, String>{};
  for (final m in missing) {
    final mk = IdParser.compact(m);
    for (final u in unexpected) {
      if (IdParser.editDistance(mk, IdParser.compact(u)) == 1) {
        near[m] = u;
        break;
      }
    }
  }
  return VerificationResult(
      matched: matched,
      missing: missing,
      unexpected: unexpected,
      nearMatches: near);
}

/// Splits pasted text (one ID per line, or comma separated) into
/// normalised IDs. Lines that do not look like IDs are returned in
/// [ParsedIdList.invalid].
class ParsedIdList {
  final List<String> ids;
  final List<String> invalid;
  const ParsedIdList(this.ids, this.invalid);
}

ParsedIdList parseIdList(String text, IdParser parser) {
  final ids = <String>[];
  final invalid = <String>[];
  final seen = <String>{};
  for (final part in text.split(RegExp(r'[\n,;]+'))) {
    final t = part.trim();
    if (t.isEmpty) continue;
    // Allow just the numbers, e.g. "1841-54".
    final n = parser.normalize(t) ??
        parser.normalize('G.C-${t.replaceAll(RegExp(r'^[^0-9]+'), '')}');
    if (n == null) {
      invalid.add(t);
    } else if (seen.add(IdParser.compact(n))) {
      ids.add(n);
    }
  }
  return ParsedIdList(ids, invalid);
}
