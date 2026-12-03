import 'package:flutter_test/flutter_test.dart';
import 'package:tcc_cylinder_locator/core/id_parser.dart';

void main() {
  final p = IdParser();

  group('extract', () {
    test('reads the standard stencil', () {
      expect(p.extract('G.C-1841-54'), ['G.C-1841-54']);
    });

    test('tolerates spaces, missing dots and other separators', () {
      expect(p.extract('GC 1841 54'), ['G.C-1841-54']);
      expect(p.extract('G.C1841-54'), ['G.C-1841-54']);
      expect(p.extract('g.c-1841.54'), ['G.C-1841-54']);
      expect(p.extract('G. C - 1855 - 20'), ['G.C-1855-20']);
      expect(p.extract('G,C-1822_40'), ['G.C-1822-40']);
    });

    test('fixes letters that look like digits', () {
      expect(p.extract('G.C-I84I-S4'), ['G.C-1841-54']);
      expect(p.extract('G.C-1838-O2'), ['G.C-1838-02']);
      expect(p.extract('6.C-1859-92'), ['G.C-1859-92']);
    });

    test('accepts 3-digit serials', () {
      expect(p.extract('G.C-841-54'), ['G.C-841-54']);
    });

    test('ignores the other stencil lines', () {
      for (final s in ['T.W-616', 'T.D-7-18', 'T.DUE-7-20', 'TCC', '']) {
        expect(p.extract(s), isEmpty, reason: s);
      }
    });

    test('rejects strings made mostly of letters', () {
      expect(p.extract('GC-OOOO-OO'), isEmpty);
    });

    test('rejects too long suffix', () {
      expect(p.extract('G.C-1841-543'), isEmpty);
    });

    test('finds the ID inside a longer line', () {
      expect(p.extract('TCC G.C-1841-54 T.W-616'), ['G.C-1841-54']);
    });
  });

  group('search', () {
    final known = ['G.C-1841-54', 'G.C-1841-81', 'G.C-1855-20'];

    test('exact match ignoring punctuation', () {
      expect(searchIds('gc184154', known).exact, 'G.C-1841-54');
      expect(searchIds('1841-54', known).exact, 'G.C-1841-54');
    });

    test('did you mean with one char off', () {
      final r = searchIds('G.C-1841-59', known);
      expect(r.exact, isNull);
      expect(r.didYouMean, ['G.C-1841-54']);
    });

    test('nothing close', () {
      final r = searchIds('G.C-9999-99', known);
      expect(r.exact, isNull);
      expect(r.didYouMean, isEmpty);
    });
  });

  test('edit distance', () {
    expect(IdParser.editDistance('GC184154', 'GC184154'), 0);
    expect(IdParser.editDistance('GC184154', 'GC174154'), 1);
    expect(IdParser.editDistance('GC184154', 'GC18415'), 1);
    expect(IdParser.editDistance('abc', 'xyz'), 3);
  });
}
