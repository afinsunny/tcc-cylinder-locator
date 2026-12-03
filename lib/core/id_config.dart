/// Single place that defines what a cylinder ID looks like.
///
/// If TCC changes the stencil format, change only this file.
class IdConfig {
  /// Regex applied to each OCR text line (after upper-casing).
  ///
  /// It must contain two capture groups: (1) the serial number and
  /// (2) the 2-digit suffix. Letters that OCR often confuses with digits
  /// (O, Q, D, I, L, |, S, B, Z) are allowed inside the digit groups and
  /// fixed later by [confusableDigits].
  ///
  /// Matches e.g. `G.C-1841-54`, `GC 1841 54`, `G.C1841-54`, `6.C-1841-54`.
  final String pattern;

  /// Output format. `{1}` and `{2}` are replaced by the capture groups.
  final String format;

  /// Minimum count of real digits (before confusable fixing) in group 1+2.
  /// Stops random words being "fixed" into IDs.
  final int minRealDigits;

  const IdConfig({
    this.pattern =
        r'(?<![A-Z0-9])[G6]\s?[.,:·]?\s?C\s?[^A-Z0-9\s]?\s?([0-9OQDIL|SBZ]{3,4})\s?[^A-Z0-9\s]{0,2}\s?([0-9OQDIL|SBZ]{2})(?![0-9])',
    this.format = 'G.C-{1}-{2}',
    this.minRealDigits = 3,
  });

  static const IdConfig defaultConfig = IdConfig();

  /// Letter -> digit fixes applied only inside the digit groups.
  static const Map<String, String> confusableDigits = {
    'O': '0',
    'Q': '0',
    'D': '0',
    'I': '1',
    'L': '1',
    '|': '1',
    'S': '5',
    'B': '8',
    'Z': '2',
  };

  RegExp get regExp => RegExp(pattern);
}
