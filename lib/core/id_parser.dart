import 'id_config.dart';

/// Pure-Dart helpers for finding, normalising and comparing cylinder IDs.
class IdParser {
  final IdConfig config;
  final RegExp _re;

  IdParser([this.config = IdConfig.defaultConfig]) : _re = config.regExp;

  /// Returns every normalised ID found in [line] (usually 0 or 1).
  List<String> extract(String line) {
    final upper = line.toUpperCase();
    final out = <String>[];
    for (final m in _re.allMatches(upper)) {
      final g1 = m.group(1)!;
      final g2 = m.group(2)!;
      final realDigits = RegExp(r'\d').allMatches(g1 + g2).length;
      if (realDigits < config.minRealDigits) continue;
      out.add(config.format
          .replaceAll('{1}', _fixDigits(g1))
          .replaceAll('{2}', _fixDigits(g2)));
    }
    return out;
  }

  /// Normalises a typed or OCR'd ID. Returns null if it is not an ID.
  String? normalize(String text) {
    final found = extract(text);
    return found.isEmpty ? null : found.first;
  }

  String _fixDigits(String s) {
    final b = StringBuffer();
    for (final ch in s.split('')) {
      b.write(IdConfig.confusableDigits[ch] ?? ch);
    }
    return b.toString();
  }

  /// Compact key for tolerant comparisons: upper-case letters and digits only.
  /// `G.C-1841-54` -> `GC184154`.
  static String compact(String s) =>
      s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// Compact key of a search query. If the user typed only digits
  /// (e.g. `1841-54`) the `GC` prefix is added.
  static String queryKey(String query) {
    final c = compact(query);
    if (c.isNotEmpty && RegExp(r'^\d').hasMatch(c)) return 'GC$c';
    return c;
  }

  /// Classic Levenshtein edit distance.
  static int editDistance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0);
      cur[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost]
            .reduce((x, y) => x < y ? x : y);
      }
      prev = cur;
    }
    return prev[b.length];
  }
}

/// Result of looking up a typed ID in a list of known IDs.
class IdSearchResult {
  final String? exact;
  final List<String> didYouMean;
  const IdSearchResult(this.exact, this.didYouMean);
}

/// Tolerant search: punctuation/spaces ignored, then up to [maxDistance]
/// edits for the "did you mean" list.
IdSearchResult searchIds(String query, Iterable<String> knownIds,
    {int maxDistance = 1}) {
  final q = IdParser.queryKey(query);
  if (q.isEmpty) return const IdSearchResult(null, []);
  String? exact;
  final near = <String>[];
  for (final id in knownIds) {
    final k = IdParser.compact(id);
    if (k == q) {
      exact = id;
    } else if (IdParser.editDistance(k, q) <= maxDistance) {
      near.add(id);
    }
  }
  near.sort();
  return IdSearchResult(exact, near);
}
